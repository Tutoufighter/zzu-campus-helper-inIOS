import SwiftUI

struct StudyView: View {
    @ObservedObject var viewModel: CampusViewModel
    let onOpenThemePicker: () -> Void

    @State private var selectedDomain: StudyDomain? = nil
    @State private var wheelRotation: Double = 0
    @State private var isSpinning = false
    @State private var winner: StudyTopic? = nil
    @State private var showAddTopicSheet = false
    @State private var wheelOffset: Int = 0

    @Environment(\.colorScheme) private var colorScheme

    private var theme: ThemeColors {
        ThemeColors.forPalette(viewModel.state.themePalette, isDark: colorScheme == .dark)
    }

    private var allTopics: [StudyTopic] {
        viewModel.state.studyTopics
    }

    private var filteredTopics: [StudyTopic] {
        guard let domain = selectedDomain else {
            return allTopics
        }
        return allTopics.filter { $0.domain == domain }
    }

    private var wheelTopics: [StudyTopic] {
        let list = filteredTopics
        guard list.count > 12 else { return list }
        let start = wheelOffset % list.count
        var picked: [StudyTopic] = []
        for i in 0..<12 {
            picked.append(list[(start + i) % list.count])
        }
        return picked
    }

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(spacing: 14) {
                // Header
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("今天学什么")
                            .font(.title2.bold())
                        Text("后端开发初学者 · 随机转盘抽签")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    GlassCircleButton(systemName: "plus", tint: theme.primary, accessibilityLabel: "添加学习主题") {
                        showAddTopicSheet = true
                    }
                    GlassCircleButton(systemName: "paintpalette.fill", tint: theme.primary, accessibilityLabel: "主题外观") {
                        onOpenThemePicker()
                    }
                }

