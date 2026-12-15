import SwiftUI

struct CanteenView: View {
    @ObservedObject var viewModel: CampusViewModel
    let onOpenMapImport: () -> Void
    let onOpenThemePicker: () -> Void

    @State private var selectedArea: CampusArea? = nil
    @State private var wheelRotation: Double = 0
    @State private var isSpinning = false
    @State private var winner: CanteenSpot? = nil
    @State private var showAddSpotSheet = false

    @Environment(\.colorScheme) private var colorScheme

    private var theme: ThemeColors {
        ThemeColors.forPalette(viewModel.state.themePalette, isDark: colorScheme == .dark)
    }

    private var selectedCampus: ZzuCampus {
        viewModel.state.selectedCampus
    }

    private var campusSpots: [CanteenSpot] {
        viewModel.state.canteenSpots.filter { $0.resolvedCampus == selectedCampus }
    }

    private var filteredSpots: [CanteenSpot] {
        guard let area = selectedArea, area.campus == selectedCampus else {
            return campusSpots
        }
        return campusSpots.filter { $0.area == area }
    }

    private var wheelSpots: [CanteenSpot] {
        Array(filteredSpots.prefix(12))
    }

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(spacing: 14) {
                // Header
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("校园干饭转盘")
                            .font(.title2.bold())
                        Text("\(selectedCampus.label) · \(selectedCampus.address)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    GlassCircleButton(systemName: "map.fill", tint: theme.primary, accessibilityLabel: "地图导入店铺") {
                        onOpenMapImport()
                    }
                    GlassCircleButton(systemName: "plus", tint: theme.primary, accessibilityLabel: "添加私藏店铺") {
                        showAddSpotSheet = true
                    }
                    GlassCircleButton(systemName: "paintpalette.fill", tint: theme.primary, accessibilityLabel: "主题外观") {
                        onOpenThemePicker()
                    }
                }

                // 4-Campus Selector
                Picker("校区", selection: Binding(
                    get: { selectedCampus },
                    set: { newCampus in
                        AppleHaptics.tick()
                        selectedArea = nil
                        winner = nil
                        viewModel.setSelectedCampus(newCampus)
                    }
                )) {
                    ForEach(ZzuCampus.allCases) { campus in
                        Text(campus.label).tag(campus)
                    }
                }
                .pickerStyle(.segmented)

