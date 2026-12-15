import SwiftUI

struct ScheduleView: View {
    @ObservedObject var viewModel: CampusViewModel
    let onOpenPortalImport: () -> Void
    let onOpenThemePicker: () -> Void

    @State private var showWeekend = true
    @State private var inspectedCourse: CourseItem?
    @State private var editingCourse: CourseItem?
    @State private var showAddCourse = false
    @State private var showSemesterDateSheet = false
    @State private var showClearConfirm = false

    @Environment(\.colorScheme) private var colorScheme

    private var theme: ThemeColors {
        ThemeColors.forPalette(viewModel.state.themePalette, isDark: colorScheme == .dark)
    }

    private var activeWeekCourses: [CourseItem] {
        viewModel.state.courses.filter { $0.isActiveInWeek(viewModel.state.currentWeek) }
    }

    private var visibleDays: Int { showWeekend ? 7 : 5 }
    private var todayIsoWeekday: Int { DateHelper.isoWeekday() }

    private var weekDates: [Date]? {
        ZzuScheduleMeta.weekDates(
            semesterStartDateIso: viewModel.state.semesterStartDateIso,
            week: viewModel.state.currentWeek
        )
    }

    private var nextCourse: CourseItem? {
        let now = Date()
        let cal = DateHelper.calendar
        let nowMin = cal.component(.hour, from: now) * 60 + cal.component(.minute, from: now)
        let todayCourses = activeWeekCourses
            .filter { $0.dayOfWeek == todayIsoWeekday }
            .sorted { $0.startPeriod < $1.startPeriod }
        if let upcomingToday = todayCourses.first(where: { c in
            let endMin = ZzuScheduleMeta.periodSlots.first(where: { $0.period == c.endPeriod })?.endMinutesFromMidnight ?? 0
            return endMin >= nowMin
        }) {
            return upcomingToday
        }
        return activeWeekCourses
            .sorted {
                let d1 = ($0.dayOfWeek - todayIsoWeekday + 7) % 7
                let d2 = ($1.dayOfWeek - todayIsoWeekday + 7) % 7
                let adj1 = d1 == 0 ? 7 : d1
                let adj2 = d2 == 0 ? 7 : d2
                if adj1 != adj2 { return adj1 < adj2 }
                return $0.startPeriod < $1.startPeriod
            }
            .first
    }

