import Foundation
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

/// Owned by the fast search queue. No embedding generation or disk I/O occurs here.
public final class SearchEngine {
    private let handle = luma_create()!
    private var indexedCommands: [Command] = []
    private var byID: [String: Command] = [:]
    public init() {}
    deinit { luma_destroy(handle) }
    public func index(_ commands: [Command]) {
        guard commands != indexedCommands else { return }
        indexedCommands = commands
        byID = Dictionary(commands.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        struct Entry: Encodable { let id: String; let title: String; let path: String }
        let payload = commands.map { Entry(id: $0.id, title: $0.title, path: $0.path) }
        guard let data = try? JSONEncoder().encode(payload), let json = String(data: data, encoding: .utf8) else { return }
        _ = json.withCString { luma_index(handle, $0) }
    }
    public func updateVectors(_ vectors: [(String, [Float])]) {
        for (id, vector) in vectors {
            id.withCString { key in
                vector.withUnsafeBufferPointer { buffer in
                    luma_set_vector(handle, key, buffer.baseAddress, buffer.count)
                }
            }
        }
    }
    public func search(_ query: String, commands: [Command], favorites: Set<String> = [], recents: [String] = [], semantic: Bool = true, queryVector: [Float] = [], limit: Int? = nil) -> [SearchResult] {
        index(commands)
        struct Query: Encodable {
            let query: String; let vector: [Float]; let favorites: Set<String>; let recents: [String]; let limit: Int?
        }
        let payload = Query(query: query.trimmingCharacters(in: .whitespacesAndNewlines), vector: semantic ? queryVector : [], favorites: favorites, recents: recents, limit: limit)
        guard let data = try? JSONEncoder().encode(payload), let json = String(data: data, encoding: .utf8),
              let output = json.withCString({ luma_search(handle, $0) }) else { return [] }
        defer { luma_string_free(output) }
        struct Hit: Decodable { let id: String; let score: Double; let semantic: Bool }
        guard let hits = try? JSONDecoder().decode([Hit].self, from: Data(String(cString: output).utf8)) else { return [] }
        return hits.compactMap { hit in byID[hit.id].map { SearchResult(command: $0, score: hit.score, semantic: hit.semantic) } }
    }
}
