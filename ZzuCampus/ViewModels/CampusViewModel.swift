import Foundation
import SwiftUI

@MainActor
final class CampusViewModel: ObservableObject {
    @Published private(set) var state: CampusDataState
    private let store: CampusLocalStore?

    init(store: CampusLocalStore? = CampusLocalStore(), initialState: CampusDataState? = nil) {
        self.store = store
        self.state = initialState ?? store?.load() ?? CampusDefaults.createInitialState()
    }

    private func mutate(_ transform: (inout CampusDataState) -> Void) {
        var next = state
        transform(&next)
        state = next
        store?.save(next)
    }

    // MARK: - Theme

    func setThemePalette(_ palette: AppThemePalette) {
        mutate { $0.themePalette = palette }
    }

    func setThemeMode(_ mode: ThemeModeOption) {
        mutate { $0.themeMode = mode }
    }

    // MARK: - Schedule

    func setCurrentWeek(_ week: Int) {
        mutate { $0.currentWeek = min(25, max(1, week)) }
    }

    func setSemesterStartDate(_ isoDate: String) {
        guard let parsed = DateHelper.parseIsoDate(isoDate) else { return }
        let mondayStart = DateHelper.mondayOfWeek(for: parsed)
        let days = DateHelper.daysBetween(from: mondayStart, to: Date())
        let computedWeek = min(25, max(1, (days / 7) + 1))
        mutate {
            $0.semesterStartDateIso = DateHelper.formatIsoDate(mondayStart)
            $0.currentWeek = computedWeek
        }
    }

    func addOrUpdateCourse(_ course: CourseItem) {
        mutate { s in
            if let idx = s.courses.firstIndex(where: { $0.id == course.id }) {
                s.courses[idx] = course
            } else {
                s.courses.append(course)
            }
        }
    }

    func deleteCourse(_ id: String) {
        mutate { $0.courses.removeAll { $0.id == id } }
    }

    func clearCourses() {
        mutate { $0.courses = [] }
    }

    func restoreSampleCourses() {
        mutate { $0.courses = CampusDefaults.defaultCourses() }
    }

    func importCourses(_ imported: [CourseItem], replaceExisting: Bool) {
        guard !imported.isEmpty else { return }
        mutate { s in
            if replaceExisting {
                s.courses = imported
            } else {
                func courseKey(_ c: CourseItem) -> String {
                    "\(c.name.trimmingCharacters(in: .whitespaces))|\(c.dayOfWeek)|\(c.startPeriod)-\(c.endPeriod)|\(c.weekSignature())|\(c.location.trimmingCharacters(in: .whitespaces))"
                }
                var existingKeys = Set(s.courses.map(courseKey))
                for c in imported {
                    let k = courseKey(c)
                    if !existingKeys.contains(k) {
                        existingKeys.insert(k)
                        s.courses.append(c)
                    }
                }
            }
        }
    }

    // MARK: - DDL

    func saveDdl(_ item: DdlItem) {
        mutate { s in
            if let idx = s.ddls.firstIndex(where: { $0.id == item.id }) {
                s.ddls[idx] = item
            } else {
                s.ddls.append(item)
            }
        }
    }

    func toggleDdlDone(_ id: String) {
        mutate { s in
            if let idx = s.ddls.firstIndex(where: { $0.id == id }) {
                s.ddls[idx].isDone.toggle()
            }
        }
    }

    func deleteDdl(_ id: String) {
        mutate { $0.ddls.removeAll { $0.id == id } }
    }