    var body: some View {
        VStack(spacing: 8) {
            headerBar
            if let next = nextCourse {
                nextCourseBanner(next)
            }
            scheduleGrid
        }
        .padding(.horizontal, 10)
        .padding(.top, 6)
        .padding(.bottom, 86)
        .sheet(item: $inspectedCourse) { course in
            CourseDetailSheet(
                course: course,
                primaryColor: theme.primary,
                onEdit: {
                    inspectedCourse = nil
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                        editingCourse = course
                    }
                },
                onDelete: {
                    viewModel.deleteCourse(course.id)
                    inspectedCourse = nil
                }
            )
        }
        .sheet(item: $editingCourse) { course in
            CourseEditorSheet(existing: course, primaryColor: theme.primary) { updated in
                viewModel.addOrUpdateCourse(updated)
            }
        }
        .sheet(isPresented: $showAddCourse) {
            CourseEditorSheet(existing: nil, primaryColor: theme.primary) { created in
                viewModel.addOrUpdateCourse(created)
            }
        }
        .sheet(isPresented: $showSemesterDateSheet) {
            SemesterStartDateSheet(
                currentIso: viewModel.state.semesterStartDateIso,
                primaryColor: theme.primary
            ) { newIso in
                viewModel.setSemesterStartDate(newIso)
            }
        }
        .confirmationDialog("确定清空全部课程吗？", isPresented: $showClearConfirm, titleVisibility: .visible) {
            Button("清空全部课程", role: .destructive) {
                viewModel.clearCourses()
            }
            Button("取消", role: .cancel) {}
        }
    }

    private var headerBar: some View {
        HStack(spacing: 8) {
            // Week switcher pill
            HStack(spacing: 4) {
                Button {
                    AppleHaptics.tick()
                    viewModel.setCurrentWeek(viewModel.state.currentWeek - 1)
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 13, weight: .bold))
                        .frame(width: 28, height: 28)
                }
                .disabled(viewModel.state.currentWeek <= 1)

                Text("第 \(viewModel.state.currentWeek) 周")
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .frame(minWidth: 56)

                Button {
                    AppleHaptics.tick()
                    viewModel.setCurrentWeek(viewModel.state.currentWeek + 1)
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 13, weight: .bold))
                        .frame(width: 28, height: 28)
                }
                .disabled(viewModel.state.currentWeek >= 25)
            }
            .foregroundStyle(theme.primary)
            .padding(.horizontal, 6)
            .padding(.vertical, 4)
            .background(.ultraThinMaterial, in: Capsule())
            .overlay(Capsule().strokeBorder(Color.white.opacity(colorScheme == .dark ? 0.16 : 0.7), lineWidth: 0.7))

            // 5/7 day toggle
            Button {
                AppleHaptics.tick()
                withAnimation(.spring(response: 0.28, dampingFraction: 0.8)) {
                    showWeekend.toggle()
                }
            } label: {
                Text(showWeekend ? "7天" : "5天")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(showWeekend ? theme.primary : .secondary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(.ultraThinMaterial, in: Capsule())
            }
            .buttonStyle(.plain)

            Spacer()

            GlassCircleButton(systemName: "arrow.down.circle.fill", tint: theme.primary, accessibilityLabel: "教务导入") {
                onOpenPortalImport()
            }
            GlassCircleButton(systemName: "plus", tint: theme.primary, accessibilityLabel: "添加课程") {
                showAddCourse = true
            }
            GlassCircleButton(systemName: "paintpalette.fill", tint: theme.primary, accessibilityLabel: "主题外观") {
                onOpenThemePicker()
            }

            Menu {
                Button {
                    showSemesterDateSheet = true
                } label: {
                    Label("设置开学日期", systemImage: "calendar.badge.clock")
                }
                Button {
                    viewModel.restoreSampleCourses()
                } label: {
                    Label("恢复示例课表", systemImage: "arrow.counterclockwise")
                }
                Divider()
                Button(role: .destructive) {
                    showClearConfirm = true
                } label: {
                    Label("清空课表", systemImage: "trash")
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(theme.primary)
                    .frame(width: 34, height: 34)
                    .background(.ultraThinMaterial, in: Circle())
            }
        }
    }

    private func nextCourseBanner(_ course: CourseItem) -> some View {
        let dayLabel = ZzuScheduleMeta.dayLabels[min(6, max(0, course.dayOfWeek - 1))]
        let isToday = course.dayOfWeek == todayIsoWeekday
        return Button {
            AppleHaptics.light()
            inspectedCourse = course
        } label: {
            LiquidGlassCard(cornerRadius: 14, padding: 10) {
                HStack(spacing: 10) {
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(ThemeColors.coursePalette[abs(course.colorIndex) % ThemeColors.coursePalette.count])
                        .frame(width: 4, height: 30)
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(isToday ? "今日下节" : "近期课程")
                                .font(.system(size: 10, weight: .bold))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(theme.primary.opacity(0.14), in: Capsule())
                                .foregroundStyle(theme.primary)
                            Text(course.name)
                                .font(.system(size: 13, weight: .semibold))
                                .lineLimit(1)
                        }
                        Text("\(dayLabel) · \(ZzuScheduleMeta.formatPeriodRange(startPeriod: course.startPeriod, endPeriod: course.endPeriod)) · \(course.location)")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
            }
        }
        .buttonStyle(.plain)
    }

    private var scheduleGrid: some View {
        let timeColWidth: CGFloat = 34
        let rowHeight: CGFloat = 56
        return LiquidGlassCard(cornerRadius: 18, padding: 6) {
            VStack(spacing: 4) {
                // Weekday header row
                HStack(spacing: 2) {
                    Text("节")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.secondary)
                        .frame(width: timeColWidth)

                    ForEach(1...visibleDays, id: \.self) { day in
                        let isToday = day == todayIsoWeekday
                        VStack(spacing: 1) {
                            Text(ZzuScheduleMeta.dayLabels[day - 1])
                                .font(.system(size: 11, weight: isToday ? .bold : .medium))
                                .foregroundStyle(isToday ? theme.primary : .primary)
                            if let dates = weekDates, day - 1 < dates.count {
                                Text(DateHelper.shortMonthDay(dates[day - 1]))
                                    .font(.system(size: 9))
                                    .monospacedDigit()
                                    .foregroundStyle(isToday ? theme.primary : .secondary)
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 4)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(isToday ? theme.primary.opacity(0.14) : Color.clear)
                        )
                    }
                }

                Divider().opacity(0.4)

                // Scrollable 10-period grid
                ScrollView(.vertical, showsIndicators: false) {
                    HStack(alignment: .top, spacing: 2) {
                        // Left period column
                        VStack(spacing: 0) {
                            ForEach(ZzuScheduleMeta.periodSlots) { slot in
                                VStack(spacing: 1) {
                                    Text("\(slot.period)")
                                        .font(.system(size: 11, weight: .bold))
                                        .monospacedDigit()
                                    Text(slot.startLabel)
                                        .font(.system(size: 8))
                                        .monospacedDigit()
                                        .foregroundStyle(.secondary)
                                }
                                .frame(width: timeColWidth, height: rowHeight)
                            }
                        }

                        // Day columns
                        ForEach(1...visibleDays, id: \.self) { day in
                            let dayCourses = activeWeekCourses.filter { $0.dayOfWeek == day }
                            ZStack(alignment: .topLeading) {
                                // Grid hairlines
                                VStack(spacing: 0) {
                                    ForEach(1...10, id: \.self) { _ in
                                        Rectangle()
                                            .fill(Color.clear)
                                            .frame(height: rowHeight)
                                            .overlay(alignment: .bottom) {
                                                Divider().opacity(0.22)
                                            }
                                    }
                                }

                                // Course blocks
                                ForEach(dayCourses) { course in
                                    let span = max(1, course.endPeriod - course.startPeriod + 1)
                                    let topY = CGFloat(course.startPeriod - 1) * rowHeight + 2
                                    let blockH = CGFloat(span) * rowHeight - 4
                                    let baseColor = ThemeColors.coursePalette[abs(course.colorIndex) % ThemeColors.coursePalette.count]

                                    Button {
                                        AppleHaptics.light()
                                        inspectedCourse = course
                                    } label: {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(course.name)
                                                .font(.system(size: visibleDays == 7 ? 10 : 11, weight: .bold))
                                                .foregroundStyle(.white)
                                                .lineLimit(span >= 2 ? 3 : 2)
                                            Text("@\(course.location)")
                                                .font(.system(size: 9, weight: .medium))
                                                .foregroundStyle(.white.opacity(0.88))
                                                .lineLimit(2)
                                            Spacer(minLength: 0)
                                        }
                                        .padding(4)
                                        .frame(maxWidth: .infinity, minHeight: blockH, maxHeight: blockH, alignment: .topLeading)
                                        .background(
                                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                                .fill(
                                                    LinearGradient(
                                                        colors: [baseColor, baseColor.opacity(0.84)],
                                                        startPoint: .topLeading,
                                                        endPoint: .bottomTrailing
                                                    )
                                                )
                                        )
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                                .strokeBorder(Color.white.opacity(0.26), lineWidth: 0.6)
                                        )
                                        .shadow(color: baseColor.opacity(0.25), radius: 3, x: 0, y: 2)
                                    }
                                    .buttonStyle(.plain)
                                    .padding(.horizontal, 1)
                                    .offset(y: topY)
                                }
                            }
                            .frame(maxWidth: .infinity)
                        }
                    }
                    .padding(.bottom, 12)
                }
            }
        }
    }
}

