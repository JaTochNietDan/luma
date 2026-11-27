import AppKit
import SwiftUI
import ApplicationServices
import LumaCore

final class WorkToken {
    private let lock = NSLock()
    private var cancelled = false
    var isCancelled: Bool { lock.lock(); defer { lock.unlock() }; return cancelled }
    func cancel() { lock.lock(); cancelled = true; lock.unlock() }
}

private final class MenuSnapshot {
    let commands: [Command]
    let engine = SearchEngine() // Accessed only on the search queue.
    let created = Date()
    var embeddingComplete = false // Main thread only.
    var defaultResults: [SearchResult] = [] // Main thread only; instant cached reopen.
    init(_ commands: [Command]) { self.commands = commands }
}

final class PaletteModel: ObservableObject {
    @Published var query = "" {
        didSet {
            guard query != oldValue, !replacingContext else { return }
            executeAfterSearch = false; search()
        }
    }
    @Published var results: [SearchResult] = []
    @Published var selection = 0
    @Published var loading = false
    @Published var isSearching = false
    @Published var isRefining = false
    @Published var semanticIndexing = false
    @Published var commandCount = 0
    @Published var trusted = AXIsProcessTrusted()
    @Published var appName = "Your Mac"
    @Published var appIcon: NSImage?
    @Published var message: String?
    @Published var semanticAvailable = false
    @Published var focusRevision = 0
    @Published var favoritesOnly = false { didSet { search() } }
    @Published var semantic = UserDefaults.standard.object(forKey: "semantic") as? Bool ?? true {
        didSet {
            UserDefaults.standard.set(semantic, forKey: "semantic")
            if let snapshot, semantic { startIndexing(snapshot) }
            else { indexingToken?.cancel(); semanticIndexing = false }
            search()
        }
    }
    @Published var favorites = Set(UserDefaults.standard.stringArray(forKey: "favorites") ?? [])
    private var recents = UserDefaults.standard.stringArray(forKey: "recents") ?? []
    private let worker = DispatchQueue(label: "luma.search", qos: .userInteractive)
    private let menuWorker = DispatchQueue(label: "luma.menus", qos: .userInitiated)
    private let vectorWorker = DispatchQueue(label: "luma.embeddings", qos: .utility)
    private let reader = MenuReader() // Menu queue only.
    private let commandSource: ((NSRunningApplication) -> [Command])?
    private let embeddingFactory: () -> EmbeddingProvider
    private var embedder: EmbeddingProvider? // Vector queue only.
    private var snapshot: MenuSnapshot?
    private var menus: [pid_t: MenuSnapshot] = [:]
    private var generation = 0
    private var searchGeneration = 0
    private var pendingSearch: DispatchWorkItem?
    private var pendingRefinement: DispatchWorkItem?
    private var menuToken: WorkToken?
    private var indexingToken: WorkToken?
    private var executeAfterSearch = false
    private var replacingContext = false
    var target: NSRunningApplication?
    var dismiss: (() -> Void)?
    var canExecute: () -> Bool = { true }
    var demo = false

    init(commandSource: ((NSRunningApplication) -> [Command])? = nil, embeddingFactory: @escaping () -> EmbeddingProvider = { EmbeddingProvider() }) {
        self.commandSource = commandSource; self.embeddingFactory = embeddingFactory
    }

