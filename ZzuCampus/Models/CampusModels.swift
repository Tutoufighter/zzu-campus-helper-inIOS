import Foundation

// MARK: - CourseItem

struct CourseItem: Identifiable, Codable, Equatable, Hashable {
    var id: String
    var name: String
    var location: String
    var teacher: String = ""
    var dayOfWeek: Int // 1 = 周一 .. 7 = 周日
    var startPeriod: Int // 1..10
    var endPeriod: Int // 1..10
    var startWeek: Int = 1
    var endWeek: Int = 18
    var weekParity: Int = 0 // 0 = 全周, 1 = 单周, 2 = 双周
    var weeksLabel: String = ""
    var activeWeeks: [Int] = []
    var credit: Double = 3.0
    var colorIndex: Int = 0

    func resolvedActiveWeeks() -> Set<Int> {
        if !activeWeeks.isEmpty {
            return Set(activeWeeks.filter { (1...25).contains($0) })
        }
        if !weeksLabel.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let parsed = ZzuScheduleMeta.parseActiveWeeks(weeksLabel)
            if !parsed.isEmpty { return Set(parsed) }
        }
        return []
    }

    func isActiveInWeek(_ week: Int) -> Bool {
        let exact = resolvedActiveWeeks()
        if !exact.isEmpty { return exact.contains(week) }
        guard (startWeek...endWeek).contains(week) else { return false }
        switch weekParity {
        case 1: return week % 2 == 1
        case 2: return week % 2 == 0
        default: return true
        }
    }

    func weekSignature() -> String {
        let exact = resolvedActiveWeeks()
        if !exact.isEmpty {
            return exact.sorted().map(String.init).joined(separator: ",")
        }
        return "\(startWeek)-\(endWeek):\(weekParity)"
    }

    var displayWeeksText: String {
        if !weeksLabel.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return weeksLabel
        }
        let exact = resolvedActiveWeeks().sorted()
        if !exact.isEmpty {
            return ZzuScheduleMeta.formatActiveWeeksLabel(exact)
        }
        let paritySuffix: String
        switch weekParity {
        case 1: paritySuffix = "(单)"
        case 2: paritySuffix = "(双)"
        default: paritySuffix = ""
        }
        return startWeek == endWeek ? "\(startWeek)周" : "\(startWeek)-\(endWeek)\(paritySuffix)周"
    }
}

// MARK: - DDL

enum DdlCategory: String, Codable, CaseIterable, Identifiable {
    case homework = "HOMEWORK"
    case lab = "LAB"
    case exam = "EXAM"
    case competition = "COMPETITION"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .homework: return "作业"
        case .lab: return "实验"
        case .exam: return "考试"
        case .competition: return "竞赛/考证"
        }
    }

    var sfSymbol: String {
        switch self {
        case .homework: return "doc.text.fill"
        case .lab: return "flask.fill"
        case .exam: return "pencil.and.list.clipboard"
        case .competition: return "trophy.fill"
        }
    }
}

struct DdlItem: Identifiable, Codable, Equatable, Hashable {
    var id: String
    var title: String
    var courseName: String = ""
    var category: DdlCategory = .homework
    var dueDateIso: String // YYYY-MM-DD
    var note: String = ""
    var isDone: Bool = false

    func daysRemaining(today: Date = Date()) -> Int {
        guard let due = DateHelper.parseIsoDate(dueDateIso) else { return 0 }
        return DateHelper.daysBetween(from: today, to: due)
    }
}

// MARK: - GPA

