import SwiftUI

enum CampusTab: Int, CaseIterable, Identifiable {
    case schedule = 0
    case ddl = 1
    case gpa = 2
    case canteen = 3
    case study = 4

    var id: Int { rawValue }

    var label: String {
        switch self {
        case .schedule: return "课表"
        case .ddl: return "DDL"
        case .gpa: return "绩点"
        case .canteen: return "干饭"
        case .study: return "学习"
        }
    }

    var sfSymbol: String {
        switch self {
        case .schedule: return "calendar"
        case .ddl: return "checklist"
        case .gpa: return "function"
        case .canteen: return "fork.knife"
        case .study: return "graduationcap.fill"
        }
    }
}

struct FloatingLiquidNavBar: View {
    @Binding var selectedTab: CampusTab
    let primaryColor: Color
    @Namespace private var pillNamespace
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let isDark = colorScheme == .dark
        HStack(spacing: 2) {
            ForEach(CampusTab.allCases) { tab in
                let isSelected = selectedTab == tab
                Button {
                    if selectedTab != tab {
                        AppleHaptics.tick()
                        withAnimation(.spring(response: 0.34, dampingFraction: 0.78)) {
                            selectedTab = tab
                        }
                    }
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: tab.sfSymbol)
                            .font(.system(size: 19, weight: isSelected ? .bold : .medium))
                            .scaleEffect(isSelected ? 1.08 : 1.0)
                        Text(tab.label)
                            .font(.system(size: 11, weight: isSelected ? .bold : .medium))
                    }
                    .foregroundStyle(isSelected ? primaryColor : Color.secondary)
                    .frame(maxWidth: .infinity)
                    .frame(height: 52)
                    .background {
                        if isSelected {
                            Capsule()
                                .fill(primaryColor.opacity(isDark ? 0.24 : 0.13))
                                .overlay(
                                    Capsule()
                                        .strokeBorder(Color.white.opacity(isDark ? 0.18 : 0.72), lineWidth: 0.6)
                                )
                                .matchedGeometryEffect(id: "activeNavPill", in: pillNamespace)
                        }
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(5)
        .background(
            Capsule()
                .fill(.ultraThinMaterial)
                .overlay(Capsule().fill(isDark ? Color.white.opacity(0.04) : Color.white.opacity(0.55)))
        )
        .overlay(
            Capsule()
                .strokeBorder(
                    LinearGradient(
                        colors: isDark
                            ? [Color.white.opacity(0.28), Color.white.opacity(0.08)]
                            : [Color.white.opacity(0.92), Color.black.opacity(0.08)],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 0.8
                )
        )
        .shadow(color: Color.black.opacity(isDark ? 0.45 : 0.12), radius: 16, x: 0, y: 8)
        .padding(.horizontal, 12)
        .padding(.bottom, 6)
    }
}
