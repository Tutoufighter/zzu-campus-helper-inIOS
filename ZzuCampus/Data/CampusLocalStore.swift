import Foundation

final class CampusLocalStore {
    private let fileURL: URL
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    init(fileURL: URL? = nil) {
        if let fileURL {
            self.fileURL = fileURL
        } else {
            let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
            self.fileURL = docs.appendingPathComponent("zzu_campus_data_v1.json")
        }
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        self.encoder = enc
        self.decoder = JSONDecoder()
    }

    func load() -> CampusDataState {
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            let initial = CampusDefaults.createInitialState()
            save(initial)
            return initial
        }
        let loaded: CampusDataState
        do {
            let data = try Data(contentsOf: fileURL)
            loaded = try decoder.decode(CampusDataState.self, from: data)
        } catch {
            return CampusDefaults.createInitialState()
        }
        let migrated = migrateIfNeeded(loaded)
        if migrated != loaded {
            save(migrated)
        }
        return migrated
    }

    private func migrateIfNeeded(_ state: CampusDataState) -> CampusDataState {
        var next = state
        if next.schemaVersion < 3 {
            let userCustom = next.canteenSpots.filter { $0.isCustom }
            let nonMain = next.canteenSpots.filter { !$0.isCustom && $0.resolvedCampus != .main }
            let newMain = CampusDefaults.defaultCanteenSpotsFor(.main)
            let existingKeys = Set((userCustom + nonMain).map { "\($0.resolvedCampus.rawValue)|\($0.name.trimmingCharacters(in: .whitespaces))" })
            let merged = userCustom + nonMain + newMain.filter {
                !existingKeys.contains("\($0.resolvedCampus.rawValue)|\($0.name.trimmingCharacters(in: .whitespaces))")
            }
            next.schemaVersion = 3
            next.canteenSpots = merged
        }
        if next.schemaVersion < 4 {
            let existingCampuses = Set(next.canteenSpots.map { $0.resolvedCampus })
            let existingKeys = Set(next.canteenSpots.map { "\($0.resolvedCampus.rawValue)|\($0.name.trimmingCharacters(in: .whitespaces))" })
            let additions = ZzuCampus.allCases
                .filter { !existingCampuses.contains($0) }
                .flatMap { CampusDefaults.defaultCanteenSpotsFor($0) }
                .filter { !existingKeys.contains("\($0.resolvedCampus.rawValue)|\($0.name.trimmingCharacters(in: .whitespaces))") }
            next.schemaVersion = 4
            next.canteenSpots.append(contentsOf: additions)
        }
        if next.schemaVersion < 5 {
            if next.studyTopics.isEmpty {
                next.studyTopics = CampusDefaults.defaultStudyTopics()
            }
            next.schemaVersion = 5
        }
        if !next.semesterStartDateIso.trimmingCharacters(in: .whitespaces).isEmpty,
           let start = DateHelper.parseIsoDate(next.semesterStartDateIso) {
            let mondayStart = DateHelper.mondayOfWeek(for: start)
            let days = DateHelper.daysBetween(from: mondayStart, to: Date())
            let computedWeek = min(25, max(1, (days / 7) + 1))
            next.semesterStartDateIso = DateHelper.formatIsoDate(mondayStart)
            next.currentWeek = computedWeek
        }
        return next
    }

    func save(_ state: CampusDataState) {
        do {
            let data = try encoder.encode(state)
            try data.write(to: fileURL, options: [.atomic])
        } catch {
            // Ignore write errors gracefully
        }
    }
}