enum GpaMode: String, Codable, CaseIterable, Identifiable {
    case zzu4Step = "ZZU_4_STEP"
    case linear5 = "LINEAR_5"
    case linear4 = "LINEAR_4"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .zzu4Step: return "郑大 4.0 分段制"
        case .linear5: return "5.0 线性制"
        case .linear4: return "4.0 线性制"
        }
    }

    var maxScale: Double {
        switch self {
        case .zzu4Step: return 4.0
        case .linear5: return 5.0
        case .linear4: return 4.0
        }
    }

    var formulaHint: String {
        switch self {
        case .zzu4Step:
            return "2024官方标准：90+=4.0 · 85+=3.7 · 80+=3.2 · 75+=2.7 · 70+=2.2 · 65+=1.7 · 60+=1.2 · <60=0"
        case .linear5:
            return "单科绩点 = (分数 - 50) / 10，满绩 5.0（90分=4.0，60分=1.0，<60为0）"
        case .linear4:
            return "单科绩点 = 分数 / 25，满绩 4.0（90分=3.6，60分=2.4，<60为0）"
        }
    }
}

struct GpaCourse: Identifiable, Codable, Equatable, Hashable {
    var id: String
    var name: String
    var credit: Double
    var score: Int
    var isLocked: Bool = false
    var countInGpa: Bool = true
    var officialGradePoint: Double? = nil
}

struct GpaSummary: Equatable {
    let semesterGpa: Double
    let cumulativeGpa: Double
    let weightedAverageScore: Double
    let semesterCredits: Double
    let gpaCredits: Double
    let excludedCourseCount: Int
    let totalCredits: Double
    let standingHint: String
}

enum GpaCalculator {
    /// 郑州大学教务部 2024 年普通本科百分制成绩与绩点官方对照表
    static let zzu2024Thresholds: [(Int, Double)] = [
        (60, 1.2),
        (65, 1.7),
        (70, 2.2),
        (75, 2.7),
        (80, 3.2),
        (85, 3.7),
        (90, 4.0),
    ]

    static func scoreToPoint(_ score: Int, mode: GpaMode) -> Double {
        let clamped = min(100, max(0, score))
        if clamped < 60 { return 0.0 }
        switch mode {
        case .zzu4Step:
            if clamped >= 90 { return 4.0 }
            if clamped >= 85 { return 3.7 }
            if clamped >= 80 { return 3.2 }
            if clamped >= 75 { return 2.7 }
            if clamped >= 70 { return 2.2 }
            if clamped >= 65 { return 1.7 }
            return 1.2
        case .linear5:
            return min(5.0, max(0.0, Double(clamped - 50) / 10.0))
        case .linear4:
            return min(4.0, max(0.0, Double(clamped) / 25.0))
        }
    }

    static func nextZzuBracketHint(score: Int, mode: GpaMode) -> String? {
        guard mode == .zzu4Step else { return nil }
        let clamped = min(100, max(0, score))
        guard let next = zzu2024Thresholds.first(where: { clamped < $0.0 && ($0.0 - clamped) <= 3 }) else {
            return nil
        }
        return "再提 \(next.0 - clamped) 分冲到 \(String(format: "%.1f", next.1)) 档！"
    }

    static func formatCredit(_ credit: Double) -> String {
        let rounded = round2(credit)
        if rounded.truncatingRemainder(dividingBy: 1.0) == 0.0 ||
            (rounded * 10.0).truncatingRemainder(dividingBy: 1.0) == 0.0 {
            return String(format: "%.1f", rounded)
        }
        return String(format: "%.2f", rounded)
    }

    static func coursePoint(_ course: GpaCourse, mode: GpaMode) -> Double? {
        guard course.countInGpa else { return nil }
        if mode == .zzu4Step, course.isLocked, let official = course.officialGradePoint {
            return min(mode.maxScale, max(0.0, official))
        }
        return scoreToPoint(course.score, mode: mode)
    }