                // Area Filter Chips
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        areaChip(label: "全部 (\(campusSpots.count))", isSelected: selectedArea == nil) {
                            selectedArea = nil
                        }
                        ForEach(CampusArea.areasFor(selectedCampus)) { area in
                            let count = campusSpots.filter { $0.area == area }.count
                            areaChip(label: "\(area.label) (\(count))", isSelected: selectedArea == area) {
                                selectedArea = area
                            }
                        }
                    }
                }

                // Roulette Wheel Card
                LiquidGlassCard(cornerRadius: 24, padding: 18) {
                    VStack(spacing: 16) {
                        ZStack {
                            if wheelSpots.isEmpty {
                                Text("当前区域暂无档口，可点击右上角添加或恢复默认")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                    .frame(height: 220)
                            } else {
                                RouletteWheelView(spots: wheelSpots, rotationDegrees: wheelRotation)
                                    .frame(width: 240, height: 240)

                                // Top pointer triangle
                                VStack {
                                    Image(systemName: "arrowtriangle.down.fill")
                                        .font(.title2)
                                        .foregroundStyle(theme.primary)
                                        .shadow(radius: 3)
                                    Spacer()
                                }
                                .frame(height: 256)

                                // Center Spin Hub
                                Button {
                                    spinWheel()
                                } label: {
                                    Circle()
                                        .fill(theme.primary)
                                        .frame(width: 56, height: 56)
                                        .overlay(
                                            Text(isSpinning ? "..." : "抽!")
                                                .font(.headline.bold())
                                                .foregroundStyle(.white)
                                        )
                                        .overlay(Circle().strokeBorder(.white, lineWidth: 3))
                                        .shadow(radius: 6)
                                }
                                .disabled(isSpinning || wheelSpots.isEmpty)
                            }
                        }

                        Button {
                            spinWheel()
                        } label: {
                            Label(isSpinning ? "正在纠结中..." : "今天吃什么 · 随机抽签", systemImage: "dice.fill")
                                .font(.headline)
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(theme.primary, in: Capsule())
                        }
                        .disabled(isSpinning || wheelSpots.isEmpty)

                        if let win = winner {
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Text("就决定是你了！")
                                        .font(.caption.bold())
                                        .foregroundStyle(theme.primary)
                                    Spacer()
                                    Text("人均 ¥\(win.avgPrice)")
                                        .font(.caption.bold())
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 3)
                                        .background(theme.primary.opacity(0.14), in: Capsule())
                                        .foregroundStyle(theme.primary)
                                }
                                Text(win.name)
                                    .font(.title3.bold())
                                Text("招牌：\(win.signatureDishes)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                Text("位置：\(win.area.label) · \(win.locationHint)")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(theme.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                    }
                }

                // Recent Draws
                if !viewModel.state.recentDraws.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("最近抽中")
                            .font(.caption.bold())
                            .foregroundStyle(.secondary)
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                ForEach(viewModel.state.recentDraws, id: \.self) { name in
                                    Text(name)
                                        .font(.caption2)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 5)
                                        .background(.ultraThinMaterial, in: Capsule())
                                }
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }

                // Spot Directory
                HStack {
                    Text("候选档口与周边好店 (\(filteredSpots.count))")
                        .font(.headline)
                    Spacer()
                    Button("恢复默认") {
                        AppleHaptics.light()
                        viewModel.restoreDefaultCanteenSpots(campus: selectedCampus)
                    }
                    .font(.caption.bold())
                    .foregroundStyle(theme.primary)
                }

                LazyVStack(spacing: 10) {
                    ForEach(filteredSpots) { spot in
                        LiquidGlassCard(cornerRadius: 16, padding: 12) {
                            HStack(alignment: .top, spacing: 10) {
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack(spacing: 6) {
                                        Text(spot.name)
                                            .font(.subheadline.bold())
                                        Text(spot.area.label)
                                            .font(.caption2.bold())
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 2)
                                            .background(theme.primary.opacity(0.12), in: Capsule())
                                            .foregroundStyle(theme.primary)
                                    }
                                    Text(spot.signatureDishes)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(2)
                                    Text(spot.locationHint)
                                        .font(.caption2)
                                        .foregroundStyle(.tertiary)
                                        .lineLimit(1)
                                }
                                Spacer()
                                VStack(alignment: .trailing, spacing: 8) {
                                    Text("¥\(spot.avgPrice)")
                                        .font(.subheadline.bold())
                                        .monospacedDigit()
                                        .foregroundStyle(theme.primary)
                                    Button {
                                        AppleHaptics.warning()
                                        viewModel.deleteCanteenSpot(spot.id)
                                    } label: {
                                        Image(systemName: "trash")
                                            .font(.caption)
                                            .foregroundStyle(.red.opacity(0.75))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 100)
        }
        .sheet(isPresented: $showAddSpotSheet) {
            AddCanteenSpotSheet(campus: selectedCampus, primaryColor: theme.primary) { name, area, dishes, price, hint in
                viewModel.addCustomCanteenSpot(
                    name: name,
                    area: area,
                    signatureDishes: dishes,
                    avgPrice: price,
                    locationHint: hint
                )
            }
        }
    }

    private func areaChip(label: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button {
            AppleHaptics.tick()
            withAnimation(.spring(response: 0.25, dampingFraction: 0.8)) {
                action()
            }
        } label: {
            Text(label)
                .font(.caption.weight(isSelected ? .bold : .medium))
                .foregroundStyle(isSelected ? .white : .primary)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(Capsule().fill(isSelected ? theme.primary : Color.primary.opacity(0.07)))
        }
        .buttonStyle(.plain)
    }

    private func spinWheel() {
        guard !isSpinning, !wheelSpots.isEmpty else { return }
        isSpinning = true
        AppleHaptics.medium()

        let count = wheelSpots.count
        let targetIndex = Int.random(in: 0..<count)
        let sliceAngle = 360.0 / Double(count)
        let targetCenter = Double(targetIndex) * sliceAngle + sliceAngle / 2.0
        let extraSpins = Double(Int.random(in: 5...7)) * 360.0
        let currentMod = wheelRotation.truncatingRemainder(dividingBy: 360.0)
        let desiredEndMod = (360.0 - targetCenter).truncatingRemainder(dividingBy: 360.0)
        let delta = (desiredEndMod - currentMod + 360.0).truncatingRemainder(dividingBy: 360.0)
        let finalAngle = wheelRotation + extraSpins + delta

        withAnimation(.timingCurve(0.12, 0.86, 0.22, 1.0, duration: 3.2)) {
            wheelRotation = finalAngle
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 3.25) {
            let picked = wheelSpots[targetIndex]
            winner = picked
            viewModel.recordCanteenDraw(picked.name)
            AppleHaptics.success()
            isSpinning = false
        }
    }
}

