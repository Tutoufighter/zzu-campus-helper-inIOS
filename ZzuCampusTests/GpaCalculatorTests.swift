import XCTest
@testable import ZzuCampus

final class GpaCalculatorTests: XCTestCase {
    func testZzu2024StepThresholds() {
        XCTAssertEqual(GpaCalculator.scoreToPoint(95, mode: .zzu4Step), 4.0)
        XCTAssertEqual(GpaCalculator.scoreToPoint(90, mode: .zzu4Step), 4.0)
        XCTAssertEqual(GpaCalculator.scoreToPoint(85, mode: .zzu4Step), 3.7)
        XCTAssertEqual(GpaCalculator.scoreToPoint(80, mode: .zzu4Step), 3.2)
        XCTAssertEqual(GpaCalculator.scoreToPoint(75, mode: .zzu4Step), 2.7)
        XCTAssertEqual(GpaCalculator.scoreToPoint(70, mode: .zzu4Step), 2.2)
        XCTAssertEqual(GpaCalculator.scoreToPoint(65, mode: .zzu4Step), 1.7)
        XCTAssertEqual(GpaCalculator.scoreToPoint(60, mode: .zzu4Step), 1.2)
        XCTAssertEqual(GpaCalculator.scoreToPoint(59, mode: .zzu4Step), 0.0)
    }

    func testElectiveExcludedFromGpa() {
        let courses = [
            GpaCourse(id: "1", name: "高等数学", credit: 4.0, score: 90, isLocked: true, countInGpa: true),
            GpaCourse(id: "2", name: "音乐鉴赏(公选)", credit: 2.0, score: 65, isLocked: true, countInGpa: false),
        ]
        let summary = GpaCalculator.summarize(courses: courses, mode: .zzu4Step, priorCredits: 0, priorGpa: 0)
        XCTAssertEqual(summary.semesterGpa, 4.0)
        XCTAssertEqual(summary.gpaCredits, 4.0)
        XCTAssertEqual(summary.semesterCredits, 6.0)
        XCTAssertEqual(summary.excludedCourseCount, 1)
    }

    func testNextBracketHint() {
        XCTAssertEqual(GpaCalculator.nextZzuBracketHint(score: 88, mode: .zzu4Step), "再提 2 分冲到 4.0 档！")
        XCTAssertNil(GpaCalculator.nextZzuBracketHint(score: 90, mode: .zzu4Step))
    }
}