// MARK: - Course Detail Sheet

private struct CourseDetailSheet: View {
    let course: CourseItem
    let primaryColor: Color
    let onEdit: () -> Void
    let onDelete: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack {
                        Label("时间", systemImage: "clock")
                        Spacer()
                        Text("\(ZzuScheduleMeta.dayLabels[min(6, max(0, course.dayOfWeek - 1))]) · \(ZzuScheduleMeta.formatPeriodRange(startPeriod: course.startPeriod, endPeriod: course.endPeriod))")
                            .foregroundStyle(.secondary)
                    }
                    HStack {
                        Label("地点", systemImage: "mappin.and.ellipse")
                        Spacer()
                        Text(course.location)
                            .foregroundStyle(.secondary)
                    }
                    if !course.teacher.isEmpty {
                        HStack {
                            Label("教师", systemImage: "person")
                            Spacer()
                            Text(course.teacher)
                                .foregroundStyle(.secondary)
                        }
                    }
                    HStack {
                        Label("周次", systemImage: "calendar")
                        Spacer()
                        Text(course.displayWeeksText)
                            .foregroundStyle(.secondary)
                    }
                    HStack {
                        Label("学分", systemImage: "graduationcap")
                        Spacer()
                        Text(GpaCalculator.formatCredit(course.credit))
                            .foregroundStyle(.secondary)
                    }
                }

                Section {
                    Button {
                        onEdit()
                    } label: {
                        Label("编辑课程", systemImage: "pencil")
                            .foregroundStyle(primaryColor)
                    }
                    Button(role: .destructive) {
                        onDelete()
                    } label: {
                        Label("删除课程", systemImage: "trash")
                    }
                }
            }
            .navigationTitle(course.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("关闭") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium])
        .presentationDragIndicator(.visible)
    }
}

// MARK: - Course Editor Sheet

private struct CourseEditorSheet: View {
    let existing: CourseItem?
    let primaryColor: Color
    let onSave: (CourseItem) -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var name: String = ""
    @State private var location: String = ""
    @State private var teacher: String = ""
    @State private var dayOfWeek: Int = 1
    @State private var startPeriod: Int = 1
    @State private var endPeriod: Int = 2
    @State private var startWeek: Int = 1
    @State private var endWeek: Int = 16
    @State private var weekParity: Int = 0
    @State private var creditText: String = "3.0"
    @State private var colorIndex: Int = 0