private struct RouletteWheelView: View {
    let spots: [CanteenSpot]
    let rotationDegrees: Double

    private let wheelColors: [Color] = [
        Color(hex: 0x9B1B30),
        Color(hex: 0x15616D),
        Color(hex: 0xC26A0A),
        Color(hex: 0x2A7A4B),
        Color(hex: 0x635199),
        Color(hex: 0x2158D6),
    ]

    var body: some View {
        GeometryReader { geo in
            let size = min(geo.size.width, geo.size.height)
            let radius = size / 2
            let center = CGPoint(x: radius, y: radius)
            let sliceAngle = 360.0 / Double(max(1, spots.count))

            ZStack {
                ForEach(Array(spots.enumerated()), id: \.element.id) { idx, spot in
                    let startAngle = Angle.degrees(Double(idx) * sliceAngle - 90)
                    let endAngle = Angle.degrees(Double(idx + 1) * sliceAngle - 90)
                    let midAngle = Angle.degrees((Double(idx) + 0.5) * sliceAngle - 90)

                    Path { path in
                        path.move(to: center)
                        path.addArc(center: center, radius: radius, startAngle: startAngle, endAngle: endAngle, clockwise: false)
                        path.closeSubpath()
                    }
                    .fill(wheelColors[idx % wheelColors.count].opacity(0.9))
                    .overlay(
                        Path { path in
                            path.move(to: center)
                            path.addArc(center: center, radius: radius, startAngle: startAngle, endAngle: endAngle, clockwise: false)
                            path.closeSubpath()
                        }
                        .stroke(Color.white.opacity(0.55), lineWidth: 1)
                    )

                    let shortName = spot.name.components(separatedBy: "·").last?.trimmingCharacters(in: .whitespaces) ?? spot.name
                    Text(String(shortName.prefix(7)))
                        .font(.system(size: spots.count > 8 ? 9 : 10, weight: .bold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .frame(width: radius * 0.62, alignment: .trailing)
                        .offset(x: radius * 0.36)
                        .rotationEffect(midAngle)
                }
            }
            .rotationEffect(.degrees(rotationDegrees))
            .overlay(Circle().strokeBorder(Color.white.opacity(0.8), lineWidth: 3))
            .shadow(color: Color.black.opacity(0.18), radius: 10, x: 0, y: 5)
        }
    }
}

private struct AddCanteenSpotSheet: View {
    let campus: ZzuCampus
    let primaryColor: Color
    let onSave: (String, CampusArea, String, Int, String) -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var area: CampusArea
    @State private var dishes = ""
    @State private var priceText = "15"
    @State private var hint = ""

    init(campus: ZzuCampus, primaryColor: Color, onSave: @escaping (String, CampusArea, String, Int, String) -> Void) {
        self.campus = campus
        self.primaryColor = primaryColor
        self.onSave = onSave
        _area = State(initialValue: CampusArea.defaultCustomAreaFor(campus))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("店铺信息") {
                    TextField("店名 / 档口名（必填）", text: $name)
                    Picker("所属区域", selection: $area) {
                        ForEach(CampusArea.areasFor(campus)) { a in
                            Text(a.label).tag(a)
                        }
                    }
                    TextField("招牌菜品（如 腊味煲仔饭）", text: $dishes)
                    TextField("人均价格（元）", text: $priceText)
                        .keyboardType(.numberPad)
                    TextField("位置提示（选填）", text: $hint)
                }
            }
            .navigationTitle("添加私藏好店")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !cleanName.isEmpty else { return }
                        onSave(cleanName, area, dishes, Int(priceText) ?? 15, hint)
                        AppleHaptics.success()
                        dismiss()
                    }
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}
