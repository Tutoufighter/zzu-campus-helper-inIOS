import SwiftUI

struct DdlView: View {
    @ObservedObject var viewModel: CampusViewModel
    let onOpenPortalImport: () -> Void
    let onOpenThemePicker: () -> Void

    @State private var selectedCategory: DdlCategory? = nil
    @State private var showAddSheet = false
    @State private var editingDdl: DdlItem?

    @Environment(\.colorScheme) private var colorScheme

    private var theme: ThemeColors {
        ThemeColors.forPalette(viewModel.state.themePalette, isDark: colorScheme == .dark)
    }

    private var filteredDdls: [DdlItem] {
        let base = selectedCategory == nil
            ? viewModel.state.ddls
            : viewModel.state.ddls.filter { $0.category == selectedCategory }
        return base.sorted { a, b in
            if a.isDone != b.isDone { return !a.isDone }
            return a.daysRemaining() < b.daysRemaining()
        }
    }

    private var pendingCount: Int {
        viewModel.state.ddls.filter { !$0.isDone }.count
    }

    private var urgentCount: Int {
        viewModel.state.ddls.filter { !$0.isDone && $0.daysRemaining() <= 3 }.count
    }

    private var doneCount: Int {
        viewModel.state.ddls.filter { $0.isDone }.count
    }

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(spacing: 14) {
                // Top Header
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("DDL 倒计时墙")
                            .font(.title2.bold())
                        Text("作业、实验、考试与竞赛一屏掌控")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    GlassCircleButton(systemName: "arrow.down.circle.fill", tint: theme.primary, accessibilityLabel: "教务导入考试") {
                        onOpenPortalImport()
                    }
                    GlassCircleButton(systemName: "plus", tint: theme.primary, accessibilityLabel: "添加 DDL") {
                        showAddSheet = true
                    }
                    GlassCircleButton(systemName: "paintpalette.fill", tint: theme.primary, accessibilityLabel: "主题外观") {
                        onOpenThemePicker()
                    }
                }

                // Summary Strip
                LiquidGlassCard(cornerRadius: 18, padding: 14) {
                    HStack {
                        statBlock(title: "待完成", value: "\(pendingCount)", color: theme.primary)
                        Divider().frame(height: 32)
                        statBlock(title: "3天内紧急", value: "\(urgentCount)", color: urgentCount > 0 ? .red : .secondary)
                        Divider().frame(height: 32)
                        statBlock(title: "已完成", value: "\(doneCount)", color: .green)
                    }
                }

