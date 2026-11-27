import Foundation
import NaturalLanguage
import CryptoKit

/// Owned by the utility embedding queue, never by the typing/search queue.
public final class EmbeddingProvider {
    private struct Entry { var vector: [Float]; var access: Int }
    private let embedding: NLEmbedding?
    private var cache: [String: Entry] = [:]
    private var queryCache: [String: [Float]] = [:]
    private var clock = 0
    private var dirty = false
    private let file: URL?
    public var available: Bool { embedding != nil }
    public private(set) var generatedCommandCount = 0

    public init(cacheDirectory: URL? = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?.appendingPathComponent("Luma/Embeddings")) {
        embedding = NLEmbedding.sentenceEmbedding(for: .english)
        if let embedding, let cacheDirectory {
            file = cacheDirectory.appendingPathComponent("english-\(embedding.revision)-\(embedding.dimension).plist")
        } else { file = nil }
        if let file, let data = try? Data(contentsOf: file), data.count < 40_000_000,
           let stored = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Data],
           stored.count <= 8192, let dimension = embedding?.dimension {
            for (key, bytes) in stored where bytes.count == dimension * MemoryLayout<Float>.size {
                let vector = bytes.withUnsafeBytes { raw in
                    stride(from: 0, to: raw.count, by: MemoryLayout<Float>.size).map { raw.loadUnaligned(fromByteOffset: $0, as: Float.self) }
                }
                if vector.allSatisfy(\.isFinite) { cache[key] = Entry(vector: vector, access: 0) }
            }
        }
    }

    public func commandVector(_ command: Command) -> [Float] {
        let text = command.title + ". " + command.path
        let key = Data(SHA256.hash(data: Data(text.utf8))).base64EncodedString()
        clock += 1
        if var cached = cache[key] {
            cached.access = clock; cache[key] = cached
            return cached.vector
        }
        guard let vector = embedding?.vector(for: text).map({ $0.map(Float.init) }) else { return [] }
        generatedCommandCount += 1
        if cache.count >= 8192 {
            for entry in cache.sorted(by: { $0.value.access < $1.value.access }).prefix(1024) { cache.removeValue(forKey: entry.key) }
        }
        cache[key] = Entry(vector: vector, access: clock); dirty = true
        return vector
    }

    public func queryVector(_ text: String) -> [Float] {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.count > 2 else { return [] }
        if let vector = queryCache[text] { return vector }
        let vector = embedding?.vector(for: text)?.map(Float.init) ?? []
        if queryCache.count >= 256 { queryCache.removeAll(keepingCapacity: true) }
        queryCache[text] = vector
        return vector
    }

    public func flush() {
        guard dirty, let file else { return }
        // Binary float32 values keyed by hashes: no menu labels or search queries on disk.
        let stored = cache.mapValues { entry in entry.vector.withUnsafeBufferPointer { Data(buffer: $0) } }
        guard let data = try? PropertyListSerialization.data(fromPropertyList: stored, format: .binary, options: 0) else { return }
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: file, options: .atomic)
            dirty = false
        } catch { /* Cache failures must never prevent search. */ }
    }
}
