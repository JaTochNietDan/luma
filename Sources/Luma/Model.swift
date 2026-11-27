import AppKit
import SwiftUI
import ApplicationServices
import LumaCore

final class PaletteModel: ObservableObject {
    @Published var query = "" { didSet { search() } }
    @Published var results: [SearchResult] = []
    @Published var selection = 0
    @Published var loading = false
    @Published var trusted = AXIsProcessTrusted()
    @Published var appName = "Your Mac"
    @Published var appIcon: NSImage?
    @Published var message: String?
    @Published var semanticAvailable = false
    @Published var focusRevision = 0
    @Published var favoritesOnly = false { didSet { search() } }
    @Published var semantic = UserDefaults.standard.object(forKey: "semantic") as? Bool ?? true {
        didSet { UserDefaults.standard.set(semantic, forKey: "semantic"); search() }
    }
    @Published var favorites = Set(UserDefaults.standard.stringArray(forKey: "favorites") ?? [])
    private var recents = UserDefaults.standard.stringArray(forKey: "recents") ?? []
    private let worker = DispatchQueue(label: "luma.search", qos: .userInitiated)
    private let reader = MenuReader()
    private var engine: SearchEngine?
    private var commands: [Command] = []
    private var generation = 0
    private var searchGeneration = 0
    private var pendingSearch: DispatchWorkItem?
    var target: NSRunningApplication?
    var dismiss: (() -> Void)?
    var demo = false

    func load(_ app: NSRunningApplication?) {
        generation += 1
        focusRevision += 1
        let current = generation
        trusted = AXIsProcessTrusted()
        target = app
        appName = demo ? "Preview workspace" : app?.localizedName ?? "Your Mac"
        appIcon = app?.icon
        commands = []; query = ""; results = []; message = nil; loading = false
        guard trusted || demo else { loading = false; return }
        guard let app else { message = "Switch to an app, then press your Luma shortcut."; return }
        loading = true
        worker.async {
            let commands = self.demo ? Self.samples : self.reader.read(pid: app.processIdentifier, bundle: app.bundleIdentifier ?? String(app.processIdentifier))
            if self.engine == nil { self.engine = SearchEngine() }
            self.engine?.index(commands)
            let available = self.engine?.semanticAvailable ?? false
            DispatchQueue.main.async {
                guard current == self.generation else { return }
                self.commands = commands; self.loading = false; self.semanticAvailable = available
                if commands.isEmpty { self.message = "This app hasn’t exposed any menu commands. Try another app or refresh." }
                self.search()
            }
        }
    }
    func search() {
        searchGeneration += 1
        let revision = searchGeneration
        pendingSearch?.cancel()
        results = []; selection = 0
        let query = query, commands = commands, favorites = favorites, recents = recents, semantic = semantic, only = favoritesOnly
        let work = DispatchWorkItem {
            let results = self.engine?.search(query, commands: commands, favorites: favorites, recents: recents, semantic: semantic).filter { !only || favorites.contains($0.id) } ?? []
            DispatchQueue.main.async {
                guard revision == self.searchGeneration else { return }
                self.results = results; self.selection = 0
            }
        }
        pendingSearch = work
        worker.asyncAfter(deadline: .now() + 0.04, execute: work)
    }
    func move(_ delta: Int) { selection = min(max(0, selection + delta), max(0, results.count - 1)) }
    func toggleFavorite(_ id: String) {
        if favorites.contains(id) { favorites.remove(id) } else { favorites.insert(id) }
        UserDefaults.standard.set(Array(favorites), forKey: "favorites"); search()
    }
    func execute(_ command: Command? = nil) {
        guard let command = command ?? (results.indices.contains(selection) ? results[selection].command : nil), command.enabled else { return }
        if demo { message = "Preview only. Open Luma normally to run real menu commands."; return }
        guard let target, !target.isTerminated else { message = "That app has closed. Open the palette again."; return }
        dismiss?()
        target.activate(options: [.activateIgnoringOtherApps])
        worker.asyncAfter(deadline: .now() + 0.15) {
            let success = self.reader.perform(command.id)
            DispatchQueue.main.async {
                if success {
                    self.recents.removeAll { $0 == command.id }; self.recents.insert(command.id, at: 0)
                    self.recents = Array(self.recents.prefix(30)); UserDefaults.standard.set(self.recents, forKey: "recents")
                } else {
                    let alert = NSAlert(); alert.messageText = "This command is no longer available"
                    alert.informativeText = "The app’s menu may have changed. Open Luma again to refresh its commands."; alert.runModal()
                }
            }
        }
    }
    func requestAccess() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }
    static let samples = [
        Command(id: "1", title: "Export as PDF…", path: "File › Export", shortcut: "⇧⌘E"),
        Command(id: "2", title: "Find in Document…", path: "Edit › Find", shortcut: "⌘F"),
        Command(id: "3", title: "New Window", path: "File", shortcut: "⌘N"),
        Command(id: "4", title: "Show Sidebar", path: "View", shortcut: "⌃⌘S"),
        Command(id: "5", title: "Save As…", path: "File", shortcut: "⇧⌘S"),
        Command(id: "6", title: "Enter Full Screen", path: "View", shortcut: "⌃⌘F"),
        Command(id: "7", title: "Copy", path: "Edit", shortcut: "⌘C"),
        Command(id: "8", title: "Undo", path: "Edit", shortcut: "⌘Z", enabled: false)
    ]
}
