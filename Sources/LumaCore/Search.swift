import Foundation
import NaturalLanguage
import CLumaRust

public struct Command: Identifiable, Hashable {
    public let id: String
    public let title: String
    public let path: String
    public let shortcut: String
    public let enabled: Bool
    public init(id: String, title: String, path: String, shortcut: String = "", enabled: Bool = true) {
        self.id = id; self.title = title; self.path = path; self.shortcut = shortcut; self.enabled = enabled
    }
}

public struct SearchResult: Identifiable {
    public var id: String { command.id }
    public let command: Command
    public let score: Double
    public let semantic: Bool
}

public final class SearchEngine {
    private let embedding = NLEmbedding.sentenceEmbedding(for: .english)
    private let handle = luma_create()!
    private var indexedCommands: [Command] = []
    private var vectorCache: [String: [Double]] = [:]
    public var semanticAvailable: Bool { embedding != nil }
    public init() {}
    deinit { luma_destroy(handle) }
    public func index(_ commands: [Command]) {
        indexedCommands = commands
        if vectorCache.count > 4000 { vectorCache.removeAll(keepingCapacity: true) }
        let payload: [[String: Any]] = commands.map { command in
            let text = command.title + ". " + command.path
            let vector = vectorCache[text] ?? embedding?.vector(for: text) ?? []
            vectorCache[text] = vector
            return ["id": command.id, "title": command.title, "path": command.path, "vector": vector]
        }
        guard let data = try? JSONSerialization.data(withJSONObject: payload), let json = String(data: data, encoding: .utf8) else { return }
        _ = json.withCString { luma_index(handle, $0) }
    }
    public func search(_ query: String, commands: [Command], favorites: Set<String> = [], recents: [String] = [], semantic: Bool = true) -> [SearchResult] {
        if commands != indexedCommands { index(commands) }
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let vector = semantic && trimmed.count > 2 ? embedding?.vector(for: trimmed) ?? [] : []
        let payload: [String: Any] = ["query": trimmed, "vector": vector, "favorites": Array(favorites), "recents": recents]
        guard let data = try? JSONSerialization.data(withJSONObject: payload), let json = String(data: data, encoding: .utf8),
              let output = json.withCString({ luma_search(handle, $0) }) else { return [] }
        defer { luma_string_free(output) }
        struct Hit: Decodable { let id: String; let score: Double; let semantic: Bool }
        guard let hits = try? JSONDecoder().decode([Hit].self, from: Data(String(cString: output).utf8)) else { return [] }
        let byID = Dictionary(commands.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return hits.compactMap { hit in byID[hit.id].map { SearchResult(command: $0, score: hit.score, semantic: hit.semantic) } }
    }
}
