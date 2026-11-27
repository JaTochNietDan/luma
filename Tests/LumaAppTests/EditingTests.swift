import XCTest
import AppKit
@testable import Luma

final class EditingTests: XCTestCase {
    @MainActor
    func testCommandASelectsAllInNativeEditor() {
        _ = NSApplication.shared
        let panel = PalettePanel(contentRect: NSRect(x: 0, y: 0, width: 300, height: 60), styleMask: [.borderless], backing: .buffered, defer: false)
        let editor = NSTextView(frame: panel.contentView!.bounds)
        editor.string = "About TextEdit"
        panel.contentView = editor
        XCTAssertTrue(panel.makeFirstResponder(editor))
        let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .command, timestamp: 0, windowNumber: panel.windowNumber, context: nil, characters: "a", charactersIgnoringModifiers: "a", isARepeat: false, keyCode: 0)!
        XCTAssertTrue(panel.performKeyEquivalent(with: event))
        XCTAssertEqual(editor.selectedRange(), NSRange(location: 0, length: 14))
    }
}