    func load(_ app: NSRunningApplication?, forceRefresh: Bool = false) {
        let preserveRows = forceRefresh && target?.processIdentifier == app?.processIdentifier
        generation += 1; let current = generation
        suspendBackgroundWork(); searchGeneration += 1; pendingSearch?.cancel()
        focusRevision += 1; trusted = AXIsProcessTrusted(); target = app
        appName = demo ? "Preview workspace" : app?.localizedName ?? "Your Mac"; appIcon = app?.icon
        replacingContext = true
        if !forceRefresh { query = "" }
        replacingContext = false
        snapshot = nil
        if !preserveRows { results = []; commandCount = 0 }
        message = nil; loading = false; isSearching = false
        guard trusted || demo else { return }
        guard let app else { message = "Switch to an app, then press your Luma shortcut."; return }
        let pid = app.processIdentifier
        if let cached = menus[pid] {
            display(cached, indexVectors: true)
            if !forceRefresh && Date().timeIntervalSince(cached.created) < 30 { return }
        }
        loading = results.isEmpty && snapshot == nil
        let token = WorkToken(); menuToken = token
        menuWorker.async {
            let commands = self.commandSource?(app) ?? (self.demo ? Self.samples : self.reader.read(pid: pid, bundle: app.bundleIdentifier ?? String(pid), shouldContinue: { !token.isCancelled }, onBatch: { partial in
                DispatchQueue.main.async {
                    // Show an early usable menu once, then replace it with the finished scan.
                    // Re-sorting every AX batch makes large menus jump while the user types.
                    guard current == self.generation, !token.isCancelled, self.snapshot == nil else { return }
                    self.display(MenuSnapshot(partial), indexVectors: false)
                }
            }))
            guard let commands, !token.isCancelled else { return }
            DispatchQueue.main.async {
                guard current == self.generation, !token.isCancelled else { return }
                let snapshot = MenuSnapshot(commands)
                self.menus[pid] = snapshot
                if self.menus.count > 6, let oldest = self.menus.filter({ $0.key != pid }).min(by: { $0.value.created < $1.value.created })?.key { self.menus.removeValue(forKey: oldest) }
                self.display(snapshot, indexVectors: true)
                if commands.isEmpty { self.message = "This app hasn’t exposed any menu commands. Try another app or refresh." }
            }
        }
    }

    private func display(_ snapshot: MenuSnapshot, indexVectors: Bool) {
        self.snapshot = snapshot; commandCount = snapshot.commands.count; loading = false
        if query.isEmpty && !favoritesOnly && !snapshot.defaultResults.isEmpty { results = snapshot.defaultResults }
        search(resetSelection: false)
        if indexVectors && semantic { startIndexing(snapshot) }
    }

    func search(resetSelection: Bool = true) {
        searchGeneration += 1; let revision = searchGeneration
        pendingSearch?.cancel(); pendingRefinement?.cancel()
        guard let snapshot else { isSearching = false; isRefining = false; return }
        isSearching = true
        isRefining = semantic && query.trimmingCharacters(in: .whitespacesAndNewlines).count > 2
        let query = query, favorites = favorites, recents = recents, only = favoritesOnly
        let work = DispatchWorkItem {
            let hits = snapshot.engine.search(query, commands: snapshot.commands, favorites: favorites, recents: recents, semantic: false, limit: 200).filter { !only || favorites.contains($0.id) }
            DispatchQueue.main.async {
                guard revision == self.searchGeneration else { return }
                if query.isEmpty && !only { snapshot.defaultResults = hits }
                self.apply(hits, resetSelection: resetSelection); self.isSearching = false
                self.submitIfReady()
            }
        }
        pendingSearch = work
        worker.async(execute: work) // No debounce, embeddings, or AX calls ahead of text search.
        if isRefining { refine(snapshot, query: query, revision: revision) }
    }

    private func apply(_ hits: [SearchResult], resetSelection: Bool) {
        let selectedID = results.indices.contains(selection) ? results[selection].id : nil
        results = hits
        selection = !resetSelection ? selectedID.flatMap { id in hits.firstIndex { $0.id == id } } ?? 0 : 0
    }

    private func refine(_ snapshot: MenuSnapshot, query: String, revision: Int) {
        let favorites = favorites, recents = recents, only = favoritesOnly
        let work = DispatchWorkItem {
            let provider = self.provider()
            let vector = provider.queryVector(query)
            let available = provider.available
            self.worker.async {
                let hits = snapshot.engine.search(query, commands: snapshot.commands, favorites: favorites, recents: recents, queryVector: vector, limit: 200).filter { !only || favorites.contains($0.id) }
                DispatchQueue.main.async {
                    guard revision == self.searchGeneration, self.snapshot === snapshot else { return }
                    self.semanticAvailable = available; self.isRefining = false
                    self.apply(hits, resetSelection: false); self.submitIfReady()
                }
            }
        }
        pendingRefinement = work
        vectorWorker.asyncAfter(deadline: .now() + 0.08, execute: work)
    }

    private func provider() -> EmbeddingProvider {
        if let embedder { return embedder }
        let provider = embeddingFactory(); embedder = provider; return provider
    }

