import XCTest
@testable import UsageClaude

final class RateLimitFileServiceTests: XCTestCase {

    func testParseValidJSON() throws {
        let json = """
        {
          "current_session": {
            "used_percentage": 42,
            "resets_at": "in 2h 30m",
            "resets_at_epoch": 1711310400
          },
          "all_models": {
            "used_percentage": 25,
            "resets_at": "Wed 3:00 PM",
            "resets_at_epoch": 1711540800
          },
          "sonnet_only": {
            "used_percentage": 14,
            "resets_at": "Wed 3:00 PM",
            "resets_at_epoch": 1711540800
          },
          "updated_at": 1711296541
        }
        """.data(using: .utf8)!
        let data = try RateLimitFileService.parse(data: json)
        XCTAssertEqual(data.currentSession.usedPercentage, 42)
        XCTAssertEqual(data.allModels.usedPercentage, 25)
        XCTAssertEqual(data.sonnetOnly.usedPercentage, 14)
        XCTAssertEqual(data.currentSession.resetsAt, "in 2h 30m")
    }

    func testParseInvalidJSON() {
        let json = "not json".data(using: .utf8)!
        XCTAssertThrowsError(try RateLimitFileService.parse(data: json))
    }

    func testParseLegacyFormat_NoSonnet() throws {
        let json = """
        {
          "current_session": {
            "used_percentage": 19,
            "resets_at": "in 3h 52m"
          },
          "all_models": {
            "used_percentage": 23,
            "resets_at": "Wed 3:00 PM"
          }
        }
        """.data(using: .utf8)!
        let data = try RateLimitFileService.parse(data: json)
        XCTAssertEqual(data.currentSession.usedPercentage, 19)
        XCTAssertEqual(data.allModels.usedPercentage, 23)
        XCTAssertEqual(data.sonnetOnly.usedPercentage, 23)
    }
}