    static func summarize(
        courses: [GpaCourse],
        mode: GpaMode,
        priorCredits: Double = 0.0,
        priorGpa: Double = 0.0
    ) -> GpaSummary {
        let validCourses = courses.filter { $0.credit > 0.0 }
        let countedCourses = validCourses.filter { $0.countInGpa }
        let excludedCount = validCourses.count - countedCourses.count
        let semCredits = validCourses.reduce(0.0) { $0 + $1.credit }
        let gpaCredits = countedCourses.reduce(0.0) { $0 + $1.credit }
        let semWeightedPoints = countedCourses.reduce(0.0) { acc, c in
            acc + (coursePoint(c, mode: mode) ?? 0.0) * c.credit
        }
        let semWeightedScore = countedCourses.reduce(0.0) { $0 + Double($1.score) * $1.credit }

        let semesterGpa = gpaCredits > 0.0 ? semWeightedPoints / gpaCredits : 0.0
        let weightedAverageScore = gpaCredits > 0.0 ? semWeightedScore / gpaCredits : 0.0

        let safePriorCredits = max(0.0, priorCredits)
        let safePriorGpa = min(mode.maxScale, max(0.0, priorGpa))
        let totalCredits = safePriorCredits + gpaCredits
        let cumulativeGpa = totalCredits > 0.0
            ? (safePriorCredits * safePriorGpa + semWeightedPoints) / totalCredits
            : 0.0

        let ratio = mode.maxScale > 0.0 ? cumulativeGpa / mode.maxScale : 0.0
        let standingHint: String
        if totalCredits == 0.0 {
            standingHint = "添加计入绩点的课程开始测算"
        } else if ratio >= 0.90 {
            standingHint = "冲刺保研 / 国家奖学金强竞争区间"
        } else if ratio >= 0.82 {
            standingHint = "优秀 · 校级奖学金稳定区间"
        } else if ratio >= 0.72 {
            standingHint = "良好 · 重点突破高学分核心课可明显拉升"
        } else if ratio >= 0.60 {
            standingHint = "稳步达标 · 建议优先拉高 3 学分以上课程分数"
        } else {
            standingHint = "预警 · 优先确保核心课顺利通过"
        }

        return GpaSummary(
            semesterGpa: round2(semesterGpa),
            cumulativeGpa: round2(cumulativeGpa),
            weightedAverageScore: round1(weightedAverageScore),
            semesterCredits: round2(semCredits),
            gpaCredits: round2(gpaCredits),
            excludedCourseCount: excludedCount,
            totalCredits: round2(totalCredits),
            standingHint: standingHint
        )
    }

    static func round2(_ v: Double) -> Double {
        (v * 100.0).rounded() / 100.0
    }

    static func round1(_ v: Double) -> Double {
        (v * 10.0).rounded() / 10.0
    }
}

// MARK: - Campus & Canteen

enum ZzuCampus: String, Codable, CaseIterable, Identifiable {
    case main = "MAIN"
    case south = "SOUTH"
    case north = "NORTH"
    case east = "EAST"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .main: return "主校区"
        case .south: return "南校区"
        case .north: return "北校区"
        case .east: return "东校区"
        }
    }

    var address: String {
        switch self {
        case .main: return "科学大道 100 号"
        case .south: return "大学北路 75 号"
        case .north: return "文化路 97 号"
        case .east: return "大学北路 40 号"
        }
    }

    var subtitle: String {
        switch self {
        case .main: return "荷园 · 柳园 · 菊园 · 松园 · 商业街 · 正弘汇"
        case .south: return "东苑 · 园中苑 · 学苑/清真 · 大学路商圈"
        case .north: return "学一 · 学二 · 学三/清真 · 美食广场 · 文化路商圈"
        case .east: return "一楼教工/基础 · 二楼学生 · 三楼美食广场 · 医学院商圈"
        }
    }

    var lat: Double {
        switch self {
        case .main: return 34.8170
        case .south: return 34.7430
        case .north: return 34.7817
        case .east: return 34.7570
        }
    }

    var lon: Double {
        switch self {
        case .main: return 113.5360
        case .south: return 113.6388
        case .north: return 113.6627
        case .east: return 113.6520
        }
    }

    var amapKeyword: String {
        switch self {
        case .main: return "郑州大学主校区商业街美食"
        case .south: return "郑州大学南校区美食"
        case .north: return "郑州大学北校区文化路美食"
        case .east: return "郑州大学东校区医学院美食"
        }
    }

    var baiduKeyword: String {
        switch self {
        case .main: return "郑州大学主校区美食"
        case .south: return "郑州大学南校区美食"
        case .north: return "郑州大学北校区美食"
        case .east: return "郑州大学东校区美食"
        }
    }
}

