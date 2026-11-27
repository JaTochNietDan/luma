import XCTest
import Combine
import AppKit
import LumaCore
@testable import Luma

final class ResponsivenessTests: XCTestCase {
    private var subscriptions: Set<AnyCancellable> = []

    @MainActor
    func testFiveThousandItemsSearchWhileEmbeddingModelIsStalled() async {
        let commands = [Command(id: "new-tab", title: "New Tab", path: "File", shortcut: "⌘T")] + (0..<4999).map { Command(id: "history-\($0)", title: "History article \($0)", path: "History › Earlier") }
        let embeddingStarted = expectation(description: "Embedding model started on its separate queue")
        let model = PaletteModel(commandSource: { _ in commands }, embeddingFactory: {
            embeddingStarted.fulfill()
            Thread.sleep(forTimeInterval: 2) // Deliberately blocked NLP; text must not wait for it.
            return EmbeddingProvider(cacheDirectory: nil)
        })
        model.demo = true; model.semantic = true
        defer { model.suspendBackgroundWork() }
        let loaded = expectation(description: "5,000 commands searchable before NLP is ready")
        model.$results.filter { !$0.isEmpty }.prefix(1).sink { _ in loaded.fulfill() }.store(in: &subscriptions)
        let start = Date()
        model.load(NSRunningApplication.current)
        await fulfillment(of: [loaded, embeddingStarted], timeout: 1)
        XCTAssertLessThan(Date().timeIntervalSince(start), 1)
        let found = expectation(description: "New Tab text result")
        model.$results.filter { $0.first?.id == "new-tab" }.prefix(1).sink { _ in found.fulfill() }.store(in: &subscriptions)
        let typed = Date()
        model.query = "new tab"
        await fulfillment(of: [found], timeout: 0.5)
        print("5,000-item text response, with NLP stalled: \(Date().timeIntervalSince(typed) * 1000) ms")
        XCTAssertEqual(model.results.first?.id, "new-tab")
        XCTAssertFalse(model.results.first?.semantic ?? true)
    }

    @MainActor
    func testWarmOpenUsesMenuCacheWithoutAnotherScan() async {
        var scans = 0
        let model = PaletteModel(commandSource: { _ in scans += 1; return PaletteModel.samples })
        model.demo = true; model.semantic = false
        defer { model.suspendBackgroundWork() }
        let loaded = expectation(description: "Initial menu load")
        model.$results.filter { !$0.isEmpty }.prefix(1).sink { _ in loaded.fulfill() }.store(in: &subscriptions)
        model.load(NSRunningApplication.current)
        await fulfillment(of: [loaded], timeout: 2)
        model.load(NSRunningApplication.current)
        XCTAssertEqual(scans, 1)
        XCTAssertFalse(model.results.isEmpty, "Cached rows must be visible synchronously on reopen")
    }

    @MainActor
    func testRefreshNeverPublishesEmptyRows() async {
        let model = PaletteModel(commandSource: { _ in PaletteModel.samples })
        model.demo = true; model.semantic = false
        defer { model.suspendBackgroundWork() }
        let loaded = expectation(description: "Initial rows")
        model.$results.filter { !$0.isEmpty }.prefix(1).sink { _ in loaded.fulfill() }.store(in: &subscriptions)
        model.load(NSRunningApplication.current)
        await fulfillment(of: [loaded], timeout: 2)
        var emptyUpdates = 0
        let observer = model.$results.sink { if $0.isEmpty { emptyUpdates += 1 } }
        model.load(NSRunningApplication.current, forceRefresh: true)
        XCTAssertFalse(model.results.isEmpty)
        let settled = expectation(description: "Refresh settles")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { settled.fulfill() }
        await fulfillment(of: [settled], timeout: 2)
        XCTAssertEqual(emptyUpdates, 0, "Refresh must not remove and recreate the visible list")
        withExtendedLifetime(observer) {}
    }
}
