import Foundation

enum PortalImportMode: String, Identifiable {
    case courses
    case grades
    case exams

    var id: String { rawValue }
}

struct CourseExtractionResult {
    let sourceLabel: String
    let courses: [CourseItem]
    let semesterStartDateIso: String
}

struct ExamExtractionResult {
    let sourceLabel: String
    let exams: [DdlItem]
}

private struct RawExtractedCourse: Decodable {
    let name: String?
    let location: String?
    let teacher: String?
    let dayOfWeek: Int?
    let startPeriod: Int?
    let endPeriod: Int?
    let startWeek: Int?
    let endWeek: Int?
    let weekParity: Int?
    let weeksLabel: String?
    let activeWeeks: [Int]?
    let credit: Double?
}

private struct RawCoursePayload: Decodable {
    let source: String?
    let semesterStartDate: String?
    let items: [RawExtractedCourse]?
}

private struct RawExtractedGrade: Decodable {
    let name: String?
    let credit: Double?
    let score: Int?
    let countInGpa: Bool?
    let officialGradePoint: Double?
}

private struct RawExtractedExam: Decodable {
    let courseName: String?
    let title: String?
    let dueDateIso: String?
    let timeRange: String?
    let location: String?
    let seatNo: String?
    let examType: String?
}

private struct RawExamPayload: Decodable {
    let source: String?
    let items: [RawExtractedExam]?
}

enum ZzuPortalImporter {
    static let urlZzuStudent = "https://jwxt.zzu.edu.cn/student/home"
    static let urlZzuSecondaryPortal = "https://jwxt.zzu.edu.cn/manager/secondary-portal"
    static let urlZzuExamArrange = "https://jwxt.zzu.edu.cn/student/for-std/exam-arrange"
    static let urlZzuEhall = "https://ehall.v.zzu.edu.cn/"
    static let urlZzuOldJw = "https://jw.v.zzu.edu.cn/eams/login.action"