enum CampusArea: String, Codable, CaseIterable, Identifiable {
    // 主校区
    case heyuan = "HEYUAN"
    case liuyuan = "LIUYUAN"
    case juyuan = "JUYUAN"
    case songyuan = "SONGYUAN"
    case commercialStreet = "COMMERCIAL_STREET"
    case offCampus = "OFF_CAMPUS"

    // 南校区
    case southDongyuan = "SOUTH_DONGYUAN"
    case southYuanzhongyuan = "SOUTH_YUANZHONGYUAN"
    case southXueyuan = "SOUTH_XUEYUAN"
    case southOffCampus = "SOUTH_OFF_CAMPUS"

    // 北校区
    case northXueyi = "NORTH_XUEYI"
    case northXueer = "NORTH_XUEER"
    case northXuesanHalal = "NORTH_XUESAN_HALAL"
    case northFoodPlaza = "NORTH_FOOD_PLAZA"
    case northOffCampus = "NORTH_OFF_CAMPUS"

    // 东校区
    case eastFloor1 = "EAST_FLOOR1"
    case eastFloor2 = "EAST_FLOOR2"
    case eastPlaza3 = "EAST_PLAZA3"
    case eastOffCampus = "EAST_OFF_CAMPUS"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .heyuan: return "荷园"
        case .liuyuan: return "柳园"
        case .juyuan: return "菊园"
        case .songyuan: return "松园"
        case .commercialStreet: return "商业街"
        case .offCampus: return "校外/正弘汇"
        case .southDongyuan: return "东苑餐厅"
        case .southYuanzhongyuan: return "园中苑"
        case .southXueyuan: return "学苑/清真"
        case .southOffCampus: return "大学路商圈"
        case .northXueyi: return "学一食堂"
        case .northXueer: return "学二食堂"
        case .northXuesanHalal: return "学三/清真"
        case .northFoodPlaza: return "美食广场"
        case .northOffCampus: return "文化路商圈"
        case .eastFloor1: return "一楼餐厅"
        case .eastFloor2: return "二楼学生餐厅"
        case .eastPlaza3: return "三楼美食广场"
        case .eastOffCampus: return "医学院商圈"
        }
    }

    var campus: ZzuCampus {
        switch self {
        case .heyuan, .liuyuan, .juyuan, .songyuan, .commercialStreet, .offCampus:
            return .main
        case .southDongyuan, .southYuanzhongyuan, .southXueyuan, .southOffCampus:
            return .south
        case .northXueyi, .northXueer, .northXuesanHalal, .northFoodPlaza, .northOffCampus:
            return .north
        case .eastFloor1, .eastFloor2, .eastPlaza3, .eastOffCampus:
            return .east
        }
    }

    static func areasFor(_ campus: ZzuCampus) -> [CampusArea] {
        allCases.filter { $0.campus == campus }
    }

    static func defaultCustomAreaFor(_ campus: ZzuCampus) -> CampusArea {
        switch campus {
        case .main: return .commercialStreet
        case .south: return .southOffCampus
        case .north: return .northFoodPlaza
        case .east: return .eastPlaza3
        }
    }
}

struct CanteenSpot: Identifiable, Codable, Equatable, Hashable {
    var id: String
    var name: String
    var area: CampusArea
    var signatureDishes: String
    var avgPrice: Int
    var locationHint: String
    var windowInfo: String = ""
    var isCustom: Bool = false
    var campus: ZzuCampus = .main

