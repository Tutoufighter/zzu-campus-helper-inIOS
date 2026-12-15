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
}