                // Category filter chips
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        filterChip(label: "全部", isSelected: selectedCategory == nil) {
                            selectedCategory = nil
                        }
                        ForEach(DdlCategory.allCases) { cat in
                            filterChip(label: cat.label, isSelected: selectedCategory == cat) {
                                selectedCategory = cat
                            }
                        }
                    }
                }

                // List of DDL cards
                if filteredDdls.isEmpty {
                    LiquidGlassCard(cornerRadius: 18, padding: 28) {
                        VStack(spacing: 8) {
                            Image(systemName: "checkmark.seal")
                                .font(.largeTitle)
                                .foregroundStyle(theme.primary.opacity(0.6))
                            Text("当前分类暂无待办 DDL")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity)
                    }
                } else {
                    LazyVStack(spacing: 10) {
                        ForEach(filteredDdls) { item in
                            ddlCard(item)
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 100)
        }
        .sheet(isPresented: $showAddSheet) {
            DdlEditorSheet(existing: nil, primaryColor: theme.primary) { newItem in
                viewModel.saveDdl(newItem)
            }
        }
        .sheet(item: $editingDdl) { item in
            DdlEditorSheet(existing: item, primaryColor: theme.primary) { updated in
                viewModel.saveDdl(updated)
            }
        }
    }

    private func statBlock(title: String, value: String, color: Color) -> some View {
        VStack(spacing: 4) {
            Text(value)
                .font(.title2.bold())
                .monospacedDigit()
                .foregroundStyle(color)
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    private func filterChip(label: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button {
            AppleHaptics.tick()
            withAnimation(.spring(response: 0.25, dampingFraction: 0.8)) {
                action()
            }
        } label: {
            Text(label)
                .font(.system(size: 13, weight: isSelected ? .bold : .medium))
                .foregroundStyle(isSelected ? .white : .primary)
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(
                    Capsule()
                        .fill(isSelected ? theme.primary : Color.primary.opacity(0.07))
                )
        }
        .buttonStyle(.plain)
    }

    private func ddlCard(_ item: DdlItem) -> some View {
        let days = item.daysRemaining()
        let isUrgent = !item.isDone && days <= 3
        let badgeColor: Color = item.isDone ? .green : (days < 0 ? .red : (days <= 3 ? .orange : theme.primary))
        let badgeText: String = item.isDone ? "已完成" : (days < 0 ? "逾期 \(-days) 天" : (days == 0 ? "今天截止" : "剩 \(days) 天"))

        return LiquidGlassCard(cornerRadius: 18, padding: 14) {
            HStack(alignment: .top, spacing: 12) {
                Button {
                    AppleHaptics.light()
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.78)) {
                        viewModel.toggleDdlDone(item.id)
                    }
                } label: {
                    Image(systemName: item.isDone ? "checkmark.circle.fill" : "circle")
                        .font(.title2)
                        .foregroundStyle(item.isDone ? .green : (isUrgent ? .orange : .secondary))
                }
                .buttonStyle(.plain)

                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 6) {
                        Text(item.title)
                            .font(.headline)
                            .strikethrough(item.isDone)
                            .foregroundStyle(item.isDone ? .secondary : .primary)
                            .lineLimit(2)
                        Spacer()
                        Text(badgeText)
                            .font(.caption.bold())
                            .monospacedDigit()
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(badgeColor.opacity(0.15), in: Capsule())
                            .foregroundStyle(badgeColor)
                    }

                    HStack(spacing: 8) {
                        Label(item.category.label, systemImage: item.category.sfSymbol)
                            .font(.caption)
                            .foregroundStyle(theme.primary)
                        if !item.courseName.isEmpty {
                            Text("· \(item.courseName)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(item.dueDateIso)
                            .font(.caption)
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }

                    if !item.note.isEmpty {
                        Text(item.note)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                }
            }
            .contentShape(Rectangle())
            .onTapGesture {
                editingDdl = item
            }
            .contextMenu {
                Button {
                    editingDdl = item
                } label: {
                    Label("编辑", systemImage: "pencil")
                }
                Button(role: .destructive) {
                    viewModel.deleteDdl(item.id)
                } label: {
                    Label("删除", systemImage: "trash")
                }
            }
        }
    }
}

private struct DdlEditorSheet: View {
    let existing: DdlItem?
    let primaryColor: Color
    let onSave: (DdlItem) -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var title: String = ""
    @State private var courseName: String = ""
    @State private var category: DdlCategory = .homework
    @State private var dueDate: Date = DateHelper.addDays(3, to: Date())
    @State private var note: String = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("任务信息") {
                    TextField("标题（必填）", text: $title)
                    TextField("关联课程 / 科目（选填）", text: $courseName)
                    Picker("分类", selection: $category) {
                        ForEach(DdlCategory.allCases) { cat in
                            Text(cat.label).tag(cat)
                        }
                    }
                    DatePicker("截止日期", selection: $dueDate, displayedComponents: .date)
                        .tint(primaryColor)
                }
                Section("备注") {
                    TextField("提交要求、考场、复习重点等", text: $note, axis: .vertical)
                        .lineLimit(2...5)
                }
            }
            .navigationTitle(existing == nil ? "新增 DDL" : "编辑 DDL")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !cleanTitle.isEmpty else { return }
                        let item = DdlItem(
                            id: existing?.id ?? UUID().uuidString,
                            title: cleanTitle,
                            courseName: courseName.trimmingCharacters(in: .whitespacesAndNewlines),
                            category: category,
                            dueDateIso: DateHelper.formatIsoDate(dueDate),
                            note: note.trimmingCharacters(in: .whitespacesAndNewlines),
                            isDone: existing?.isDone ?? false
                        )
                        AppleHaptics.success()
                        onSave(item)
                        dismiss()
                    }
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .onAppear {
                if let d = existing {
                    title = d.title
                    courseName = d.courseName
                    category = d.category
                    dueDate = DateHelper.parseIsoDate(d.dueDateIso) ?? Date()
                    note = d.note
                }
            }
        }
    }
}
