import XCTest
@testable import ZzuCampus

final class ImporterParserTests: XCTestCase {
    func testParseActiveWeeksMixed() {
        XCTAssertEqual(ZzuScheduleMeta.parseActiveWeeks("1~5(单),6~10(双)周"), [1, 3, 5, 6, 8, 10])
        XCTAssertEqual(ZzuScheduleMeta.parseActiveWeeks("1-3,5周"), [1, 2, 3, 5])
        XCTAssertEqual(ZzuScheduleMeta.formatActiveWeeksLabel([2, 4, 6, 8]), "2-8(双)周")
    }

    func testParseGradesDetectsFailAndElective() {
        let raw = """
        高等数学\t4.0\t92\t4.0
        大学英语\t2.0\t不及格\t0
        通识选修艺术\t1.5\t88\t-
        """
        let parsed = ZzuPortalImporter.parseGradesFromTextOrHtml(raw)
        XCTAssertEqual(parsed.count, 3)
        XCTAssertEqual(parsed[0].score, 92)
        XCTAssertTrue(parsed[0].countInGpa)
        XCTAssertEqual(parsed[1].score, 0)
        XCTAssertEqual(parsed[2].score, 88)
        XCTAssertFalse(parsed[2].countInGpa)
    }

    func testParseZzuFormattedBlock() {
        let block = """
        星期一
        数据结构与算法
        (1~16周)(1-2节)主校区 南1-301 王明
        """
        let courses = ZzuPortalImporter.parseZzuFormattedBlocks(block)
        XCTAssertEqual(courses.count, 1)
        XCTAssertEqual(courses[0].name, "数据结构与算法")
        XCTAssertEqual(courses[0].dayOfWeek, 1)
        XCTAssertEqual(courses[0].startPeriod, 1)
        XCTAssertEqual(courses[0].endPeriod, 2)
        XCTAssertEqual(courses[0].location, "南1-301")
        XCTAssertEqual(courses[0].teacher, "王明")
    }

    func testParseExtractedExamsJson() {
        let json = """
        {
          "source": "教务官方考试接口（高精度）",
          "items": [
            {
              "courseName": "概率论与数理统计",
              "title": "概率论与数理统计 期末考试",
              "dueDateIso": "2026-06-22",
              "timeRange": "08:30-10:30",
              "location": "南核心教学楼 2-204",
              "seatNo": "18",
              "examType": "期末考试"
            }
          ]
        }
        """
        let res = ZzuPortalImporter.parseExtractedExamsResult(json)
        XCTAssertEqual(res.exams.count, 1)
        XCTAssertEqual(res.exams[0].category, .exam)
        XCTAssertEqual(res.exams[0].courseName, "概率论与数理统计")
        XCTAssertEqual(res.exams[0].dueDateIso, "2026-06-22")
        XCTAssertTrue(res.exams[0].note.contains("08:30-10:30"))
        XCTAssertTrue(res.exams[0].note.contains("南核心教学楼 2-204"))
        XCTAssertTrue(res.exams[0].note.contains("18"))
    }

    func testParseExamsFromTextOrHtml() {
        let raw = """
        课程名称\t考试日期\t考试时间\t考试地点\t座号
        数据结构与算法\t2026-06-25\t14:30-16:30\t北核心教学楼 1-302\t27
        离散数学\t2026年6月28日\t08:30~10:30\t南核 1-408\t座号09
        """
        let parsed = ZzuPortalImporter.parseExamsFromTextOrHtml(raw)
        XCTAssertEqual(parsed.count, 2)
        XCTAssertEqual(parsed[0].courseName, "数据结构与算法")
        XCTAssertEqual(parsed[0].dueDateIso, "2026-06-25")
        XCTAssertTrue(parsed[0].note.contains("14:30-16:30"))
        XCTAssertTrue(parsed[0].note.contains("27"))
        XCTAssertEqual(parsed[1].courseName, "离散数学")
        XCTAssertEqual(parsed[1].dueDateIso, "2026-06-28")
        XCTAssertTrue(parsed[1].note.contains("09"))
    }

    func testParseZzuMultiLineExamCards() {
        let raw = """
        选择学期:
        2026-2027-1
        2027-01-05 09:00~11:00
        主校区 南1 南1_304
        大学物理A（II）
        期末
        未结束
        2027-01-06 14:30~16:30
        主校区 南2 南2_306
        大学英语（III）
        期末
        未结束
        2027-01-07 14:30~16:30
        主校区 南1 南1_304
        《毛泽东思想和中国特色社会主义理论体系概论》
        期末
        未结束
        2027-01-11 14:30~16:30
        主校区 南2 南2_205
        离散数学
        期末
        未结束
        查看已结束
        """
        let parsed = ZzuPortalImporter.parseExamsFromTextOrHtml(raw)
        XCTAssertEqual(parsed.count, 4)
        XCTAssertEqual(parsed[0].courseName, "大学物理A（II）")
        XCTAssertEqual(parsed[0].title, "大学物理A（II） 期末考试")
        XCTAssertEqual(parsed[0].dueDateIso, "2027-01-05")
        XCTAssertTrue(parsed[0].note.contains("09:00-11:00"))
        XCTAssertTrue(parsed[0].note.contains("主校区 南1 南1_304"))
        XCTAssertEqual(parsed[2].courseName, "《毛泽东思想和中国特色社会主义理论体系概论》")
        XCTAssertEqual(parsed[3].courseName, "离散数学")
    }

    func testCampusDataStateDecodesLegacyV4WithoutStudyFields() throws {
        let legacyJson = """
        {
          "schemaVersion": 4,
          "currentWeek": 12,
          "semesterStartDateIso": "2026-03-02",
          "selectedCampus": "MAIN",
          "themePalette": "ZZU_CRIMSON",
          "themeMode": "SYSTEM",
          "courses": [],
          "ddls": [],
          "gpaCourses": [],
          "gpaMode": "ZZU_4_STEP",
          "priorCredits": 40.0,
          "priorGpa": 3.5,
          "canteenSpots": [],
          "recentDraws": []
        }
        """
        let decoded = try JSONDecoder().decode(CampusDataState.self, from: Data(legacyJson.utf8))
        XCTAssertEqual(decoded.schemaVersion, 4)
        XCTAssertEqual(decoded.currentWeek, 12)
        XCTAssertTrue(decoded.studyTopics.isEmpty)
        XCTAssertTrue(decoded.recentStudyDraws.isEmpty)
    }
}
