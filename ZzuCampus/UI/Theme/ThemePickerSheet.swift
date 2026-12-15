import SwiftUI

struct ThemePickerSheet: View {
    let currentPalette: AppThemePalette
    let currentMode: ThemeModeOption
    let onSelectPalette: (AppThemePalette) -> Void
    let onSelectMode: (ThemeModeOption) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section("外观模式") {
                    Picker("外观模式", selection: Binding(
                        get: { currentMode },
                        set: {
                            AppleHaptics.tick()
                            onSelectMode($0)
                        }
                    )) {
                        ForEach(ThemeModeOption.allCases) { mode in
                            Text(mode.label).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                    .listRowBackground(Color.clear)
                }

                Section("校园灵感配色") {
                    ForEach(AppThemePalette.allCases) { palette in
                        let isSelected = palette == currentPalette
                        Button {
                            AppleHaptics.light()
                            onSelectPalette(palette)
                        } label: {
                            HStack(spacing: 14) {
                                Circle()
                                    .fill(Color(hex: palette.previewHex))
                                    .frame(width: 28, height: 28)
                                    .overlay(
                                        Circle()
                                            .strokeBorder(Color.white.opacity(0.6), lineWidth: 1.5)
                                    )
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(palette.label)
                                        .font(.headline)
                                        .foregroundStyle(.primary)
                                    Text(palette.subtitle)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                if isSelected {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundStyle(Color(hex: palette.previewHex))
                                        .font(.title3)
                                }
                            }
                            .padding(.vertical, 4)
                        }
                    }
                }
            }
            .navigationTitle("外观与主题")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}