                // Domain Filter Chips
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        domainChip(label: "全部 (\(allTopics.count))", isSelected: selectedDomain == nil) {
                            selectedDomain = nil
                            wheelOffset = 0
                        }
                        ForEach(StudyDomain.allCases) { domain in
                            let count = allTopics.filter { $0.domain == domain }.count
                            domainChip(label: "\(domain.label) (\(count))", isSelected: selectedDomain == domain) {
                                selectedDomain = domain
                                wheelOffset = 0
                            }
                        }
                    }
                }

                // Roulette Wheel Card
                LiquidGlassCard(cornerRadius: 24, padding: 18) {
                    VStack(spacing: 16) {
                        ZStack {
                            if wheelTopics.isEmpty {
                                Text("当前领域暂无知识点，可点击右上角添加或恢复默认")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                    .frame(height: 220)
                            } else {
                                StudyRouletteWheelView(topics: wheelTopics, rotationDegrees: wheelRotation)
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
                                .disabled(isSpinning || wheelTopics.isEmpty)
                            }
                        }

                        HStack(spacing: 10) {
                            Button {
                                spinWheel()
                            } label: {
                                Label(isSpinning ? "正在抽取中..." : "今天学什么 · 随机抽签", systemImage: "dice.fill")
                                    .font(.headline)
                                    .foregroundStyle(.white)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 12)
                                    .background(theme.primary, in: Capsule())
                            }
                            .disabled(isSpinning || wheelTopics.isEmpty)

                            if filteredTopics.count > 12 {
                                Button {
                                    AppleHaptics.tick()
                                    wheelOffset = (wheelOffset + 6) % max(1, filteredTopics.count)
                                } label: {
                                    Image(systemName: "shuffle")
                                        .font(.headline)
                                        .foregroundStyle(theme.primary)
                                        .frame(width: 44, height: 44)
                                        .background(theme.primary.opacity(0.14), in: Circle())
                                }
                                .disabled(isSpinning)
                                .accessibilityLabel("换一批转盘候选")
                            }
                        }

                        if let win = winner {
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Text("今日学习任务就决定是它！")
                                        .font(.caption.bold())
                                        .foregroundStyle(theme.primary)
                                    Spacer()
                                    Text("约 \(win.suggestedMinutes) 分钟")
                                        .font(.caption.bold())
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 3)
                                        .background(theme.primary.opacity(0.14), in: Capsule())
                                        .foregroundStyle(theme.primary)
                                }
                                HStack(spacing: 6) {
                                    Text(win.title)
                                        .font(.title3.bold())
                                    Text(win.domain.label)
                                        .font(.caption2.bold())
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(Color.primary.opacity(0.08), in: Capsule())
                                        .foregroundStyle(.secondary)
                                }
                                Text("学习要点：\(win.summary)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                if !win.resourceHint.isEmpty {
                                    Text("动手建议：\(win.resourceHint)")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(theme.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                    }
                }

                // Recent Study Draws
                if !viewModel.state.recentStudyDraws.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("最近抽中")
                            .font(.caption.bold())
                            .foregroundStyle(.secondary)
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                ForEach(viewModel.state.recentStudyDraws, id: \.self) { name in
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

                // Topic Directory
                HStack {
                    Text("后端初学者知识库 (\(filteredTopics.count))")
                        .font(.headline)
                    Spacer()
                    Button("恢复默认") {
                        AppleHaptics.light()
                        viewModel.restoreDefaultStudyTopics()
                    }
                    .font(.caption.bold())
                    .foregroundStyle(theme.primary)
                }

                LazyVStack(spacing: 10) {
                    ForEach(filteredTopics) { topic in
                        LiquidGlassCard(cornerRadius: 16, padding: 12) {
                            HStack(alignment: .top, spacing: 10) {
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack(spacing: 6) {
                                        Text(topic.title)
                                            .font(.subheadline.bold())
                                        Text(topic.domain.label)
                                            .font(.caption2.bold())
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 2)
                                            .background(theme.primary.opacity(0.12), in: Capsule())
                                            .foregroundStyle(theme.primary)
                                    }
                                    Text(topic.summary)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(2)
                                    if !topic.resourceHint.isEmpty {
                                        Text(topic.resourceHint)
                                            .font(.caption2)
                                            .foregroundStyle(.tertiary)
                                            .lineLimit(1)
                                    }
                                }
                                Spacer()
                                VStack(alignment: .trailing, spacing: 8) {
                                    Text("\(topic.suggestedMinutes)m")
                                        .font(.subheadline.bold())
                                        .monospacedDigit()
                                        .foregroundStyle(theme.primary)
                                    Button {
                                        AppleHaptics.warning()
                                        viewModel.deleteStudyTopic(topic.id)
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
        .sheet(isPresented: $showAddTopicSheet) {
            AddStudyTopicSheet(
                initialDomain: selectedDomain ?? .languageAndBase,
                primaryColor: theme.primary
            ) { title, domain, summary, minutes, hint in
                viewModel.addCustomStudyTopic(
                    title: title,
                    domain: domain,
                    summary: summary,
                    suggestedMinutes: minutes,
                    resourceHint: hint
                )
            }
        }
    }

    private func domainChip(label: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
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
        guard !isSpinning, !wheelTopics.isEmpty else { return }
        isSpinning = true
        AppleHaptics.medium()

        let currentPool = wheelTopics
        let count = currentPool.count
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
            let picked = currentPool[targetIndex]
            winner = picked
            viewModel.recordStudyDraw(picked.title)
            AppleHaptics.success()
            isSpinning = false
        }
    }
}

private struct StudyRouletteWheelView: View {
    let topics: [StudyTopic]
    let rotationDegrees: Double

    private let wheelColors: [Color] = [
        Color(hex: 0x2952A3),
        Color(hex: 0x0F6B75),
        Color(hex: 0x635199),
        Color(hex: 0x2A7A4B),
        Color(hex: 0xC26A0A),
        Color(hex: 0x9B1B30),
    ]

    var body: some View {
        GeometryReader { geo in
            let size = min(geo.size.width, geo.size.height)
            let radius = size / 2
            let center = CGPoint(x: radius, y: radius)
            let sliceAngle = 360.0 / Double(max(1, topics.count))

            ZStack {
                ForEach(Array(topics.enumerated()), id: \.element.id) { idx, topic in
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

                    Text(String(topic.title.prefix(7)))
                        .font(.system(size: topics.count > 8 ? 9 : 10, weight: .bold))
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

private struct AddStudyTopicSheet: View {
    let initialDomain: StudyDomain
    let primaryColor: Color
    let onSave: (String, StudyDomain, String, Int, String) -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var title = ""
    @State private var domain: StudyDomain
    @State private var summary = ""
    @State private var minutesText = "45"
    @State private var resourceHint = ""

    init(
        initialDomain: StudyDomain,
        primaryColor: Color,
        onSave: @escaping (String, StudyDomain, String, Int, String) -> Void
    ) {
        self.initialDomain = initialDomain
        self.primaryColor = primaryColor
        self.onSave = onSave
        _domain = State(initialValue: initialDomain)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("学习主题") {
                    TextField("主题名称（必填，如 MySQL 慢查询排查）", text: $title)
                    Picker("所属领域", selection: $domain) {
                        ForEach(StudyDomain.allCases) { d in
                            Text(d.label).tag(d)
                        }
                    }
                    TextField("建议时长（分钟）", text: $minutesText)
                        .keyboardType(.numberPad)
                }
                Section("学习要点与动手建议") {
                    TextField("核心概念或学习目标（选填）", text: $summary, axis: .vertical)
                        .lineLimit(2...4)
                    TextField("实践练习或参考资料提示（选填）", text: $resourceHint, axis: .vertical)
                        .lineLimit(2...4)
                }
            }
            .navigationTitle("添加学习主题")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !cleanTitle.isEmpty else { return }
                        onSave(cleanTitle, domain, summary, Int(minutesText) ?? 45, resourceHint)
                        AppleHaptics.success()
                        dismiss()
                    }
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}
