import SwiftUI

struct GpaView: View {
    @ObservedObject var viewModel: CampusViewModel
    let onOpenPortalImport: () -> Void
    let onOpenThemePicker: () -> Void

    @State private var showAddCourse = false
    @State private var editingCourse: GpaCourse?
    @State private var showPriorSheet = false

    @Environment(\.colorScheme) private var colorScheme

    private var theme: ThemeColors {
        ThemeColors.forPalette(viewModel.state.themePalette, isDark: colorScheme == .dark)
    }

    private var summary: GpaSummary {
        GpaCalculator.summarize(
            courses: viewModel.state.gpaCourses,
            mode: viewModel.state.gpaMode,
            priorCredits: viewModel.state.priorCredits,
            priorGpa: viewModel.state.priorGpa
        )
    }

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(spacing: 14) {
                // Header
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("GPA 绩点模拟器")
                            .font(.title2.bold())
                        Text("导入成绩自动固定防误滑，模拟课程可滑动测算")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    GlassCircleButton(systemName: "arrow.down.circle.fill", tint: theme.primary, accessibilityLabel: "教务导入成绩") {
                        onOpenPortalImport()
                    }
                    GlassCircleButton(systemName: "plus", tint: theme.primary, accessibilityLabel: "添加课程") {
                        showAddCourse = true
                    }
                    GlassCircleButton(systemName: "paintpalette.fill", tint: theme.primary, accessibilityLabel: "主题外观") {
                        onOpenThemePicker()
                    }
                }

