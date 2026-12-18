import SwiftUI

@main
struct ZzuCampusApp: App {
    @StateObject private var viewModel = CampusViewModel()

    var body: some Scene {
        WindowGroup {
            MainContentView(viewModel: viewModel)
                .preferredColorScheme(viewModel.state.themeMode.colorScheme)
        }
    }
}

struct MainContentView: View {
    @ObservedObject var viewModel: CampusViewModel
    @State private var selectedTab: CampusTab = .schedule
    @State private var portalImportMode: PortalImportMode? = nil
    @State private var showMapImport = false
    @State private var showThemePicker = false

    @Environment(\.colorScheme) private var colorScheme

    private var theme: ThemeColors {
        ThemeColors.forPalette(viewModel.state.themePalette, isDark: colorScheme == .dark)
    }

    var body: some View {
        AmbientPageBackground(palette: viewModel.state.themePalette) {
            ZStack(alignment: .bottom) {
                Group {
                    switch selectedTab {
                    case .schedule:
                        ScheduleView(
                            viewModel: viewModel,
                            onOpenPortalImport: { portalImportMode = .courses },
                            onOpenThemePicker: { showThemePicker = true }
                        )
                    case .ddl:
                        DdlView(
                            viewModel: viewModel,
                            onOpenPortalImport: { portalImportMode = .exams },
                            onOpenThemePicker: { showThemePicker = true }
                        )
                    case .gpa:
                        GpaView(
                            viewModel: viewModel,
                            onOpenPortalImport: { portalImportMode = .grades },
                            onOpenThemePicker: { showThemePicker = true }
                        )
                    case .canteen:
                        CanteenView(
                            viewModel: viewModel,
                            onOpenMapImport: { showMapImport = true },
                            onOpenThemePicker: { showThemePicker = true }
                        )
                    case .study:
                        StudyView(
                            viewModel: viewModel,
                            onOpenThemePicker: { showThemePicker = true }
                        )
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                FloatingLiquidNavBar(
                    selectedTab: $selectedTab,
                    primaryColor: theme.primary
                )
            }
        }
        .tint(theme.primary)
        .sheet(isPresented: $showThemePicker) {
            ThemePickerSheet(
                currentPalette: viewModel.state.themePalette,
                currentMode: viewModel.state.themeMode,
                onSelectPalette: { viewModel.setThemePalette($0) },
                onSelectMode: { viewModel.setThemeMode($0) }
            )
        }
        .fullScreenCover(item: $portalImportMode) { mode in
            PortalImportSheet(
                mode: mode,
                primaryColor: theme.primary,
                onImportCourses: { viewModel.importCourses($0, replaceExisting: $1) },
                onSemesterStartDetected: { viewModel.setSemesterStartDate($0) },
                onImportGrades: { viewModel.importGpaCourses($0, replaceExisting: $1) },
                onImportExams: { viewModel.importExamDdls($0, replaceExisting: $1) }
            )
        }
        .sheet(isPresented: $showMapImport) {
            MapShopImportSheet(
                initialCampus: viewModel.state.selectedCampus,
                primaryColor: theme.primary,
                onImportSpots: { viewModel.importCanteenSpots($0) },
                onCampusSelected: { viewModel.setSelectedCampus($0) }
            )
        }
    }
}
