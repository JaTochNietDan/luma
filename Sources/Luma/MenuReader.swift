import AppKit
import ApplicationServices
import LumaCore

final class MenuReader {
    private var elements: [String: AXUIElement] = [:]
    private func attribute<T>(_ element: AXUIElement, _ name: String) -> T? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else { return nil }
        return value as? T
    }
    func read(pid: pid_t, bundle: String) -> [Command] {
        elements = [:]
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.4)
        guard let menu: AXUIElement = attribute(app, kAXMenuBarAttribute) else { return [] }
        var result: [Command] = []
        let deadline = Date().addingTimeInterval(5)
        func visit(_ element: AXUIElement, path: [String], indices: [Int], depth: Int) {
            guard depth < 12, result.count < 2000, Date() < deadline else { return }
            let title: String = attribute(element, kAXTitleAttribute) ?? ""
            let role: String = attribute(element, kAXRoleAttribute) ?? ""
            let children: [AXUIElement] = attribute(element, kAXChildrenAttribute) ?? []
            if role == kAXMenuItemRole && !title.isEmpty && children.isEmpty {
                let id = bundle + ":" + (path + [title]).joined(separator: "/") + ":" + indices.map(String.init).joined(separator: ".")
                let enabled: Bool = attribute(element, kAXEnabledAttribute) ?? true
                let key: String = attribute(element, kAXMenuItemCmdCharAttribute) ?? ""
                let modifiers: Int = attribute(element, kAXMenuItemCmdModifiersAttribute) ?? 0
                var shortcut = ""
                if !key.isEmpty {
                    if modifiers & 4 != 0 { shortcut += "⌃" }
                    if modifiers & 2 != 0 { shortcut += "⌥" }
                    if modifiers & 1 != 0 { shortcut += "⇧" }
                    if modifiers & 8 == 0 { shortcut += "⌘" }
                    shortcut += key.uppercased()
                }
                elements[id] = element
                result.append(Command(id: id, title: title, path: path.joined(separator: " › "), shortcut: shortcut, enabled: enabled))
            }
            let nextPath = title.isEmpty ? path : path + [title]
            for (index, child) in children.enumerated() { visit(child, path: nextPath, indices: indices + [index], depth: depth + 1) }
        }
        visit(menu, path: [], indices: [], depth: 0)
        return result
    }
    func perform(_ id: String) -> Bool {
        guard let element = elements[id], attribute(element, kAXEnabledAttribute) as Bool? != false else { return false }
        return AXUIElementPerformAction(element, kAXPressAction as CFString) == .success
    }
}
