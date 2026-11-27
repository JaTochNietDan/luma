import XCTest
import Combine
import AppKit
import LumaCore
@testable import Luma

final class SubmissionTests: XCTestCase {
    private var subscriptions: Set<AnyCancellable> = []

    @MainActor
    func testTextFieldCommitDoesNotClearSelection() {
        let model = PaletteModel()
        let result = SearchEngine().search("", commands: PaletteModel.samples)
        model.results = result
        model.selection = 2
        // SwiftUI writes the same binding value when committing with Return.
        model.query = ""
        XCTAssertEqual(model.results.map(\.id), result.map(\.id))
        XCTAssertEqual(model.selection, 2)
        XCTAssertFalse(model.isSearching)
    }

    @MainActor
    func testSearchKeepsRowsVisibleWhilePending() async {
        let model = PaletteModel(); model.demo = true
        let loaded = expectation(description: "Demo commands loaded")
        model.$results.filter { !$0.isEmpty }.prefix(1).sink { _ in loaded.fulfill() }.store(in: &subscriptions)
        model.load(NSRunningApplication.current)
        await fulfillment(of: [loaded], timeout: 10)
        model.query = "copy"
        XCTAssertTrue(model.isSearching)
        XCTAssertFalse(model.results.isEmpty)
    }

    @MainActor
    func testReturnDuringPendingSearchExecutesCurrentResult() async {
        let model = PaletteModel(); model.demo = true
        let loaded = expectation(description: "Demo commands loaded")
        model.$results.filter { !$0.isEmpty }.prefix(1).sink { _ in loaded.fulfill() }.store(in: &subscriptions)
        model.load(NSRunningApplication.current)
        await fulfillment(of: [loaded], timeout: 10)
        let submitted = expectation(description: "Current result submitted")
        model.$message.compactMap { $0 }.filter { $0.contains("Preview only") }.prefix(1).sink { _ in submitted.fulfill() }.store(in: &subscriptions)
        model.query = "copy"
        model.execute()
        await fulfillment(of: [submitted], timeout: 10)
        XCTAssertEqual(model.results.first?.command.title, "Copy")
    }

    @MainActor
    func testDisabledCommandCannotExecute() {
        let model = PaletteModel(); model.demo = true
        model.execute(Command(id: "disabled", title: "Unavailable", path: "File", enabled: false))
        XCTAssertNil(model.message)
    }
}
