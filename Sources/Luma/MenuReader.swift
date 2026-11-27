import AppKit
import ApplicationServices
import LumaCore

final class MenuReader {
    private var elementsByPID: [pid_t: [String: AXUIElement]] = [:]
    private var lastRead: [pid_t: Date] = [:]
    private func attribute<T>(_ element: AXUIElement, _ name: String) -> T? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else { return nil }
        return value as? T
    }
    func read(pid: pid_t, bundle: String, shouldContinue: () -> Bool = { true }, onBatch: ([Command]) -> Void = { _ in }) -> [Command]? {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.2)
        guard let menu: AXUIElement = attribute(app, kAXMenuBarAttribute) else { return [] }
        if elementsByPID.count >= 8 && elementsByPID[pid] == nil, let oldest = lastRead.min(by: { $0.value < $1.value })?.key {
            elementsByPID.removeValue(forKey: oldest); lastRead.removeValue(forKey: oldest)
        }
        lastRead[pid] = Date()
        if elementsByPID[pid] == nil { elementsByPID[pid] = [:] }
        var discovered: [String: AXUIElement] = [:]
        struct Node { let element: AXUIElement; let path: [String]; let indices: [Int]; let depth: Int }
        var queue = [Node(element: menu, path: [], indices: [], depth: 0)]
        var cursor = 0
        var result: [Command] = []
        let deadline = Date().addingTimeInterval(5)
        var lastBatch = Date()
        // Breadth-first traversal reaches File/Edit/View actions before deep history trees.
        while cursor < queue.count && result.count < 5000 && Date() < deadline {
            guard shouldContinue() else { return nil }
            let node = queue[cursor]; cursor += 1
            guard node.depth < 12 else { continue }
            let element = node.element
            let title: String = attribute(element, kAXTitleAttribute) ?? ""
            let role: String = attribute(element, kAXRoleAttribute) ?? ""
            let children: [AXUIElement] = attribute(element, kAXChildrenAttribute) ?? []
            if role == kAXMenuItemRole && !title.isEmpty && children.isEmpty {
                let id = bundle + ":" + (node.path + [title]).joined(separator: "/") + ":" + node.indices.map(String.init).joined(separator: ".")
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
                elementsByPID[pid]?[id] = element
                discovered[id] = element
                result.append(Command(id: id, title: title, path: node.path.joined(separator: " › "), shortcut: shortcut, enabled: enabled))
                if result.count >= 16 && Date().timeIntervalSince(lastBatch) >= 0.08 {
                    onBatch(result); lastBatch = Date()
                }
            }
            let nextPath = title.isEmpty ? node.path : node.path + [title]
            for (index, child) in children.enumerated() {
                queue.append(Node(element: child, path: nextPath, indices: node.indices + [index], depth: node.depth + 1))
            }
        }
        guard shouldContinue() else { return nil }
        elementsByPID[pid] = discovered
        return result
    }
    func perform(pid: pid_t, command: Command) -> Bool {
        guard let element = elementsByPID[pid]?[command.id],
              attribute(element, kAXTitleAttribute) as String? == command.title,
              attribute(element, kAXEnabledAttribute) as Bool? != false else { return false }
        return AXUIElementPerformAction(element, kAXPressAction as CFString) == .success
    }
}