                // Hero GPA Dashboard Card
                LiquidGlassCard(cornerRadius: 22, padding: 16) {
                    VStack(spacing: 12) {
                        HStack(alignment: .firstTextBaseline) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("本学期 GPA")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                HStack(alignment: .firstTextBaseline, spacing: 4) {
                                    Text(String(format: "%.2f", summary.semesterGpa))
                                        .font(.system(size: 38, weight: .heavy, design: .rounded))
                                        .monospacedDigit()
                                        .foregroundStyle(theme.primary)
                                    Text("/ \(String(format: "%.1f", viewModel.state.gpaMode.maxScale))")
                                        .font(.subheadline.bold())
                                        .foregroundStyle(.secondary)
                                }
                            }
                            Spacer()
                            VStack(alignment: .trailing, spacing: 4) {
                                Text("累计 GPA")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                Text(String(format: "%.2f", summary.cumulativeGpa))
                                    .font(.title2.bold())
                                    .monospacedDigit()
                                Text("加权均分 \(String(format: "%.1f", summary.weightedAverageScore))")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }

                        Divider().opacity(0.4)

                        HStack {
                            Label(summary.standingHint, systemImage: "sparkles")
                                .font(.caption.weight(.medium))
                                .foregroundStyle(theme.primary)
                            Spacer()
                        }

                        HStack {
                            Text("计入绩点 \(GpaCalculator.formatCredit(summary.gpaCredits)) 学分")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                            if summary.excludedCourseCount > 0 {
                                Text("· 已排除 \(summary.excludedCourseCount) 门选修")
                                    .font(.caption2)
                                    .foregroundStyle(.orange)
                            }
                            Spacer()
                            Button {
                                showPriorSheet = true
                            } label: {
                                Text("历史基线：\(GpaCalculator.formatCredit(viewModel.state.priorCredits))学分 / \(String(format: "%.2f", viewModel.state.priorGpa))")
                                    .font(.caption2.bold())
                                    .foregroundStyle(theme.primary)
                            }
                        }
                    }
                }

                // Mode Picker
                VStack(alignment: .leading, spacing: 6) {
                    Picker("绩点制式", selection: Binding(
                        get: { viewModel.state.gpaMode },
                        set: {
                            AppleHaptics.tick()
                            viewModel.setGpaMode($0)
                        }
                    )) {
                        ForEach(GpaMode.allCases) { m in
                            Text(m.label).tag(m)
                        }
                    }
                    .pickerStyle(.segmented)

                    Text(viewModel.state.gpaMode.formulaHint)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 4)
                }

                // Quick actions
                HStack(spacing: 10) {
                    Button {
                        AppleHaptics.light()
                        viewModel.importGpaCoursesFromSchedule()
                    } label: {
                        Label("从课表导入", systemImage: "calendar.badge.plus")
                            .font(.caption.bold())
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 9)
                            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(theme.primary)

                    Button {
                        AppleHaptics.light()
                        onOpenPortalImport()
                    } label: {
                        Label("教务抓取成绩", systemImage: "globe")
                            .font(.caption.bold())
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 9)
                            .background(theme.primary.opacity(0.14), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(theme.primary)
                }

                // Course list
                LazyVStack(spacing: 10) {
                    ForEach(viewModel.state.gpaCourses) { course in
                        gpaCourseCard(course)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 100)
        }
        .sheet(isPresented: $showAddCourse) {
            GpaCourseEditorSheet(existing: nil, primaryColor: theme.primary) { created in
                viewModel.saveGpaCourse(created)
            }
        }
        .sheet(item: $editingCourse) { course in
            GpaCourseEditorSheet(existing: course, primaryColor: theme.primary) { updated in
                viewModel.saveGpaCourse(updated)
            }
        }
        .sheet(isPresented: $showPriorSheet) {
            PriorBaselineSheet(
                priorCredits: viewModel.state.priorCredits,
                priorGpa: viewModel.state.priorGpa,
                maxScale: viewModel.state.gpaMode.maxScale
            ) { credits, gpa in
                viewModel.updatePriorBaseline(credits: credits, gpa: gpa)
            }
        }
    }

    private func gpaCourseCard(_ course: GpaCourse) -> some View {
        let gp = GpaCalculator.coursePoint(course, mode: viewModel.state.gpaMode)
        let boostHint = course.countInGpa && !course.isLocked
            ? GpaCalculator.nextZzuBracketHint(score: course.score, mode: viewModel.state.gpaMode)
            : nil

        return LiquidGlassCard(cornerRadius: 18, padding: 14) {
            VStack(spacing: 10) {
                HStack(alignment: .center, spacing: 8) {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Text(course.name)
                                .font(.headline)
                                .lineLimit(1)
                            if !course.countInGpa {
                                Text("不计绩点")
                                    .font(.system(size: 10, weight: .bold))
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Color.orange.opacity(0.16), in: Capsule())
                                    .foregroundStyle(.orange)
                            }
                        }
                        HStack(spacing: 8) {
                            Text("\(GpaCalculator.formatCredit(course.credit)) 学分")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            if let gp {
                                Text("绩点 \(String(format: "%.2f", gp))")
                                    .font(.caption.bold())
                                    .monospacedDigit()
                                    .foregroundStyle(theme.primary)
                            }
                            if let hint = boostHint {
                                Text(hint)
                                    .font(.caption2.bold())
                                    .foregroundStyle(.orange)
                            }
                        }
                    }

                    Spacer()

                    Text("\(course.score)")
                        .font(.system(size: 24, weight: .heavy, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(course.score >= 60 ? theme.primary : .red)
                }

                // Controls bar
                HStack(spacing: 8) {
                    Button {
                        AppleHaptics.tick()
                        viewModel.toggleGpaCourseLocked(course.id)
                    } label: {
                        Label(course.isLocked ? "已固定" : "可模拟", systemImage: course.isLocked ? "lock.fill" : "lock.open")
                            .font(.caption2.bold())
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background((course.isLocked ? Color.secondary : theme.primary).opacity(0.14), in: Capsule())
                            .foregroundStyle(course.isLocked ? .secondary : theme.primary)
                    }
                    .buttonStyle(.plain)

                    Button {
                        AppleHaptics.tick()
                        viewModel.toggleGpaCourseCountInGpa(course.id)
                    } label: {
                        Text(course.countInGpa ? "计入绩点" : "已排除")
                            .font(.caption2.bold())
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background((course.countInGpa ? Color.green : Color.orange).opacity(0.14), in: Capsule())
                            .foregroundStyle(course.countInGpa ? .green : .orange)
                    }
                    .buttonStyle(.plain)

                    Spacer()

                    Button {
                        editingCourse = course
                    } label: {
                        Image(systemName: "pencil")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .padding(6)
                    }
                    .buttonStyle(.plain)

                    Button {
                        AppleHaptics.warning()
                        viewModel.deleteGpaCourse(course.id)
                    } label: {
                        Image(systemName: "trash")
                            .font(.caption)
                            .foregroundStyle(.red.opacity(0.8))
                            .padding(6)
                    }
                    .buttonStyle(.plain)
                }

                // Slider (only shown when unlocked to prevent accidental scroll edits)
                if !course.isLocked {
                    Slider(
                        value: Binding(
                            get: { Double(course.score) },
                            set: { newVal in
                                let rounded = Int(newVal.rounded())
                                if rounded != course.score {
                                    if [60, 65, 70, 75, 80, 85, 90].contains(rounded) {
                                        AppleHaptics.tick()
                                    }
                                    viewModel.updateGpaCourseScore(course.id, newScore: rounded)
                                }
                            }
                        ),
                        in: 0...100,
                        step: 1
                    )
                    .tint(theme.primary)
                }
            }
            .contentShape(Rectangle())
            .onTapGesture {
                editingCourse = course
            }
        }
    }
}

