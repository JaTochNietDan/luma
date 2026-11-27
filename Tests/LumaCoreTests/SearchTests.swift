import XCTest
@testable import LumaCore

final class SearchTests: XCTestCase {
    func testExactBeatsFuzzyAndPath() {
        let commands = [Command(id: "1", title: "Copy", path: "Edit"), Command(id: "2", title: "Copy Style", path: "Format"), Command(id: "3", title: "Other", path: "Copy")]
        let results = SearchEngine().search("copy", commands: commands, semantic: false)
        XCTAssertEqual(results.map(\.id), ["1", "2", "3"])
    }
    func testFuzzyAndDiacritics() {
        let engine = SearchEngine()
        XCTAssertEqual(engine.search("svs", commands: [Command(id: "1", title: "Save As…", path: "File")], semantic: false).first?.id, "1")
        XCTAssertEqual(engine.search("resume", commands: [Command(id: "2", title: "Résumé", path: "File")], semantic: false).first?.id, "2")
    }
    func testFavoritesAndEmptyQuery() {
        let commands = [Command(id: "1", title: "Alpha", path: "File"), Command(id: "2", title: "Zulu", path: "File")]
        XCTAssertEqual(SearchEngine().search("  ", commands: commands, favorites: ["2"]).first?.id, "2")
    }
    func testSemanticRetrievalUsesRealVectors() throws {
        let engine = SearchEngine()
        let embeddings = EmbeddingProvider(cacheDirectory: nil)
        guard embeddings.available else { throw XCTSkip("English sentence embeddings unavailable") }
        let commands = [Command(id: "save", title: "Save Document", path: "File"), Command(id: "zoom", title: "Zoom In", path: "View"), Command(id: "print", title: "Print", path: "File")]
        engine.index(commands)
        engine.updateVectors(commands.map { ($0.id, embeddings.commandVector($0)) })
        let results = engine.search("store my document", commands: commands, queryVector: embeddings.queryVector("store my document"))
        XCTAssertTrue(results.contains { $0.id == "save" && $0.semantic })
        XCTAssertEqual(results.first?.id, "save")
    }
}