    private func startIndexing(_ snapshot: MenuSnapshot) {
        indexingToken?.cancel()
        guard !snapshot.embeddingComplete else { semanticIndexing = false; return }
        let token = WorkToken(); indexingToken = token; semanticIndexing = true
        // Short, actionable menu commands warm first; deep history items remain searchable immediately.
        let ordered = snapshot.commands.sorted {
            let a = (!$0.shortcut.isEmpty ? 0 : 100) + $0.path.filter { $0 == "›" }.count * 20 + min($0.title.count, 80)
            let b = (!$1.shortcut.isEmpty ? 0 : 100) + $1.path.filter { $0 == "›" }.count * 20 + min($1.title.count, 80)
            return a < b
        }
        indexBatch(snapshot, token: token, commands: ordered, offset: 0)
    }

    private func indexBatch(_ snapshot: MenuSnapshot, token: WorkToken, commands: [Command], offset: Int) {
        vectorWorker.async {
            guard !token.isCancelled else { self.embedder?.flush(); return }
            let provider = self.provider()
            guard provider.available else {
                DispatchQueue.main.async { if self.snapshot === snapshot { self.semanticIndexing = false; self.semanticAvailable = false } }
                return
            }
            let end = min(offset + 8, commands.count)
            var batch: [(String, [Float])] = []
            for command in commands[offset..<end] {
                guard !token.isCancelled else { provider.flush(); return }
                batch.append((command.id, provider.commandVector(command)))
            }
            self.worker.async {
                snapshot.engine.index(snapshot.commands)
                snapshot.engine.updateVectors(batch)
                DispatchQueue.main.async {
                    guard !token.isCancelled, self.snapshot === snapshot else { return }
                    self.semanticAvailable = true
                    if end == commands.count { snapshot.embeddingComplete = true; self.semanticIndexing = false }
                    if end == commands.count, self.semantic, self.query.count > 2 {
                        self.pendingRefinement?.cancel()
                        self.refine(snapshot, query: self.query, revision: self.searchGeneration)
                    }
                }
            }
            if end < commands.count { self.indexBatch(snapshot, token: token, commands: commands, offset: end) }
            else { provider.flush() }
        }
    }

    func suspendBackgroundWork() {
        cancelPendingExecution(); menuToken?.cancel(); indexingToken?.cancel(); pendingRefinement?.cancel()
        semanticIndexing = false; isRefining = false
        vectorWorker.async { self.embedder?.flush() }
    }
    func move(_ delta: Int) { selection = min(max(0, selection + delta), max(0, results.count - 1)) }
    func toggleFavorite(_ id: String) {
        if favorites.contains(id) { favorites.remove(id) } else { favorites.insert(id) }
        UserDefaults.standard.set(Array(favorites), forKey: "favorites"); search()
    }
    private func submitIfReady() {
        guard executeAfterSearch, !isSearching, !results.isEmpty || !isRefining else { return }
        executeAfterSearch = false
        if canExecute() { execute() }
    }
    func execute(_ command: Command? = nil) {
        if isSearching || (results.isEmpty && isRefining) {
            if command == nil { executeAfterSearch = true }
            return
        }
        guard let command = command ?? (results.indices.contains(selection) ? results[selection].command : nil), command.enabled else { return }
        if demo { message = "Preview only. Open Luma normally to run real menu commands."; return }
        guard let target, !target.isTerminated else { message = "That app has closed. Open the palette again."; return }
        suspendBackgroundWork(); dismiss?()
        target.activate(options: [.activateIgnoringOtherApps])
        menuWorker.asyncAfter(deadline: .now() + 0.15) {
            let success = self.reader.perform(pid: target.processIdentifier, command: command)
            DispatchQueue.main.async {
                if success {
                    self.recents.removeAll { $0 == command.id }; self.recents.insert(command.id, at: 0)
                    self.recents = Array(self.recents.prefix(30)); UserDefaults.standard.set(self.recents, forKey: "recents")
                } else {
                    NSApp.activate(ignoringOtherApps: true)
                    let alert = NSAlert(); alert.messageText = "This command is no longer available"
                    alert.informativeText = "The app’s menu may have changed. Refresh Luma’s commands and try again."; alert.runModal()
                }
            }
        }
    }
    func cancelPendingExecution() { executeAfterSearch = false }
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