private struct GpaCourseEditorSheet: View {
    let existing: GpaCourse?
    let primaryColor: Color
    let onSave: (GpaCourse) -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var creditText = "3.0"
    @State private var scoreText = "85"
    @State private var isLocked = false
    @State private var countInGpa = true

    private let quickGrades: [(String, Int)] = [
        ("优 95", 95), ("良 85", 85), ("通过 80", 80), ("中 75", 75), ("及格 65", 65), ("不及格 0", 0),
    ]

    var body: some View {
        NavigationStack {
            Form {
                Section("课程成绩") {
                    TextField("课程名称", text: $name)
                    TextField("学分（0.25~20.0）", text: $creditText)
                        .keyboardType(.decimalPad)
                    TextField("分数（0~100）", text: $scoreText)
                        .keyboardType(.numberPad)
                }
                Section("五级制 / 三级制快速填入") {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 76))], spacing: 8) {
                        ForEach(quickGrades, id: \.0) { label, val in
                            Button(label) {
                                AppleHaptics.tick()
                                scoreText = "\(val)"
                            }
                            .font(.caption.bold())
                            .padding(.vertical, 6)
                            .frame(maxWidth: .infinity)
                            .background(primaryColor.opacity(0.12), in: Capsule())
                            .foregroundStyle(primaryColor)
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 4)
                }
                Section("计算选项") {
                    Toggle("计入 GPA 绩点计算", isOn: $countInGpa)
                    Toggle("固定真实成绩（隐藏滑块防误滑）", isOn: $isLocked)
                }
            }
            .navigationTitle(existing == nil ? "添加绩点课程" : "编辑课程成绩")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !cleanName.isEmpty else { return }
                        let credit = Double(creditText) ?? 2.0
                        let score = Int(scoreText) ?? 85
                        let item = GpaCourse(
                            id: existing?.id ?? UUID().uuidString,
                            name: cleanName,
                            credit: min(20.0, max(0.25, credit)),
                            score: min(100, max(0, score)),
                            isLocked: isLocked,
                            countInGpa: countInGpa,
                            officialGradePoint: existing?.officialGradePoint
                        )
                        AppleHaptics.success()
                        onSave(item)
                        dismiss()
                    }
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .onAppear {
                if let c = existing {
                    name = c.name
                    creditText = GpaCalculator.formatCredit(c.credit)
                    scoreText = "\(c.score)"
                    isLocked = c.isLocked
                    countInGpa = c.countInGpa
                }
            }
        }
    }
}

private struct PriorBaselineSheet: View {
    let priorCredits: Double
    let priorGpa: Double
    let maxScale: Double
    let onSave: (Double, Double) -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var creditsText = ""
    @State private var gpaText = ""

    var body: some View {
        NavigationStack {
            Form {
                Section(footer: Text("填写此前已修总学分与历史平均绩点，用于实时测算累计 GPA。")) {
                    TextField("历史已修学分", text: $creditsText)
                        .keyboardType(.decimalPad)
                    TextField("历史平均绩点（0~\(String(format: "%.1f", maxScale))）", text: $gpaText)
                        .keyboardType(.decimalPad)
                }
            }
            .navigationTitle("历史学分与绩点基线")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        let c = Double(creditsText) ?? 0.0
                        let g = Double(gpaText) ?? 0.0
                        onSave(max(0.0, c), min(maxScale, max(0.0, g)))
                        dismiss()
                    }
                }
            }
            .onAppear {
                creditsText = GpaCalculator.formatCredit(priorCredits)
                gpaText = String(format: "%.2f", priorGpa)
            }
        }
        .presentationDetents([.medium])
    }
}