    var resolvedCampus: ZzuCampus { area.campus }
}

// MARK: - Study Roulette (Backend Dev)

enum StudyDomain: String, Codable, CaseIterable, Identifiable {
    case languageAndBase = "LANGUAGE_BASE"
    case networkAndProtocol = "NETWORK_PROTOCOL"
    case databaseAndCache = "DATABASE_CACHE"
    case frameworkAndEngineering = "FRAMEWORK_ENGINEERING"
    case architectureAndOps = "ARCHITECTURE_OPS"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .languageAndBase: return "语言与基础"
        case .networkAndProtocol: return "网络与协议"
        case .databaseAndCache: return "数据库与缓存"
        case .frameworkAndEngineering: return "框架与工程"
        case .architectureAndOps: return "进阶与部署"
        }
    }

    var sfSymbol: String {
        switch self {
        case .languageAndBase: return "chevron.left.forwardslash.chevron.right"
        case .networkAndProtocol: return "network"
        case .databaseAndCache: return "cylinder.split.1x2.fill"
        case .frameworkAndEngineering: return "hammer.fill"
        case .architectureAndOps: return "server.rack"
        }
    }
}

struct StudyTopic: Identifiable, Codable, Equatable, Hashable {
    var id: String
    var title: String
    var domain: StudyDomain
    var summary: String
    var suggestedMinutes: Int = 45
    var resourceHint: String = ""
    var isCustom: Bool = false
}

// MARK: - Theme

enum AppThemePalette: String, Codable, CaseIterable, Identifiable {
    case zzuCrimson = "ZZU_CRIMSON"
    case meihuTeal = "MEIHU_TEAL"
    case ginkgoGold = "GINKGO_GOLD"
    case lotusSakura = "LOTUS_SAKURA"
    case libraryIndigo = "LIBRARY_INDIGO"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .zzuCrimson: return "郑大红"
        case .meihuTeal: return "眉湖青"
        case .ginkgoGold: return "银杏金"
        case .lotusSakura: return "荷韵粉"
        case .libraryIndigo: return "博雅蓝"
        }
    }

    var subtitle: String {
        switch self {
        case .zzuCrimson: return "经典校徽红 · 沉稳大方"
        case .meihuTeal: return "眉湖湖水青 · 清爽专注"
        case .ginkgoGold: return "主校区银杏秋 · 温暖治愈"
        case .lotusSakura: return "荷园夏韵 · 柔和轻盈"
        case .libraryIndigo: return "图书馆深空蓝 · 理性高效"
        }
    }

    var previewHex: UInt32 {
        switch self {
        case .zzuCrimson: return 0x9B1B30
        case .meihuTeal: return 0x0F6B75
        case .ginkgoGold: return 0xA65E00
        case .lotusSakura: return 0xB83B68
        case .libraryIndigo: return 0x2952A3
        }
    }
}

enum ThemeModeOption: String, Codable, CaseIterable, Identifiable {
    case system = "SYSTEM"
    case light = "LIGHT"
    case dark = "DARK"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .system: return "跟随系统"
        case .light: return "浅色"
        case .dark: return "深色"
        }
    }
}

// MARK: - Root Persisted State

struct CampusDataState: Codable, Equatable {
    var schemaVersion: Int = 5
    var currentWeek: Int = 15
    var semesterStartDateIso: String = ""
    var selectedCampus: ZzuCampus = .main
    var themePalette: AppThemePalette = .zzuCrimson
    var themeMode: ThemeModeOption = .system
    var courses: [CourseItem] = []
    var ddls: [DdlItem] = []
    var gpaCourses: [GpaCourse] = []
    var gpaMode: GpaMode = .zzu4Step
    var priorCredits: Double = 42.0
    var priorGpa: Double = 3.45
    var canteenSpots: [CanteenSpot] = []
    var recentDraws: [String] = []
    var studyTopics: [StudyTopic] = []
    var recentStudyDraws: [String] = []