    static func parseExtractedCoursesResult(_ rawResult: String) -> CourseExtractionResult {
        let trimmed = rawResult.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed != "null", let data = trimmed.data(using: .utf8) else {
            return CourseExtractionResult(sourceLabel: "", courses: [], semesterStartDateIso: "")
        }

        let decoder = JSONDecoder()
        let payload = try? decoder.decode(RawCoursePayload.self, from: data)
        let source = (payload?.source?.isEmpty == false) ? payload!.source! : "网页解析"
        let semesterStart = (payload?.semesterStartDate ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let rawList: [RawExtractedCourse]
        if let items = payload?.items {
            rawList = items
        } else if let list = try? decoder.decode([RawExtractedCourse].self, from: data) {
            rawList = list
        } else {
            rawList = []
        }

        var colorByName: [String: Int] = [:]
        var seenKeys = Set<String>()
        var result: [CourseItem] = []

        for item in rawList {
            let cleanName = (item.name ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let day = item.dayOfWeek ?? 0
            let sp = item.startPeriod ?? 0
            guard !cleanName.isEmpty, (1...7).contains(day), (1...10).contains(sp) else { continue }

            let colorIdx: Int
            if let existing = colorByName[cleanName] {
                colorIdx = existing
            } else {
                colorIdx = colorByName.count % 6
                colorByName[cleanName] = colorIdx
            }

            let startP = min(10, max(1, sp))
            let endP = min(10, max(startP, item.endPeriod ?? startP))
            let rawWeeks = item.activeWeeks ?? []
            let rawLabel = (item.weeksLabel ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let exactWeeks: [Int]
            if !rawWeeks.isEmpty {
                exactWeeks = Array(Set(rawWeeks.filter { (1...25).contains($0) })).sorted()
            } else if !rawLabel.isEmpty {
                exactWeeks = ZzuScheduleMeta.parseActiveWeeks(rawLabel)
            } else {
                exactWeeks = []
            }

            let startW = min(25, max(1, exactWeeks.min() ?? (item.startWeek ?? 1)))
            let endW = min(25, max(startW, exactWeeks.max() ?? (item.endWeek ?? 18)))
            let parity: Int
            if exactWeeks.count >= 2 {
                if exactWeeks.allSatisfy({ $0 % 2 == 1 }) { parity = 1 }
                else if exactWeeks.allSatisfy({ $0 % 2 == 0 }) { parity = 2 }
                else { parity = 0 }
            } else {
                parity = min(2, max(0, item.weekParity ?? 0))
            }
            let cleanLabel = rawLabel.isEmpty
                ? (exactWeeks.isEmpty ? "" : ZzuScheduleMeta.formatActiveWeeksLabel(exactWeeks))
                : rawLabel
            let loc = (item.location ?? "").trimmingCharacters(in: .whitespacesAndNewlines)

            let course = CourseItem(
                id: UUID().uuidString,
                name: cleanName,
                location: loc.isEmpty ? "主校区教学楼" : loc,
                teacher: (item.teacher ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
                dayOfWeek: day,
                startPeriod: startP,
                endPeriod: endP,
                startWeek: startW,
                endWeek: endW,
                weekParity: parity,
                weeksLabel: cleanLabel,
                activeWeeks: exactWeeks,
                credit: min(20.0, max(0.25, item.credit ?? 3.0)),
                colorIndex: colorIdx
            )
            let key = "\(course.name)|\(course.dayOfWeek)|\(course.startPeriod)-\(course.endPeriod)|\(course.weekSignature())|\(course.location)"
            if !seenKeys.contains(key) {
                seenKeys.insert(key)
                result.append(course)
            }
        }

        result.sort {
            if $0.dayOfWeek != $1.dayOfWeek { return $0.dayOfWeek < $1.dayOfWeek }
            if $0.startPeriod != $1.startPeriod { return $0.startPeriod < $1.startPeriod }
            return $0.startWeek < $1.startWeek
        }

        return CourseExtractionResult(sourceLabel: source, courses: result, semesterStartDateIso: semesterStart)
    }

    static func parseExtractedGradesJson(_ rawResult: String) -> [GpaCourse] {
        let trimmed = rawResult.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed != "null", let data = trimmed.data(using: .utf8),
              let rawList = try? JSONDecoder().decode([RawExtractedGrade].self, from: data) else {
            return []
        }
        return rawList.compactMap { item -> GpaCourse? in
            let name = (item.name ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty else { return nil }
            let official = item.officialGradePoint.flatMap { (0.0...5.0).contains($0) ? $0 : nil }
            return GpaCourse(
                id: UUID().uuidString,
                name: name,
                credit: min(20.0, max(0.25, item.credit ?? 2.0)),
                score: min(100, max(0, item.score ?? 85)),
                isLocked: true,
                countInGpa: item.countInGpa ?? true,
                officialGradePoint: official
            )
        }
    }

    static func parseExtractedExamsResult(_ rawResult: String) -> ExamExtractionResult {
        let trimmed = rawResult.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed != "null", let data = trimmed.data(using: .utf8) else {
            return ExamExtractionResult(sourceLabel: "", exams: [])
        }
        let decoder = JSONDecoder()
        let payload = try? decoder.decode(RawExamPayload.self, from: data)
        let source = (payload?.source?.isEmpty == false) ? payload!.source! : "教务考试解析"
        let rawList: [RawExtractedExam]
        if let items = payload?.items {
            rawList = items
        } else if let list = try? decoder.decode([RawExtractedExam].self, from: data) {
            rawList = list
        } else {
            rawList = []
        }

        var seen = Set<String>()
        var out: [DdlItem] = []
        for item in rawList {
            let course = (item.courseName ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let rawTitle = (item.title ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let dueDateIso = normalizeIsoDate((item.dueDateIso ?? "").trimmingCharacters(in: .whitespacesAndNewlines))
            guard !dueDateIso.isEmpty else { continue }
            let finalCourse = course.isEmpty ? rawTitle : course
            guard !finalCourse.isEmpty else { continue }

            let examType = (item.examType ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let title: String
            if !rawTitle.isEmpty {
                title = rawTitle
            } else if !examType.isEmpty && examType.count <= 8 {
                title = "\(finalCourse) \(examType)"
            } else {
                title = "\(finalCourse) 考试"
            }

            var noteParts: [String] = []
            let timeRange = (item.timeRange ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let location = (item.location ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let seatNo = (item.seatNo ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if !timeRange.isEmpty { noteParts.append("时间：\(timeRange)") }
            if !location.isEmpty { noteParts.append("考场：\(location)") }
            if !seatNo.isEmpty { noteParts.append("座号：\(seatNo)") }
            if !examType.isEmpty && !title.contains(examType) { noteParts.append("类型：\(examType)") }

            let key = "\(finalCourse)|\(dueDateIso)|\(timeRange)"
            guard !seen.contains(key) else { continue }
            seen.insert(key)

            out.append(DdlItem(
                id: UUID().uuidString,
                title: title,
                courseName: finalCourse,
                category: .exam,
                dueDateIso: dueDateIso,
                note: noteParts.joined(separator: " · "),
                isDone: false
            ))
        }

        out.sort { $0.dueDateIso < $1.dueDateIso }
        return ExamExtractionResult(sourceLabel: source, exams: out)
    }

    /// 文本 / HTML / JSON 粘贴解析考试安排
    static func parseExamsFromTextOrHtml(_ content: String) -> [DdlItem] {
        let trimmed = content.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }

        if (trimmed.hasPrefix("{") || trimmed.hasPrefix("[")),
           (trimmed.contains("dueDateIso") || trimmed.contains("examDate") || trimmed.contains("examTime") || trimmed.contains("courseName")) {
            let direct = parseExtractedExamsResult(trimmed).exams
            if !direct.isEmpty { return direct }
            let fromJson = parseExamJsonText(trimmed)
            if !fromJson.isEmpty { return fromJson }
        }

        let cleaned = content.lowercased().contains("<tr") ? stripHtmlTableToLines(content) : content
        let lines = cleaned
            .replacingOccurrences(of: "\r\n", with: "\n")
            .split(separator: "\n")
            .map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        let dateRegex = try? NSRegularExpression(pattern: #"(20\d{2})\s*[-/.年]\s*(\d{1,2})\s*[-/.月]\s*(\d{1,2})日?"#)
        let timeRegex = try? NSRegularExpression(pattern: #"(\d{1,2}[:：]\d{2})\s*[-~～至到]\s*(\d{1,2}[:：]\d{2})"#)
        let seatRegex = try? NSRegularExpression(pattern: #"(?:座号|座位号?|号位)\s*[:：]?\s*([A-Za-z0-9-]+)"#)
        let codeRegex = try? NSRegularExpression(pattern: #"^[A-Za-z0-9_-]{4,}$"#)
        let excludedTokens: Set<String> = [
            "课程名称", "考试时间", "考试日期", "考试地点", "考场", "座号", "座位号", "考试类型", "状态",
            "正常", "已安排", "未开始", "未结束", "已结束", "进行中", "闭卷", "开卷", "笔试", "机考",
            "期末", "期中", "期末考试", "期中考试", "补考", "缓考"
        ]

        var seen = Set<String>()
        var out: [DdlItem] = []

        for line in lines {
            if line.contains("课程名称") && (line.contains("考试") || line.contains("考场")) { continue }
            let nsLine = line as NSString
            let fullRange = NSRange(location: 0, length: nsLine.length)
            guard let dm = dateRegex?.firstMatch(in: line, range: fullRange) else { continue }

            let y = nsLine.substring(with: dm.range(at: 1))
            let mo = Int(nsLine.substring(with: dm.range(at: 2))) ?? 0
            let d = Int(nsLine.substring(with: dm.range(at: 3))) ?? 0
            guard (1...12).contains(mo), (1...31).contains(d) else { continue }
            let dueDateIso = String(format: "%@-%02d-%02d", y, mo, d)

            var timeRange = ""
            if let tm = timeRegex?.firstMatch(in: line, range: fullRange) {
                let t1 = nsLine.substring(with: tm.range(at: 1)).replacingOccurrences(of: "：", with: ":")
                let t2 = nsLine.substring(with: tm.range(at: 2)).replacingOccurrences(of: "：", with: ":")
                timeRange = "\(t1)-\(t2)"
            }

            var seatNo = ""
            if let sm = seatRegex?.firstMatch(in: line, range: fullRange) {
                seatNo = nsLine.substring(with: sm.range(at: 1))
            }

            var tokens = line
                .replacingOccurrences(of: #"[\t,，|]+|\s{2,}"#, with: "\t", options: .regularExpression)
                .split(separator: "\t")
                .map { String($0).trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
            if tokens.count < 2 {
                tokens = line.split(whereSeparator: \.isWhitespace).map(String.init)
            }

            let courseName = tokens.first { tok in
                tok.unicodeScalars.contains { $0.value >= 0x4E00 && $0.value <= 0x9FFF }
                    && !excludedTokens.contains(tok)
                    && !matches(dateRegex, in: tok)
                    && !matches(timeRegex, in: tok)
                    && !tok.hasSuffix("校区")
                    && !tok.hasPrefix("座号")
                    && !tok.hasPrefix("座位")
            } ?? tokens.first { tok in
                tok.count >= 2 && !fullMatches(codeRegex, in: tok) && !matches(dateRegex, in: tok) && !matches(timeRegex, in: tok)
            } ?? ""
            guard !courseName.isEmpty else { continue }

            let examType = tokens.first { tok in
                tok != courseName && (tok.contains("期末") || tok.contains("期中") || tok.contains("补考") || tok.contains("缓考") || tok == "闭卷" || tok == "开卷" || tok == "机考")
            } ?? ""

            let location = tokens.first { tok in
                tok != courseName
                    && tok != examType
                    && !matches(dateRegex, in: tok)
                    && !matches(timeRegex, in: tok)
                    && !tok.hasPrefix("座号")
                    && !tok.hasPrefix("座位")
                    && (tok.contains("楼") || tok.contains("教") || tok.contains("室") || tok.contains("馆") || tok.contains("中心") || tok.contains("校区") || tok.range(of: #"\d+[-_]\d+"#, options: .regularExpression) != nil)
            } ?? ""

            if seatNo.isEmpty, let lastTok = tokens.last,
               lastTok != courseName, lastTok != location,
               lastTok.range(of: #"^\d{1,3}$"#, options: .regularExpression) != nil {
                seatNo = lastTok
            }

            var noteParts: [String] = []
            if !timeRange.isEmpty { noteParts.append("时间：\(timeRange)") }
            if !location.isEmpty { noteParts.append("考场：\(location)") }
            if !seatNo.isEmpty { noteParts.append("座号：\(seatNo)") }
            if !examType.isEmpty { noteParts.append("类型：\(examType)") }

            let title: String
            if examType == "期末" || examType == "期中" {
                title = "\(courseName) \(examType)考试"
            } else if !examType.isEmpty && examType.contains("考") {
                title = "\(courseName) \(examType)"
            } else {
                title = "\(courseName) 考试"
            }

            let key = "\(courseName)|\(dueDateIso)|\(timeRange)"
            guard !seen.contains(key) else { continue }
            seen.insert(key)

            out.append(DdlItem(
                id: UUID().uuidString,
                title: title,
                courseName: courseName,
                category: .exam,
                dueDateIso: dueDateIso,
                note: noteParts.joined(separator: " · "),
                isDone: false
            ))
        }

        if out.isEmpty {
            out = parseZzuExamMultiLineBlocks(lines)
        }

        out.sort { $0.dueDateIso < $1.dueDateIso }
        return out
    }

    /// 解析郑州大学新版教务「考试信息」多行卡片/无表头列表格式
    private static func parseZzuExamMultiLineBlocks(_ lines: [String]) -> [DdlItem] {
        let dateRegex = try? NSRegularExpression(pattern: #"(20\d{2})\s*[-/.年]\s*(\d{1,2})\s*[-/.月]\s*(\d{1,2})日?"#)
        let timeRegex = try? NSRegularExpression(pattern: #"(\d{1,2}[:：]\d{2})\s*[-~～至到]\s*(\d{1,2}[:：]\d{2})"#)
        let seatRegex = try? NSRegularExpression(pattern: #"(?:座号|座位号?|号位)\s*[:：]?\s*([A-Za-z0-9-]+)"#)
        let locationRegex = try? NSRegularExpression(pattern: #"^(主校区|南校区|北校区|东校区|新校区|老校区)|校区|教学楼|实验楼|综合楼|教室|实验室|机房|体育馆|礼堂|考场|[东南西北中]\d+[_-]\d+|\b\d{1,2}[-_]\d{3}\b"#)
        let semesterRegex = try? NSRegularExpression(pattern: #"^20\d{2}-20\d{2}-\d$"#)
        let pureCodeRegex = try? NSRegularExpression(pattern: #"^[A-Za-z0-9_-]{4,}$"#)
        let examTypes: Set<String> = ["期末", "期中", "补考", "缓考", "重修", "期末考试", "期中考试", "闭卷", "开卷", "机考", "笔试", "考查"]
        let noiseLines: Set<String> = ["未结束", "已结束", "进行中", "正常", "已安排", "待安排", "查看已结束", "收起已结束", "刷新", "返回", "导出", "考试信息", "考试安排", "我的考试"]

        var seen = Set<String>()
        var out: [DdlItem] = []

        for i in lines.indices {
            guard matches(dateRegex, in: lines[i]) else { continue }
            var block = [lines[i]]
            var j = i + 1
            while j < min(lines.count, i + 8) {
                if matches(dateRegex, in: lines[j]) { break }
                if lines[j].hasPrefix("查看已结束") || lines[j].hasPrefix("打印") { break }
                block.append(lines[j])
                j += 1
            }

            var dueDateIso = ""
            var timeRange = ""
            var location = ""
            var seatNo = ""
            var examType = ""
            var courseName = ""

            for raw in block {
                let tok = raw.trimmingCharacters(in: .whitespacesAndNewlines)
                if tok.isEmpty || noiseLines.contains(tok) || fullMatches(semesterRegex, in: tok) { continue }
                let nsTok = tok as NSString
                let range = NSRange(location: 0, length: nsTok.length)

                let hasDate = dateRegex?.firstMatch(in: tok, range: range)
                let hasTime = timeRegex?.firstMatch(in: tok, range: range)
                if let dm = hasDate, dueDateIso.isEmpty {
                    let y = nsTok.substring(with: dm.range(at: 1))
                    let mo = Int(nsTok.substring(with: dm.range(at: 2))) ?? 0
                    let d = Int(nsTok.substring(with: dm.range(at: 3))) ?? 0
                    if (1...12).contains(mo), (1...31).contains(d) {
                        dueDateIso = String(format: "%@-%02d-%02d", y, mo, d)
                    }
                }
                if let tm = hasTime, timeRange.isEmpty {
                    let t1 = nsTok.substring(with: tm.range(at: 1)).replacingOccurrences(of: "：", with: ":")
                    let t2 = nsTok.substring(with: tm.range(at: 2)).replacingOccurrences(of: "：", with: ":")
                    timeRange = "\(t1)-\(t2)"
                }
                if let sm = seatRegex?.firstMatch(in: tok, range: range), seatNo.isEmpty {
                    seatNo = nsTok.substring(with: sm.range(at: 1))
                    continue
                }
                if examTypes.contains(tok) {
                    if examType.isEmpty { examType = tok }
                    continue
                }
                if hasDate != nil || hasTime != nil { continue }
                if matches(locationRegex, in: tok) {
                    if location.isEmpty { location = tok }
                    continue
                }
                if courseName.isEmpty && !fullMatches(pureCodeRegex, in: tok) && tok.count >= 2 {
                    courseName = tok
                }
            }

            guard !dueDateIso.isEmpty, !courseName.isEmpty else { continue }
            var noteParts: [String] = []
            if !timeRange.isEmpty { noteParts.append("时间：\(timeRange)") }
            if !location.isEmpty { noteParts.append("考场：\(location)") }
            if !seatNo.isEmpty { noteParts.append("座号：\(seatNo)") }
            if !examType.isEmpty { noteParts.append("类型：\(examType)") }

            let title: String
            if examType == "期末" || examType == "期中" {
                title = "\(courseName) \(examType)考试"
            } else if !examType.isEmpty && examType.contains("考") {
                title = "\(courseName) \(examType)"
            } else {
                title = "\(courseName) 考试"
            }

            let key = "\(courseName)|\(dueDateIso)|\(timeRange)"
            guard !seen.contains(key) else { continue }
            seen.insert(key)

            out.append(DdlItem(
                id: UUID().uuidString,
                title: title,
                courseName: courseName,
                category: .exam,
                dueDateIso: dueDateIso,
                note: noteParts.joined(separator: " · "),
                isDone: false
            ))
        }
        return out
    }

    private static func parseExamJsonText(_ raw: String) -> [DdlItem] {
        guard let data = raw.data(using: .utf8),
              let root = try? JSONSerialization.jsonObject(with: data) else {
            return []
        }
        var dicts: [[String: Any]] = []
        func collect(_ obj: Any) {
            if let d = obj as? [String: Any] {
                if d["courseName"] != nil || d["course"] != nil || d["examDate"] != nil || d["examTime"] != nil {
                    dicts.append(d)
                }
                for (_, v) in d { collect(v) }
            } else if let arr = obj as? [Any] {
                for item in arr { collect(item) }
            }
        }
        collect(root)

        let dateRegex = try? NSRegularExpression(pattern: #"(20\d{2})\s*[-/.年]\s*(\d{1,2})\s*[-/.月]\s*(\d{1,2})"#)
        let timeRegex = try? NSRegularExpression(pattern: #"(\d{1,2}:\d{2})\s*[-~～至到]\s*(\d{1,2}:\d{2})"#)
        var seen = Set<String>()
        var out: [DdlItem] = []

        for d in dicts {
            let course = extractAnyName(d["courseName"] ?? d["course"] ?? d["lessonName"] ?? d["examName"])
            guard !course.isEmpty else { continue }
            let combinedDate = [d["examDate"], d["examTime"], d["dateTimePlace"], d["startTime"], d["date"]]
                .compactMap { $0 as? String }
                .joined(separator: " ")
            let ns = combinedDate as NSString
            guard let dm = dateRegex?.firstMatch(in: combinedDate, range: NSRange(location: 0, length: ns.length)) else { continue }
            let y = ns.substring(with: dm.range(at: 1))
            let mo = Int(ns.substring(with: dm.range(at: 2))) ?? 0
            let day = Int(ns.substring(with: dm.range(at: 3))) ?? 0
            guard (1...12).contains(mo), (1...31).contains(day) else { continue }
            let iso = String(format: "%@-%02d-%02d", y, mo, day)

            var timeRange = ""
            if let tm = timeRegex?.firstMatch(in: combinedDate, range: NSRange(location: 0, length: ns.length)) {
                timeRange = "\(ns.substring(with: tm.range(at: 1)))-\(ns.substring(with: tm.range(at: 2)))"
            }
            let room = extractAnyName(d["roomName"] ?? d["room"] ?? d["examRoom"] ?? d["examPlace"] ?? d["place"])
            let seat = (d["seatNo"] ?? d["seatNum"] ?? d["seat"]).map { "\($0)" }?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            var noteParts: [String] = []
            if !timeRange.isEmpty { noteParts.append("时间：\(timeRange)") }
            if !room.isEmpty { noteParts.append("考场：\(room)") }
            if !seat.isEmpty { noteParts.append("座号：\(seat)") }

            let key = "\(course)|\(iso)|\(timeRange)"
            guard !seen.contains(key) else { continue }
            seen.insert(key)
            out.append(DdlItem(
                id: UUID().uuidString,
                title: "\(course) 考试",
                courseName: course,
                category: .exam,
                dueDateIso: iso,
                note: noteParts.joined(separator: " · "),
                isDone: false
            ))
        }
        return out.sorted { $0.dueDateIso < $1.dueDateIso }
    }

    private static func normalizeIsoDate(_ raw: String) -> String {
        let regex = try? NSRegularExpression(pattern: #"(20\d{2})\s*[-/.年]\s*(\d{1,2})\s*[-/.月]\s*(\d{1,2})"#)
        let ns = raw as NSString
        guard let m = regex?.firstMatch(in: raw, range: NSRange(location: 0, length: ns.length)) else { return "" }
        let y = ns.substring(with: m.range(at: 1))
        let mo = Int(ns.substring(with: m.range(at: 2))) ?? 0
        let d = Int(ns.substring(with: m.range(at: 3))) ?? 0
        guard (1...12).contains(mo), (1...31).contains(d) else { return "" }
        return String(format: "%@-%02d-%02d", y, mo, d)
    }

    /// 兜底文本/HTML/JSON 解析课表
    static func parseCoursesFromTextOrHtml(_ content: String) -> [CourseItem] {
        let trimmed = content.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.contains("studentTableVms") || trimmed.contains("courseTableVms") ||
            (trimmed.contains("\"scheduleList\"") && trimmed.contains("\"lessonList\"")) ||
            (trimmed.contains("\"activities\"") && (trimmed.contains("\"weekday\"") || trimmed.contains("\"startUnit\""))) {
            let fromJson = parseShuweiJsonText(trimmed)
            if !fromJson.isEmpty { return fromJson }
        }
        if content.contains("TaskActivity(") {
            let eams = parseEamsHtmlSource(content)
            if !eams.isEmpty { return eams }
        }
        let zzuBlocks = parseZzuFormattedBlocks(content)
        if !zzuBlocks.isEmpty { return zzuBlocks }

        let dayRegex = try? NSRegularExpression(pattern: #"周([一二三四五六日天1-7])|星期([一二三四五六日天1-7])"#)
        let periodRegex = try? NSRegularExpression(pattern: #"第?(\d{1,2})\s*[-~至到]\s*(\d{1,2})节?"#)
        let weekRegex = try? NSRegularExpression(pattern: #"(\d{1,2})\s*[-~]\s*(\d{1,2})周"#)
        let roomNumRegex = try? NSRegularExpression(pattern: #"\d+-\d+"#)

        let lines = content
            .replacingOccurrences(of: "\r\n", with: "\n")
            .split(separator: "\n")
            .map { String($0).trimmingCharacters(in: .whitespaces) }
            .filter { $0.count >= 4 && !$0.hasPrefix("#") }

        var parsed: [CourseItem] = []
        for (idx, line) in lines.enumerated() {
            let nsLine = line as NSString
            let fullRange = NSRange(location: 0, length: nsLine.length)
            guard let dayMatch = dayRegex?.firstMatch(in: line, range: fullRange) else { continue }
            let g1 = dayMatch.range(at: 1).location != NSNotFound ? nsLine.substring(with: dayMatch.range(at: 1)) : ""
            let g2 = dayMatch.range(at: 2).location != NSNotFound ? nsLine.substring(with: dayMatch.range(at: 2)) : ""
            guard let dayChar = (g1.isEmpty ? g2 : g1).first, let dayOfWeek = chineseDayToInt(dayChar) else { continue }

            var startPeriod = 1
            var endPeriod = 2
            if let pm = periodRegex?.firstMatch(in: line, range: fullRange) {
                startPeriod = min(10, max(1, Int(nsLine.substring(with: pm.range(at: 1))) ?? 1))
                endPeriod = min(10, max(startPeriod, Int(nsLine.substring(with: pm.range(at: 2))) ?? min(10, startPeriod + 1)))
            }

            var startWeek = 1
            var endWeek = 18
            if let wm = weekRegex?.firstMatch(in: line, range: fullRange) {
                startWeek = min(20, max(1, Int(nsLine.substring(with: wm.range(at: 1))) ?? 1))
                endWeek = min(20, max(startWeek, Int(nsLine.substring(with: wm.range(at: 2))) ?? 18))
            }

            let tokens = line
                .replacingOccurrences(of: #"[\t,，|]+|\s{2,}"#, with: "\t", options: .regularExpression)
                .split(separator: "\t")
                .map { String($0).trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }

            let name = tokens.first { tok in
                !matches(dayRegex, in: tok) && !fullMatches(periodRegex, in: tok)
            } ?? String(line.prefix(dayMatch.range.location)).trimmingCharacters(in: .whitespaces)
            guard !name.isEmpty else { continue }

            let location = tokens.first { tok in
                tok != name && (tok.contains("楼") || tok.contains("教") || tok.contains("馆") || tok.contains("室") || tok.contains("中心") || matches(roomNumRegex, in: tok))
            } ?? (tokens.count > 3 ? tokens[3] : "主校区教学楼")

            let credit = tokens.last.flatMap(Double.init).flatMap { (0.25...20.0).contains($0) ? $0 : nil } ?? 3.0
            let teacher = tokens.first { tok in
                tok != name && tok != location && !matches(dayRegex, in: tok) && !matches(periodRegex, in: tok) && !matches(weekRegex, in: tok) && Double(tok) == nil && tok.count <= 6
            } ?? ""

            parsed.append(CourseItem(
                id: UUID().uuidString,
                name: name,
                location: location,
                teacher: teacher,
                dayOfWeek: dayOfWeek,
                startPeriod: startPeriod,
                endPeriod: endPeriod,
                startWeek: startWeek,
                endWeek: endWeek,
                credit: credit,
                colorIndex: idx % 6
            ))
        }
        return parsed
    }

    /// 郑大新版教务单元格块解析器
    static func parseZzuFormattedBlocks(_ content: String, defaultDayOfWeek: Int = 1) -> [CourseItem] {
        let anchorRegex = try? NSRegularExpression(pattern: #"(?:#\d+\s*)?\(((?:[^()]+|\([^()]*\))*周(?:\([单双]\)|[单双])?)\)\s*\(第?(\d{1,2})(?:\s*[-~,，]\s*(\d{1,2}))*节\)\s*(.*)"#)
        let codeRegex = try? NSRegularExpression(pattern: #"^\(?\d{4,}[-_]\d+\)?$"#)
        let dayHeaderRegex = try? NSRegularExpression(pattern: #"^(?:星期|周)([一二三四五六日天1-7])$"#)
        let rosterRegex = try? NSRegularExpression(pattern: #"^全校$|人数\s*[:：]|\d{2,4}级|级\d*班|;\s*|；\s*|卓越工程师|\d+班$|实验班$|全校公选"#)

        let normalized = content
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "（", with: "(")
            .replacingOccurrences(of: "）", with: ")")
            .replacingOccurrences(
                of: #"([^\n])\s+((?:#\d+\s*)?\((?:[^()]+|\([^()]*\))*周(?:\([单双]\)|[单双])?\)\s*\(第?\d{1,2}(?:\s*[-~,，]\s*\d{1,2})*节\))"#,
                with: "$1\n$2",
                options: .regularExpression
            )

        let rawLines = normalized.split(separator: "\n").map { String($0).trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        var merged: [String] = []
        for line in rawLines {
            if !merged.isEmpty,
               (line == ")" || line.range(of: #"^\(?[ⅠⅡⅢⅣI1-4]+\)$"#, options: .regularExpression) != nil || line.range(of: #"^第?\d{1,2}(?:[-~,，]\d{1,2})*节\)$"#, options: .regularExpression) != nil) {
                merged[merged.count - 1] += line
            } else {
                merged.append(line)
            }
        }

        var currentDay = min(7, max(1, defaultDayOfWeek))
        var lastCourseName = ""
        var colorByName: [String: Int] = [:]
        var out: [CourseItem] = []

        for idx in merged.indices {
            let line = merged[idx]
            let nsLine = line as NSString
            let fullRange = NSRange(location: 0, length: nsLine.length)

            if let dh = dayHeaderRegex?.firstMatch(in: line, range: fullRange),
               let ch = nsLine.substring(with: dh.range(at: 1)).first,
               let day = chineseDayToInt(ch) {
                currentDay = day
                lastCourseName = ""
                continue
            }

            guard let am = anchorRegex?.firstMatch(in: line, range: fullRange) else {
                if matches(rosterRegex, in: line) { lastCourseName = "" }
                continue
            }

            let weeksRaw = nsLine.substring(with: am.range(at: 1)).replacingOccurrences(of: " ", with: "")
            let exactWeeks = ZzuScheduleMeta.parseActiveWeeks(weeksRaw)
            let parity: Int
            if exactWeeks.count >= 2 {
                if exactWeeks.allSatisfy({ $0 % 2 == 1 }) { parity = 1 }
                else if exactWeeks.allSatisfy({ $0 % 2 == 0 }) { parity = 2 }
                else { parity = 0 }
            } else if weeksRaw.contains("单") && !weeksRaw.contains("双") {
                parity = 1
            } else if weeksRaw.contains("双") && !weeksRaw.contains("单") {
                parity = 2
            } else {
                parity = 0
            }

            let startW = min(25, max(1, exactWeeks.min() ?? 1))
            let endW = min(25, max(startW, exactWeeks.max() ?? 18))
            let startP = min(10, max(1, Int(nsLine.substring(with: am.range(at: 2))) ?? 1))
            let endPRaw = am.range(at: 3).location != NSNotFound ? Int(nsLine.substring(with: am.range(at: 3))) : nil
            let endP = min(10, max(startP, endPRaw ?? startP))

            let rawTail = nsLine.substring(with: am.range(at: 4))
                .replacingOccurrences(of: #"人数\s*[:：]\s*\d+\s*/\s*\d+.*$"#, with: "", options: .regularExpression)
                .trimmingCharacters(in: .whitespaces)

            let location: String
            let teacher: String
            if rawTail.hasPrefix("&") {
                let exp = rawTail.dropFirst().trimmingCharacters(in: .whitespaces)
                location = exp.isEmpty ? "专业实验室" : exp
                teacher = ""
            } else {
                var tokens = rawTail.split(whereSeparator: \.isWhitespace).map(String.init)
                var tName = ""
                if tokens.count >= 2, let last = tokens.last,
                   last.range(of: #"^[\u4e00-\u9fa5·]{2,4}$"#, options: .regularExpression) != nil,
                   last.range(of: #"(校区|教学楼|体育馆|操场|实验室|中心|全校)"#, options: .regularExpression) == nil {
                    tName = last
                    tokens.removeLast()
                }
                if tokens.count >= 2, let first = tokens.first,
                   ["主校区", "南校区", "北校区", "东校区"].contains(first) {
                    tokens.removeFirst()
                }
                let joinedLoc = tokens.joined(separator: " ").trimmingCharacters(in: .whitespaces)
                location = joinedLoc.isEmpty ? "主校区教学楼" : joinedLoc
                teacher = tName
            }

            var titleParts: [String] = []
            var hitPrevAnchor = false
            var b = idx - 1
            while b >= max(0, idx - 5) {
                let cand = merged[b]
                if fullMatches(codeRegex, in: cand) { b -= 1; continue }
                if matches(anchorRegex, in: cand) { hitPrevAnchor = true; break }
                if fullMatches(dayHeaderRegex, in: cand) || matches(rosterRegex, in: cand) { break }
                if cand.count >= 2 {
                    let cleanedTitle = cand.replacingOccurrences(of: #"^[★※•·\s]+"#, with: "", options: .regularExpression).trimmingCharacters(in: .whitespaces)
                    titleParts.insert(cleanedTitle, at: 0)
                    let prevLooksLikeStart = b > 0
                        && !fullMatches(codeRegex, in: merged[b - 1])
                        && !matches(anchorRegex, in: merged[b - 1])
                        && !fullMatches(dayHeaderRegex, in: merged[b - 1])
                        && !matches(rosterRegex, in: merged[b - 1])
                        && (cand.contains("》") || cand.range(of: #"^\(?[ⅠⅡⅢⅣI1-4]"#, options: .regularExpression) != nil || merged[b - 1].contains("《"))
                    if !prevLooksLikeStart { break }
                }
                b -= 1
            }

            let joinedTitle = titleParts.joined().trimmingCharacters(in: .whitespaces)
            let courseName = joinedTitle.isEmpty ? (hitPrevAnchor ? lastCourseName : "") : joinedTitle
            guard !courseName.isEmpty else { continue }
            lastCourseName = courseName

            let colorIdx: Int
            if let existing = colorByName[courseName] { colorIdx = existing }
            else { colorIdx = colorByName.count % 6; colorByName[courseName] = colorIdx }

            out.append(CourseItem(
                id: UUID().uuidString,
                name: courseName,
                location: location,
                teacher: teacher,
                dayOfWeek: currentDay,
                startPeriod: startP,
                endPeriod: endP,
                startWeek: startW,
                endWeek: endW,
                weekParity: parity,
                weeksLabel: weeksRaw,
                activeWeeks: exactWeeks,
                credit: 3.0,
                colorIndex: colorIdx
            ))
        }
        return out
    }

    private static func parseShuweiJsonText(_ raw: String) -> [CourseItem] {
        guard let startIdx = raw.firstIndex(of: "{"),
              let endIdx = raw.lastIndex(of: "}"),
              endIdx > startIdx,
              let data = String(raw[startIdx...endIdx]).data(using: .utf8),
              let rootObj = try? JSONSerialization.jsonObject(with: data) else {
            return []
        }
        var activities: [[String: Any]] = []
        collectActivities(from: rootObj, out: &activities)
        guard !activities.isEmpty else { return [] }

        var colorByName: [String: Int] = [:]
        var seen = Set<String>()
        var result: [CourseItem] = []

        for obj in activities {
            let rawName = extractAnyName(obj["courseName"] ?? obj["course"] ?? obj["lessonName"])
            let name = rawName.replacingOccurrences(of: #"[\(（][A-Za-z]{2,}\d+[^\)）]*[\)）]$"#, with: "", options: .regularExpression).trimmingCharacters(in: .whitespaces)
            guard !name.isEmpty else { continue }
            guard let weekday = intVal(obj["weekday"]) ?? intVal(obj["dayOfWeek"]), (1...7).contains(weekday) else { continue }
            guard let startUnit = intVal(obj["startUnit"]) ?? intVal(obj["startPeriod"]) ?? intVal(obj["startSection"]) else { continue }
            let endUnit = intVal(obj["endUnit"]) ?? intVal(obj["endPeriod"]) ?? intVal(obj["endSection"]) ?? startUnit
            let weekIndexes = ((obj["weekIndexes"] as? [Any]) ?? []).compactMap(intVal).filter { (1...25).contains($0) }
            let weeksStr = ((obj["weeksStr"] ?? obj["weekStr"]) as? String)?.trimmingCharacters(in: .whitespaces) ?? ""
            let exactWeeks = weekIndexes.isEmpty ? ZzuScheduleMeta.parseActiveWeeks(weeksStr) : Array(Set(weekIndexes)).sorted()
            let startW = min(25, max(1, exactWeeks.min() ?? 1))
            let endW = min(25, max(startW, exactWeeks.max() ?? 18))
            let parity: Int
            if exactWeeks.count >= 2 {
                if exactWeeks.allSatisfy({ $0 % 2 == 1 }) { parity = 1 }
                else if exactWeeks.allSatisfy({ $0 % 2 == 0 }) { parity = 2 }
                else { parity = 0 }
            } else { parity = 0 }

            let roomRaw = extractAnyName(obj["room"] ?? obj["roomName"] ?? obj["customPlace"] ?? obj["place"])
            let room = roomRaw.isEmpty ? "主校区教学楼" : roomRaw
            let teachers: String
            if let tArr = obj["teachers"] as? [Any] {
                teachers = tArr.map(extractAnyName).filter { !$0.isEmpty }.joined(separator: ",")
            } else {
                teachers = extractAnyName(obj["teacherName"] ?? obj["personName"])
            }
            let credit = doubleVal(obj["credits"]) ?? doubleVal(obj["credit"]) ?? 3.0
            let colorIdx: Int
            if let existing = colorByName[name] { colorIdx = existing }
            else { colorIdx = colorByName.count % 6; colorByName[name] = colorIdx }

            let c = CourseItem(
                id: UUID().uuidString,
                name: name,
                location: room,
                teacher: teachers,
                dayOfWeek: weekday,
                startPeriod: min(10, max(1, startUnit)),
                endPeriod: min(10, max(min(10, max(1, startUnit)), endUnit)),
                startWeek: startW,
                endWeek: endW,
                weekParity: parity,
                weeksLabel: weeksStr.isEmpty ? ZzuScheduleMeta.formatActiveWeeksLabel(exactWeeks) : weeksStr,
                activeWeeks: exactWeeks,
                credit: min(20.0, max(0.25, credit)),
                colorIndex: colorIdx
            )
            let key = "\(c.name)|\(c.dayOfWeek)|\(c.startPeriod)-\(c.endPeriod)|\(c.weekSignature())|\(c.location)"
            if !seen.contains(key) {
                seen.insert(key)
                result.append(c)
            }
        }
        return result
    }

    private static func collectActivities(from obj: Any, out: inout [[String: Any]]) {
        if let dict = obj as? [String: Any] {
            if let acts = dict["activities"] as? [[String: Any]] {
                out.append(contentsOf: acts)
            }
            for (_, v) in dict {
                collectActivities(from: v, out: &out)
            }
        } else if let arr = obj as? [Any] {
            for item in arr {
                collectActivities(from: item, out: &out)
            }
        }
    }

    private static func extractAnyName(_ val: Any?) -> String {
        if let s = val as? String { return s.trimmingCharacters(in: .whitespacesAndNewlines) }
        if let d = val as? [String: Any] {
            return ((d["nameZh"] ?? d["name"] ?? d["roomName"]) as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        }
        return ""
    }

    private static func intVal(_ val: Any?) -> Int? {
        if let i = val as? Int { return i }
        if let n = val as? NSNumber { return n.intValue }
        if let s = val as? String { return Int(s.trimmingCharacters(in: .whitespaces)) }
        return nil
    }

    private static func doubleVal(_ val: Any?) -> Double? {
        if let d = val as? Double { return d }
        if let n = val as? NSNumber { return n.doubleValue }
        if let s = val as? String { return Double(s.trimmingCharacters(in: .whitespaces)) }
        return nil
    }

    /// 文本/HTML 解析成绩
    static func parseGradesFromTextOrHtml(_ content: String) -> [GpaCourse] {
        let cleaned = content.lowercased().contains("<tr") ? stripHtmlTableToLines(content) : content
        let lines = cleaned
            .replacingOccurrences(of: "\r\n", with: "\n")
            .split(separator: "\n")
            .map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        let excludedNameTokens: Set<String> = [
            "必修", "选修", "公选", "公共选修", "任选", "任意选修", "通识选修", "校级选修", "限选",
            "考查", "考试", "正常", "初修", "重修",
            "优", "优秀", "良", "良好", "中", "中等", "及格", "不及格", "合格", "不合格",
            "通过", "不通过", "缺考", "缓考", "总计", "合计", "无", "不计绩点", "无绩点",
        ]
        let electiveNoGpaRegex = try? NSRegularExpression(pattern: #"(公选|公共选修|任选|任意选修|通识选修|校级选修|全校选修|不计绩点|无绩点)"#)

        var out: [GpaCourse] = []
        var seen = Set<String>()

        for line in lines {
            if line.contains("课程名称") && line.contains("学分") { continue }
            var tokens = line
                .replacingOccurrences(of: #"[\t,，|]+|\s{2,}"#, with: "\t", options: .regularExpression)
                .split(separator: "\t")
                .map { String($0).trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
            if tokens.count < 2 {
                tokens = line.split(whereSeparator: \.isWhitespace).map(String.init)
            }
            guard tokens.count >= 2 else { continue }

            let nameOpt = tokens.first { tok in
                tok.unicodeScalars.contains { $0.value >= 0x4E00 && $0.value <= 0x9FFF }
                    && !excludedNameTokens.contains(tok)
                    && !tok.hasSuffix("学期")
            } ?? tokens.first { tok in tok.count >= 2 && tok.contains(where: \.isLetter) }
            guard let name = nameOpt else { continue }

            let afterName: [String]
            if let idx = tokens.firstIndex(of: name), idx + 1 < tokens.count {
                afterName = Array(tokens[(idx + 1)...])
            } else {
                afterName = tokens.filter { $0 != name }
            }

            let hasElectiveNoGpaTag = matches(electiveNoGpaRegex, in: line)
            var hasExplicitNoGpaMarker = false
            var trailingZeroGpa = false
            var trailingPositiveGpa: Double? = nil
            var credit: Double? = nil
            var score: Int? = nil
            var sawExplicitZero = false

            for tok in afterName {
                if tok == "-" || tok == "--" || tok == "/" || tok == "无" || tok.contains("不计绩点") || tok.contains("无绩点") {
                    hasExplicitNoGpaMarker = true
                    continue
                }
                if let wordScore = textGradeToScore(tok), score == nil {
                    score = wordScore
                    continue
                }
                guard let num = Double(tok) else { continue }
                if credit == nil && (0.25...20.0).contains(num) {
                    credit = num
                } else if score == nil && (10.0...100.0).contains(num) {
                    score = Int(num)
                } else if score != nil && (0.0...5.0).contains(num) {
                    if num == 0.0 { trailingZeroGpa = true }
                    else if trailingPositiveGpa == nil { trailingPositiveGpa = num }
                } else if num == 0.0 {
                    sawExplicitZero = true
                }
            }
            if score == nil && sawExplicitZero { score = 0 }

            if let finalScore = score {
                let countInGpa: Bool
                if trailingPositiveGpa != nil { countInGpa = true }
                else if hasExplicitNoGpaMarker { countInGpa = false }
                else if trailingZeroGpa && finalScore >= 60 { countInGpa = false }
                else if hasElectiveNoGpaTag { countInGpa = false }
                else { countInGpa = true }

                let finalCredit = min(20.0, max(0.25, credit ?? 2.0))
                let clampedScore = min(100, max(0, finalScore))
                let key = "\(name)|\(finalCredit)|\(clampedScore)"
                if !seen.contains(key) {
                    seen.insert(key)
                    out.append(GpaCourse(
                        id: UUID().uuidString,
                        name: name,
                        credit: finalCredit,
                        score: clampedScore,
                        isLocked: true,
                        countInGpa: countInGpa,
                        officialGradePoint: countInGpa ? trailingPositiveGpa : nil
                    ))
                }
            }
        }
        return out
    }

    private static func parseEamsHtmlSource(_ html: String) -> [CourseItem] {
        let activityRegex = try? NSRegularExpression(pattern: #"new\s+TaskActivity\((.*)\)"#)
        let indexRegex = try? NSRegularExpression(pattern: #"(\d+)\s*\*\s*unitCount\s*\+\s*(\d+)"#)
        let quoteRegex = try? NSRegularExpression(pattern: #"["']([^"']*)["']"#)
        let lines = html.components(separatedBy: CharacterSet(charactersIn: "\n;"))

        struct Acc {
            let name: String
            let location: String
            let teacher: String
            let day: Int
            var startP: Int
            var endP: Int
            let startW: Int
            let endW: Int
            let activeWeeks: [Int]
        }

        var curName = ""
        var curLoc = ""
        var curTeacher = ""
        var curStartW = 1
        var curEndW = 18
        var curActiveWeeks: [Int] = []
        var order: [String] = []
        var map: [String: Acc] = [:]

        for rawLine in lines {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            let nsLine = line as NSString
            let fullRange = NSRange(location: 0, length: nsLine.length)
            if let act = activityRegex?.firstMatch(in: line, range: fullRange) {
                let inner = nsLine.substring(with: act.range(at: 1))
                let nsInner = inner as NSString
                let args = (quoteRegex?.matches(in: inner, range: NSRange(location: 0, length: nsInner.length)) ?? [])
                    .map { nsInner.substring(with: $0.range(at: 1)).trimmingCharacters(in: .whitespaces) }
                curTeacher = args.count > 1 ? args[1] : ""
                curName = (args.count > 3 ? args[3] : "").replacingOccurrences(of: #"\([^)]*\)$"#, with: "", options: .regularExpression).trimmingCharacters(in: .whitespaces)
                let rawLoc = args.count > 5 ? args[5] : ""
                curLoc = rawLoc.isEmpty ? "主校区教学楼" : rawLoc
                let bits = args.count > 6 ? args[6] : ""
                curActiveWeeks = bits.enumerated().compactMap { i, ch in (1...25).contains(i) && ch == "1" ? i : nil }
                curStartW = curActiveWeeks.min() ?? 1
                curEndW = min(25, curActiveWeeks.max() ?? 18)
            } else if !curName.isEmpty && line.contains("unitCount"),
                      let idxM = indexRegex?.firstMatch(in: line, range: fullRange) {
                let day = (Int(nsLine.substring(with: idxM.range(at: 1))) ?? 0) + 1
                let period = (Int(nsLine.substring(with: idxM.range(at: 2))) ?? 0) + 1
                let key = "\(curName)|\(curLoc)|\(day)|\(curActiveWeeks.map(String.init).joined(separator: ","))"
                if var existing = map[key] {
                    existing.startP = min(existing.startP, period)
                    existing.endP = max(existing.endP, period)
                    map[key] = existing
                } else {
                    order.append(key)
                    map[key] = Acc(name: curName, location: curLoc, teacher: curTeacher, day: day, startP: period, endP: period, startW: curStartW, endW: curEndW, activeWeeks: curActiveWeeks)
                }
            }
        }

        return order.enumerated().compactMap { idx, key in
            guard let a = map[key] else { return nil }
            let sp = min(10, max(1, a.startP))
            return CourseItem(
                id: UUID().uuidString,
                name: a.name,
                location: a.location,
                teacher: a.teacher,
                dayOfWeek: min(7, max(1, a.day)),
                startPeriod: sp,
                endPeriod: min(10, max(sp, a.endP)),
                startWeek: min(25, max(1, a.startW)),
                endWeek: min(25, max(min(25, max(1, a.startW)), a.endW)),
                weeksLabel: ZzuScheduleMeta.formatActiveWeeksLabel(a.activeWeeks),
                activeWeeks: a.activeWeeks,
                credit: 3.0,
                colorIndex: idx % 6
            )
        }
    }

    private static func stripHtmlTableToLines(_ html: String) -> String {
        html
            .replacingOccurrences(of: #"</(td|th)>"#, with: "\t", options: [.regularExpression, .caseInsensitive])
            .replacingOccurrences(of: #"</tr>"#, with: "\n", options: [.regularExpression, .caseInsensitive])
            .replacingOccurrences(of: #"<[^>]+>"#, with: " ", options: .regularExpression)
            .replacingOccurrences(of: "&nbsp;", with: " ")
    }

    private static func textGradeToScore(_ text: String) -> Int? {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return nil }
        let upper = t.uppercased()
        if t.contains("不及格") || t.contains("不合格") || t.contains("不通过") || t.contains("缺考") || t.contains("作弊") || upper == "E" || upper == "F" {
            return 0
        }
        if t == "优" || t.contains("优秀") || upper == "A" || upper == "A+" || upper == "A-" { return 95 }
        if t == "良" || t.contains("良好") || upper == "B" || upper == "B+" || upper == "B-" { return 85 }
        if t.contains("通过") || upper == "P" || upper == "PASS" || upper == "PASSED" { return 80 }
        if t == "中" || t.contains("中等") || upper == "C" || upper == "C+" || upper == "C-" { return 75 }
        if t.contains("及格") || t.contains("合格") || upper == "D" { return 65 }
        return nil
    }

    private static func chineseDayToInt(_ c: Character) -> Int? {
        switch c {
        case "一", "1": return 1
        case "二", "2": return 2
        case "三", "3": return 3
        case "四", "4": return 4
        case "五", "5": return 5
        case "六", "6": return 6
        case "日", "天", "7": return 7
        default: return nil
        }
    }

    private static func matches(_ regex: NSRegularExpression?, in text: String) -> Bool {
        guard let regex else { return false }
        return regex.firstMatch(in: text, range: NSRange(location: 0, length: (text as NSString).length)) != nil
    }

    private static func fullMatches(_ regex: NSRegularExpression?, in text: String) -> Bool {
        guard let regex else { return false }
        let len = (text as NSString).length
        guard let m = regex.firstMatch(in: text, range: NSRange(location: 0, length: len)) else { return false }
        return m.range.location == 0 && m.range.length == len
    }
}