    var body: some View {
        NavigationStack {
            Form {
                Section("基本信息") {
                    TextField("课程名称（必填）", text: $name)
                    TextField("上课地点（如 南核心教学楼 2-204）", text: $location)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(ZzuScheduleMeta.mainCampusBuildings, id: \.self) { b in
                                Button(b) {
                                    location = b + " "
                                }
                                .font(.caption)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(primaryColor.opacity(0.12), in: Capsule())
                                .foregroundStyle(primaryColor)
                            }
                        }
                    }
                    TextField("任课教师（选填）", text: $teacher)
                    TextField("学分（如 3.0）", text: $creditText)
                        .keyboardType(.decimalPad)
                }

                Section("上课时间") {
                    Picker("星期", selection: $dayOfWeek) {
                        ForEach(1...7, id: \.self) { d in
                            Text(ZzuScheduleMeta.dayLabels[d - 1]).tag(d)
                        }
                    }
                    Stepper("开始节次：第 \(startPeriod) 节", value: $startPeriod, in: 1...10)
                        .onChange(of: startPeriod) { newVal in
                            if endPeriod < newVal { endPeriod = newVal }
                        }
                    Stepper("结束节次：第 \(endPeriod) 节", value: $endPeriod, in: startPeriod...10)
                }

                Section("周次范围") {
                    Stepper("开始周：第 \(startWeek) 周", value: $startWeek, in: 1...25)
                        .onChange(of: startWeek) { newVal in
                            if endWeek < newVal { endWeek = newVal }
                        }
                    Stepper("结束周：第 \(endWeek) 周", value: $endWeek, in: startWeek...25)
                    Picker("单双周", selection: $weekParity) {
                        Text("全周").tag(0)
                        Text("仅单周").tag(1)
                        Text("仅双周").tag(2)
                    }
                    .pickerStyle(.segmented)
                }

                Section("卡片配色") {
                    HStack(spacing: 12) {
                        ForEach(0..<ThemeColors.coursePalette.count, id: \.self) { idx in
                            Circle()
                                .fill(ThemeColors.coursePalette[idx])
                                .frame(width: 30, height: 30)
                                .overlay(
                                    Image(systemName: "checkmark")
                                        .font(.caption.bold())
                                        .foregroundStyle(.white)
                                        .opacity(colorIndex == idx ? 1 : 0)
                                )
                                .onTapGesture {
                                    AppleHaptics.tick()
                                    colorIndex = idx
                                }
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
            .navigationTitle(existing == nil ? "添加课程" : "编辑课程")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !cleanName.isEmpty else { return }
                        let cleanLoc = location.trimmingCharacters(in: .whitespacesAndNewlines)
                        let credit = Double(creditText) ?? 3.0
                        let item = CourseItem(
                            id: existing?.id ?? UUID().uuidString,
                            name: cleanName,
                            location: cleanLoc.isEmpty ? "主校区教学楼" : cleanLoc,
                            teacher: teacher.trimmingCharacters(in: .whitespacesAndNewlines),
                            dayOfWeek: dayOfWeek,
                            startPeriod: startPeriod,
                            endPeriod: max(startPeriod, endPeriod),
                            startWeek: startWeek,
                            endWeek: max(startWeek, endWeek),
                            weekParity: weekParity,
                            weeksLabel: "",
                            activeWeeks: [],
                            credit: min(20.0, max(0.25, credit)),
                            colorIndex: colorIndex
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
                    location = c.location
                    teacher = c.teacher
                    dayOfWeek = c.dayOfWeek
                    startPeriod = c.startPeriod
                    endPeriod = c.endPeriod
                    startWeek = c.startWeek
                    endWeek = c.endWeek
                    weekParity = c.weekParity
                    creditText = GpaCalculator.formatCredit(c.credit)
                    colorIndex = c.colorIndex
                }
            }
        }
    }
}

// MARK: - Semester Start Date Sheet

private struct SemesterStartDateSheet: View {
    let currentIso: String
    let primaryColor: Color
    let onSave: (String) -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var selectedDate: Date = Date()

    var body: some View {
        NavigationStack {
            Form {
                Section(footer: Text("系统会自动对齐到该周周一，并据此计算当前周次与课表表头日期。")) {
                    DatePicker("第 1 周开学日期", selection: $selectedDate, displayedComponents: .date)
                        .datePickerStyle(.graphical)
                        .tint(primaryColor)
                }
            }
            .navigationTitle("设置开学日期")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        onSave(DateHelper.formatIsoDate(selectedDate))
                        dismiss()
                    }
                }
            }
            .onAppear {
                if let d = DateHelper.parseIsoDate(currentIso) {
                    selectedDate = d
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