    init(
        schemaVersion: Int = 5,
        currentWeek: Int = 15,
        semesterStartDateIso: String = "",
        selectedCampus: ZzuCampus = .main,
        themePalette: AppThemePalette = .zzuCrimson,
        themeMode: ThemeModeOption = .system,
        courses: [CourseItem] = [],
        ddls: [DdlItem] = [],
        gpaCourses: [GpaCourse] = [],
        gpaMode: GpaMode = .zzu4Step,
        priorCredits: Double = 42.0,
        priorGpa: Double = 3.45,
        canteenSpots: [CanteenSpot] = [],
        recentDraws: [String] = [],
        studyTopics: [StudyTopic] = [],
        recentStudyDraws: [String] = []
    ) {
        self.schemaVersion = schemaVersion
        self.currentWeek = currentWeek
        self.semesterStartDateIso = semesterStartDateIso
        self.selectedCampus = selectedCampus
        self.themePalette = themePalette
        self.themeMode = themeMode
        self.courses = courses
        self.ddls = ddls
        self.gpaCourses = gpaCourses
        self.gpaMode = gpaMode
        self.priorCredits = priorCredits
        self.priorGpa = priorGpa
        self.canteenSpots = canteenSpots
        self.recentDraws = recentDraws
        self.studyTopics = studyTopics
        self.recentStudyDraws = recentStudyDraws
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try c.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? 1
        currentWeek = try c.decodeIfPresent(Int.self, forKey: .currentWeek) ?? 15
        semesterStartDateIso = try c.decodeIfPresent(String.self, forKey: .semesterStartDateIso) ?? ""
        selectedCampus = try c.decodeIfPresent(ZzuCampus.self, forKey: .selectedCampus) ?? .main
        themePalette = try c.decodeIfPresent(AppThemePalette.self, forKey: .themePalette) ?? .zzuCrimson
        themeMode = try c.decodeIfPresent(ThemeModeOption.self, forKey: .themeMode) ?? .system
        courses = try c.decodeIfPresent([CourseItem].self, forKey: .courses) ?? []
        ddls = try c.decodeIfPresent([DdlItem].self, forKey: .ddls) ?? []
        gpaCourses = try c.decodeIfPresent([GpaCourse].self, forKey: .gpaCourses) ?? []
        gpaMode = try c.decodeIfPresent(GpaMode.self, forKey: .gpaMode) ?? .zzu4Step
        priorCredits = try c.decodeIfPresent(Double.self, forKey: .priorCredits) ?? 42.0
        priorGpa = try c.decodeIfPresent(Double.self, forKey: .priorGpa) ?? 3.45
        canteenSpots = try c.decodeIfPresent([CanteenSpot].self, forKey: .canteenSpots) ?? []
        recentDraws = try c.decodeIfPresent([String].self, forKey: .recentDraws) ?? []
        studyTopics = try c.decodeIfPresent([StudyTopic].self, forKey: .studyTopics) ?? []
        recentStudyDraws = try c.decodeIfPresent([String].self, forKey: .recentStudyDraws) ?? []
    }
}

// MARK: - Period & Schedule Metadata

struct PeriodSlot: Identifiable, Equatable {
    let period: Int
    let startHour: Int
    let startMinute: Int
    let endHour: Int
    let endMinute: Int

    var id: Int { period }

    var startLabel: String { String(format: "%02d:%02d", startHour, startMinute) }
    var endLabel: String { String(format: "%02d:%02d", endHour, endMinute) }
    var startMinutesFromMidnight: Int { startHour * 60 + startMinute }
    var endMinutesFromMidnight: Int { endHour * 60 + endMinute }
}

