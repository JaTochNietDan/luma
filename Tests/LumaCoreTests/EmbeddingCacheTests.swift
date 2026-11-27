import XCTest
@testable import LumaCore

final class EmbeddingCacheTests: XCTestCase {
    func testVectorsSurviveProviderRestartWithoutRegeneration() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let first = EmbeddingProvider(cacheDirectory: directory)
        guard first.available else { throw XCTSkip("English embeddings unavailable") }
        let command = Command(id: "tab", title: "New Tab", path: "File")
        let expected = first.commandVector(command)
        XCTAssertFalse(expected.isEmpty)
        XCTAssertEqual(first.generatedCommandCount, 1)
        first.flush()
        let second = EmbeddingProvider(cacheDirectory: directory)
        XCTAssertEqual(second.commandVector(command), expected)
        XCTAssertEqual(second.generatedCommandCount, 0)
    }
}