    func importExamDdls(_ imported: [DdlItem], replaceExisting: Bool) {
        guard !imported.isEmpty else { return }
        let cleaned = imported.map { item -> DdlItem in
            var copy = item
            copy.title = item.title.trimmingCharacters(in: .whitespacesAndNewlines)
            copy.courseName = item.courseName.trimmingCharacters(in: .whitespacesAndNewlines)
            copy.category = .exam
            copy.dueDateIso = item.dueDateIso.trimmingCharacters(in: .whitespacesAndNewlines)
            copy.note = item.note.trimmingCharacters(in: .whitespacesAndNewlines)
            return copy
        }.filter { !$0.title.isEmpty && !$0.dueDateIso.isEmpty }
        guard !cleaned.isEmpty else { return }

        func examKey(_ item: DdlItem) -> String {
            let baseName = item.courseName.isEmpty ? item.title : item.courseName
            let norm = baseName
                .replacingOccurrences(of: "期末考试", with: "")
                .replacingOccurrences(of: "期中考试", with: "")
                .replacingOccurrences(of: "考试", with: "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            return "\(norm)|\(item.dueDateIso)"
        }

        mutate { s in
            if replaceExisting {
                // Only replace existing exam DDLs; keep homework, lab, and competition DDLs untouched
                s.ddls.removeAll { $0.category == .exam }
                var seen = Set<String>()
                for item in cleaned {
                    let key = examKey(item)
                    if !seen.contains(key) {
                        seen.insert(key)
                        s.ddls.append(item)
                    }
                }
            } else {
                var existingIndexByKey: [String: Int] = [:]
                for (idx, existing) in s.ddls.enumerated() where existing.category == .exam {
                    existingIndexByKey[examKey(existing)] = idx
                }
                for item in cleaned {
                    let key = examKey(item)
                    if let idx = existingIndexByKey[key] {
                        if !item.note.isEmpty && s.ddls[idx].note != item.note {
                            s.ddls[idx].note = item.note
                        }
                    } else {
                        existingIndexByKey[key] = s.ddls.count
                        s.ddls.append(item)
                    }
                }
            }
        }
    }

    // MARK: - GPA

    func setGpaMode(_ mode: GpaMode) {
        mutate { s in
            s.gpaMode = mode
            s.priorGpa = min(mode.maxScale, max(0.0, s.priorGpa))
        }
    }

    func updatePriorBaseline(credits: Double, gpa: Double) {
        mutate { s in
            s.priorCredits = max(0.0, credits)
            s.priorGpa = min(s.gpaMode.maxScale, max(0.0, gpa))
        }
    }

    func updateGpaCourseScore(_ id: String, newScore: Int) {
        mutate { s in
            if let idx = s.gpaCourses.firstIndex(where: { $0.id == id }), !s.gpaCourses[idx].isLocked {
                s.gpaCourses[idx].score = min(100, max(0, newScore))
                s.gpaCourses[idx].officialGradePoint = nil
            }
        }
    }

    func toggleGpaCourseLocked(_ id: String) {
        mutate { s in
            if let idx = s.gpaCourses.firstIndex(where: { $0.id == id }) {
                s.gpaCourses[idx].isLocked.toggle()
            }
        }
    }

    func toggleGpaCourseCountInGpa(_ id: String) {
        mutate { s in
            if let idx = s.gpaCourses.firstIndex(where: { $0.id == id }) {
                s.gpaCourses[idx].countInGpa.toggle()
            }
        }
    }

    func saveGpaCourse(_ course: GpaCourse) {
        let trimmedName = course.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else { return }
        var sanitized = course
        sanitized.name = trimmedName
        sanitized.credit = min(20.0, max(0.25, course.credit))
        sanitized.score = min(100, max(0, course.score))
        mutate { s in
            if let idx = s.gpaCourses.firstIndex(where: { $0.id == sanitized.id }) {
                if s.gpaCourses[idx].score != sanitized.score {
                    sanitized.officialGradePoint = nil
                }
                s.gpaCourses[idx] = sanitized
            } else {
                s.gpaCourses.append(sanitized)
            }
        }
    }

    func deleteGpaCourse(_ id: String) {
        mutate { $0.gpaCourses.removeAll { $0.id == id } }
    }

    func restoreGpaCourse(_ course: GpaCourse) {
        mutate { s in
            if !s.gpaCourses.contains(where: { $0.id == course.id }) {
                s.gpaCourses.append(course)
            }
        }
    }

    func importGpaCoursesFromSchedule() {
        mutate { s in
            var existingNames = Set(s.gpaCourses.map { $0.name.trimmingCharacters(in: .whitespaces) })
            for course in s.courses {
                let name = course.name.trimmingCharacters(in: .whitespaces)
                if !name.isEmpty, !existingNames.contains(name) {
                    existingNames.insert(name)
                    s.gpaCourses.append(GpaCourse(
                        id: UUID().uuidString,
                        name: name,
                        credit: min(20.0, max(0.25, course.credit)),
                        score: 85
                    ))
                }
            }
        }
    }

    func importGpaCourses(_ imported: [GpaCourse], replaceExisting: Bool) {
        guard !imported.isEmpty else { return }
        let cleaned = imported.map { item -> GpaCourse in
            var c = item
            c.name = item.name.trimmingCharacters(in: .whitespacesAndNewlines)
            c.credit = min(20.0, max(0.25, item.credit))
            c.score = min(100, max(0, item.score))
            return c
        }
        mutate { s in
            if replaceExisting {
                s.gpaCourses = cleaned
            } else {
                var existingNames = Set(s.gpaCourses.map { $0.name.trimmingCharacters(in: .whitespaces) })
                for c in cleaned {
                    if !existingNames.contains(c.name) {
                        existingNames.insert(c.name)
                        s.gpaCourses.append(c)
                    }
                }
            }
        }
    }

    // MARK: - Canteen

    func setSelectedCampus(_ campus: ZzuCampus) {
        mutate { $0.selectedCampus = campus }
    }

    func addCustomCanteenSpot(
        name: String,
        area: CampusArea,
        signatureDishes: String,
        avgPrice: Int,
        locationHint: String
    ) {
        let trimmedDishes = signatureDishes.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedLoc = locationHint.trimmingCharacters(in: .whitespacesAndNewlines)
        let spot = CanteenSpot(
            id: UUID().uuidString,
            name: name.trimmingCharacters(in: .whitespacesAndNewlines),
            area: area,
            signatureDishes: trimmedDishes.isEmpty ? "自选招牌菜" : trimmedDishes,
            avgPrice: min(200, max(5, avgPrice)),
            locationHint: trimmedLoc.isEmpty ? "\(area.campus.label) · \(area.label)私藏推荐" : trimmedLoc,
            isCustom: true,
            campus: area.campus
        )
        mutate { $0.canteenSpots.insert(spot, at: 0) }
    }

    func deleteCanteenSpot(_ id: String) {
        mutate { $0.canteenSpots.removeAll { $0.id == id } }
    }

    func restoreCanteenSpot(_ spot: CanteenSpot) {
        mutate { s in
            if !s.canteenSpots.contains(where: { $0.id == spot.id }) {
                s.canteenSpots.insert(spot, at: 0)
            }
        }
    }

    func restoreDefaultCanteenSpots(campus: ZzuCampus? = nil) {
        mutate { s in
            let targetDefaults = campus.map { CampusDefaults.defaultCanteenSpotsFor($0) }
                ?? CampusDefaults.defaultCanteenSpots()
            let existingKeys = Set(s.canteenSpots.map { "\($0.resolvedCampus.rawValue)|\($0.name.trimmingCharacters(in: .whitespaces))" })
            let missing = targetDefaults.filter {
                !existingKeys.contains("\($0.resolvedCampus.rawValue)|\($0.name.trimmingCharacters(in: .whitespaces))")
            }
            s.canteenSpots.append(contentsOf: missing)
        }
    }

    func importCanteenSpots(_ imported: [CanteenSpot]) {
        guard !imported.isEmpty else { return }
        mutate { s in
            var existingKeys = Set(s.canteenSpots.map { "\($0.resolvedCampus.rawValue)|\($0.name.trimmingCharacters(in: .whitespaces))" })
            var fresh: [CanteenSpot] = []
            for var spot in imported {
                spot.campus = spot.area.campus
                let key = "\(spot.resolvedCampus.rawValue)|\(spot.name.trimmingCharacters(in: .whitespaces))"
                if !existingKeys.contains(key) {
                    existingKeys.insert(key)
                    fresh.append(spot)
                }
            }
            s.canteenSpots.insert(contentsOf: fresh, at: 0)
        }
    }

    func recordCanteenDraw(_ spotName: String) {
        mutate { s in
            s.recentDraws = Array(([spotName] + s.recentDraws).prefix(8))
        }
    }

    // MARK: - Study Roulette

    func addCustomStudyTopic(
        title: String,
        domain: StudyDomain,
        summary: String,
        suggestedMinutes: Int,
        resourceHint: String
    ) {
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanTitle.isEmpty else { return }
        let cleanSummary = summary.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanHint = resourceHint.trimmingCharacters(in: .whitespacesAndNewlines)
        let topic = StudyTopic(
            id: UUID().uuidString,
            title: cleanTitle,
            domain: domain,
            summary: cleanSummary.isEmpty ? "自定义后端学习主题" : cleanSummary,
            suggestedMinutes: min(240, max(10, suggestedMinutes)),
            resourceHint: cleanHint.isEmpty ? "结合官方文档与本地小 Demo 动手验证" : cleanHint,
            isCustom: true
        )
        mutate { $0.studyTopics.insert(topic, at: 0) }
    }

    func deleteStudyTopic(_ id: String) {
        mutate { $0.studyTopics.removeAll { $0.id == id } }
    }

    func restoreDefaultStudyTopics() {
        mutate { s in
            let defaults = CampusDefaults.defaultStudyTopics()
            let existingKeys = Set(s.studyTopics.map { "\($0.domain.rawValue)|\($0.title.trimmingCharacters(in: .whitespaces))" })
            let missing = defaults.filter {
                !existingKeys.contains("\($0.domain.rawValue)|\($0.title.trimmingCharacters(in: .whitespaces))")
            }
            s.studyTopics.append(contentsOf: missing)
        }
    }

    func recordStudyDraw(_ topicTitle: String) {
        mutate { s in
            s.recentStudyDraws = Array(([topicTitle] + s.recentStudyDraws).prefix(8))
        }
    }
}