enum DateHelper {
    static var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.firstWeekday = 2 // Monday
        cal.timeZone = TimeZone.current
        return cal
    }

    static let isoFormatter: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    static func parseIsoDate(_ str: String) -> Date? {
        isoFormatter.date(from: str.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    static func formatIsoDate(_ date: Date) -> String {
        isoFormatter.string(from: date)
    }

    static func mondayOfWeek(for date: Date) -> Date {
        let cal = calendar
        let comps = cal.dateComponents([.yearForWeekOfYear, .weekOfYear], from: date)
        return cal.date(from: comps) ?? cal.startOfDay(for: date)
    }

    static func daysBetween(from: Date, to: Date) -> Int {
        let cal = calendar
        let start = cal.startOfDay(for: from)
        let end = cal.startOfDay(for: to)
        return cal.dateComponents([.day], from: start, to: end).day ?? 0
    }

    /// 1 = 周一 .. 7 = 周日
    static func isoWeekday(for date: Date = Date()) -> Int {
        let weekday = calendar.component(.weekday, from: date) // 1 = Sun, 2 = Mon .. 7 = Sat
        return weekday == 1 ? 7 : weekday - 1
    }

    static func addDays(_ days: Int, to date: Date) -> Date {
        calendar.date(byAdding: .day, value: days, to: date) ?? date
    }

    static func shortMonthDay(_ date: Date) -> String {
        let comps = calendar.dateComponents([.month, .day], from: date)
        return "\(comps.month ?? 1)/\(comps.day ?? 1)"
    }
}

enum ZzuScheduleMeta {
    static let dayLabels = ["周一", "周二", "周三", "周四", "周五", "周六", "周日"]

    static let mainCampusBuildings = [
        "南核心教学楼",
        "北核心教学楼",
        "中核心教学楼",
        "信息工程学院楼",
        "图书馆",
        "中心体育馆",
        "工程训练中心",
    ]

    static let periodSlots: [PeriodSlot] = [
        PeriodSlot(period: 1, startHour: 8, startMinute: 0, endHour: 8, endMinute: 50),
        PeriodSlot(period: 2, startHour: 9, startMinute: 0, endHour: 9, endMinute: 50),
        PeriodSlot(period: 3, startHour: 10, startMinute: 10, endHour: 11, endMinute: 0),
        PeriodSlot(period: 4, startHour: 11, startMinute: 10, endHour: 12, endMinute: 0),
        PeriodSlot(period: 5, startHour: 14, startMinute: 0, endHour: 14, endMinute: 50),
        PeriodSlot(period: 6, startHour: 15, startMinute: 0, endHour: 15, endMinute: 50),
        PeriodSlot(period: 7, startHour: 16, startMinute: 10, endHour: 17, endMinute: 0),
        PeriodSlot(period: 8, startHour: 17, startMinute: 10, endHour: 18, endMinute: 0),
        PeriodSlot(period: 9, startHour: 19, startMinute: 0, endHour: 19, endMinute: 50),
        PeriodSlot(period: 10, startHour: 20, startMinute: 0, endHour: 20, endMinute: 50),
    ]

    static func formatPeriodRange(startPeriod: Int, endPeriod: Int) -> String {
        guard let start = periodSlots.first(where: { $0.period == startPeriod }),
              let end = periodSlots.first(where: { $0.period == endPeriod }) else {
            return "第\(startPeriod)-\(endPeriod)节"
        }
        return "第\(startPeriod)-\(endPeriod)节 · \(start.startLabel)-\(end.endLabel)"
    }

    static func periodStartLabel(_ period: Int) -> String {
        periodSlots.first(where: { $0.period == period })?.startLabel ?? ""
    }

    static func parseActiveWeeks(_ expr: String) -> [Int] {
        var normalized = expr
        let replacements: [(String, String)] = [
            ("（", "("), ("）", ")"),
            ("～", "-"), ("~", "-"), ("—", "-"), ("–", "-"), ("至", "-"), ("到", "-"),
            ("，", ","), ("、", ","), ("；", ","), (";", ","),
            ("第", ""),
        ]
        for (a, b) in replacements {
            normalized = normalized.replacingOccurrences(of: a, with: b)
        }
        normalized = normalized.replacingOccurrences(of: "\\s+", with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalized.isEmpty else { return [] }

        var result = Set<Int>()
        let rangeRegex = try? NSRegularExpression(pattern: #"(\d{1,2})-(\d{1,2})"#)
        let singleRegex = try? NSRegularExpression(pattern: #"\d{1,2}"#)

        for rawSeg in normalized.split(separator: ",") {
            let seg = String(rawSeg).trimmingCharacters(in: .whitespaces)
            if seg.isEmpty { continue }
            let segParity: Int
            if seg.contains("单") {
                segParity = 1
            } else if seg.contains("双") {
                segParity = 2
            } else {
                segParity = 0
            }
            let cleanSeg = seg
                .replacingOccurrences(of: "单", with: "")
                .replacingOccurrences(of: "双", with: "")
                .replacingOccurrences(of: "周", with: "")
                .replacingOccurrences(of: "(", with: "")
                .replacingOccurrences(of: ")", with: "")

            let nsClean = cleanSeg as NSString
            let fullRange = NSRange(location: 0, length: nsClean.length)
            if let m = rangeRegex?.firstMatch(in: cleanSeg, range: fullRange),
               let aRaw = Int(nsClean.substring(with: m.range(at: 1))),
               let bRaw = Int(nsClean.substring(with: m.range(at: 2))) {
                let a = min(25, max(1, aRaw))
                let b = min(25, max(1, bRaw))
                let lo = min(a, b)
                let hi = max(a, b)
                for w in lo...hi {
                    let ok: Bool
                    switch segParity {
                    case 1: ok = w % 2 == 1
                    case 2: ok = w % 2 == 0
                    default: ok = true
                    }
                    if ok { result.insert(w) }
                }
            } else if let matches = singleRegex?.matches(in: cleanSeg, range: fullRange) {
                for m in matches {
                    if let w = Int(nsClean.substring(with: m.range)), (1...25).contains(w) {
                        result.insert(w)
                    }
                }
            }
        }
        return result.sorted()
    }

    static func formatActiveWeeksLabel(_ weeks: [Int]) -> String {
        let sorted = Array(Set(weeks.filter { (1...25).contains($0) })).sorted()
        guard !sorted.isEmpty else { return "" }
        if sorted.count == 1 { return "\(sorted[0])周" }

        let isStep2 = zip(sorted, sorted.dropFirst()).allSatisfy { $1 - $0 == 2 }
        if sorted.count >= 3 && isStep2 {
            if sorted.allSatisfy({ $0 % 2 == 1 }) {
                return "\(sorted.first!)-\(sorted.last!)(单)周"
            }
            if sorted.allSatisfy({ $0 % 2 == 0 }) {
                return "\(sorted.first!)-\(sorted.last!)(双)周"
            }
        }

        var parts: [String] = []
        var runStart = sorted[0]
        var prev = sorted[0]
        for cur in sorted.dropFirst() {
            if cur == prev + 1 {
                prev = cur
            } else {
                parts.append(runStart == prev ? "\(runStart)" : "\(runStart)-\(prev)")
                runStart = cur
                prev = cur
            }
        }
        parts.append(runStart == prev ? "\(runStart)" : "\(runStart)-\(prev)")
        return parts.joined(separator: ",") + "周"
    }

    static func weekDates(semesterStartDateIso: String, week: Int) -> [Date]? {
        guard !semesterStartDateIso.trimmingCharacters(in: .whitespaces).isEmpty,
              let start = DateHelper.parseIsoDate(semesterStartDateIso) else {
            return nil
        }
        let mondayStart = DateHelper.mondayOfWeek(for: start)
        let weekStart = DateHelper.addDays((week - 1) * 7, to: mondayStart)
        return (0..<7).map { DateHelper.addDays($0, to: weekStart) }
    }
}
