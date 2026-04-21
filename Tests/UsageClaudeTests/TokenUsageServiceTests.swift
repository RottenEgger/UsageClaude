import XCTest
@testable import UsageClaude

final class TokenUsageServiceTests: XCTestCase {
    func testParseJSONLLine() throws {
        let line = """
        {"type":"assistant","message":{"model":"claude-opus-4-6","usage":{"input_tokens":100,"output_tokens":50,"cache_creation_input_tokens":200,"cache_read_input_tokens":300}},"timestamp":"2026-03-24T10:00:00.000Z"}
        """
        let entry = TokenUsageService.parseLine(line)
        XCTAssertNotNil(entry)
        XCTAssertEqual(entry?.model, "claude-opus-4-6")
        XCTAssertEqual(entry?.inputTokens, 100)
        XCTAssertEqual(entry?.outputTokens, 50)
        XCTAssertEqual(entry?.cacheCreationTokens, 200)
        XCTAssertEqual(entry?.cacheReadTokens, 300)
    }

    func testParseNonAssistantLine() {
        let line = """
        {"type":"user","message":{"content":"hello"},"timestamp":"2026-03-24T10:00:00.000Z"}
        """
        XCTAssertNil(TokenUsageService.parseLine(line))
    }

    func testAggregateTokens() {
        let entries: [TokenEntry] = [
            TokenEntry(model: "claude-opus-4-6", inputTokens: 1000, outputTokens: 500, cacheCreationTokens: 0, cacheReadTokens: 0, timestamp: Date()),
            TokenEntry(model: "claude-sonnet-4-6", inputTokens: 2000, outputTokens: 1000, cacheCreationTokens: 0, cacheReadTokens: 0, timestamp: Date()),
        ]
        let summary = TokenUsageService.aggregate(entries)
        XCTAssertEqual(summary.opusInputTokens, 1000)
        XCTAssertEqual(summary.opusOutputTokens, 500)
        XCTAssertEqual(summary.sonnetInputTokens, 2000)
        XCTAssertEqual(summary.sonnetOutputTokens, 1000)
    }
}
