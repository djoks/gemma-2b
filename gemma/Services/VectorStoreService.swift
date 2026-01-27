//
//  VectorStoreService.swift
//  gemma
//
//  This file implements an in-memory vector store with disk persistence
//  for similarity search. It provides cosine similarity and hybrid search
//  capabilities for the RAG pipeline.
//

import Foundation

// MARK: - VectorEntry

/// Represents a stored vector with its associated content and metadata.
///
/// This struct is persisted to disk as JSON for data durability.
struct VectorEntry: Codable {
    
    /// Unique identifier for this entry
    let id: String
    
    /// The embedding vector as an array of floats
    let vector: [Float]
    
    /// The original text content that was embedded
    let content: String
    
    /// Additional metadata like document ID and page number
    let metadata: [String: String]
}

// MARK: - VectorStoreService

/// In-memory vector store with cosine similarity search and disk persistence.
///
/// This service provides:
/// - Vector storage with associated content and metadata
/// - Cosine similarity search for semantic retrieval
/// - Hybrid search combining vector and keyword matching
/// - Automatic persistence to disk
///
/// Performance Characteristics:
/// - Search is O(n) where n is the number of vectors
/// - Suitable for small to medium document collections
/// - For large scale, consider a dedicated vector database
///
/// Thread Safety:
/// - Uses `NSLock` to protect vector storage
/// - Safe for concurrent read and write operations
final class VectorStoreService: VectorStoreProtocol, @unchecked Sendable {
    
    // MARK: - Properties
    
    /// In-memory vector storage
    private var vectors: [VectorEntry] = []
    
    /// Expected dimension of vectors (set during initialization)
    private var dimension: Int = 0
    
    /// Lock for thread-safe access
    private let lock = NSLock()
    
    /// File URL for vector persistence
    private let storageURL: URL
    
    /// Internal initialization state
    private var _isInitialized = false
    
    /// Returns true when the store is initialized and ready
    var isInitialized: Bool {
        get async {
            lock.withLock { _isInitialized }
        }
    }
    
    // MARK: - Initialization
    
    /// Creates a vector store with default storage location.
    ///
    /// Vectors are persisted to the app's Documents directory.
    init() {
        let documentsPath = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        self.storageURL = documentsPath.appendingPathComponent("rag_vectors.json")
    }
    
    /// Initializes the store with the expected vector dimension.
    ///
    /// Loads any existing vectors from disk. This method is idempotent
    /// and can be called multiple times safely.
    ///
    /// - Parameter dimension: Expected dimension of stored vectors
    func initialize(dimension: Int) async throws {
        if await isInitialized { return }
        
        self.dimension = dimension
        loadFromDisk()
        
        lock.withLock {
            _isInitialized = true
        }
    }
    
    // MARK: - Insert Operations
    
    /// Inserts a single vector entry.
    ///
    /// If an entry with the same ID exists, it is replaced.
    ///
    /// - Parameters:
    ///   - id: Unique identifier for this entry
    ///   - vector: The embedding vector
    ///   - content: Original text content
    ///   - metadata: Associated metadata
    func insert(id: String, vector: [Float], content: String, metadata: [String: String]) async throws {
        guard await isInitialized else {
            throw VectorStoreError.storeNotInitialized
        }
        
        let entry = VectorEntry(id: id, vector: vector, content: content, metadata: metadata)
        
        lock.withLock {
            vectors.removeAll { $0.id == id }
            vectors.append(entry)
        }
        
        saveToDisk()
    }
    
    /// Inserts multiple vector entries in batch.
    ///
    /// More efficient than individual inserts for bulk operations.
    /// All arrays must have the same length.
    ///
    /// - Parameters:
    ///   - ids: Unique identifiers
    ///   - vectors: Embedding vectors
    ///   - contents: Original text contents
    ///   - metadatas: Associated metadata dictionaries
    func insertBatch(ids: [String], vectors: [[Float]], contents: [String], metadatas: [[String: String]]) async throws {
        guard await isInitialized else {
            throw VectorStoreError.storeNotInitialized
        }
        
        guard ids.count == vectors.count,
              ids.count == contents.count,
              ids.count == metadatas.count else {
            throw VectorStoreError.insertFailed("Mismatched array lengths")
        }
        
        lock.withLock {
            for i in 0..<ids.count {
                let entry = VectorEntry(
                    id: ids[i],
                    vector: vectors[i],
                    content: contents[i],
                    metadata: metadatas[i]
                )
                self.vectors.removeAll { $0.id == ids[i] }
                self.vectors.append(entry)
            }
        }
        
        saveToDisk()
    }
    
    // MARK: - Search Operations
    
    /// Searches for vectors similar to the query using cosine similarity.
    ///
    /// Returns up to topK results with similarity score above threshold.
    /// Results are sorted by similarity in descending order.
    ///
    /// - Parameters:
    ///   - queryVector: The query embedding to match against
    ///   - topK: Maximum number of results to return
    ///   - threshold: Minimum similarity score (0 to 1)
    /// - Returns: Matching results sorted by similarity
    func search(queryVector: [Float], topK: Int, threshold: Float) async throws -> [VectorSearchResult] {
        guard await isInitialized else {
            throw VectorStoreError.storeNotInitialized
        }
        
        let currentVectors = lock.withLock { vectors }
        var results: [(entry: VectorEntry, score: Float)] = []
        
        for entry in currentVectors {
            let similarity = cosineSimilarity(queryVector, entry.vector)
            if similarity >= threshold {
                results.append((entry, similarity))
            }
        }
        
        results.sort { $0.score > $1.score }
        let topResults = results.prefix(topK)
        
        return topResults.map { result in
            VectorSearchResult(
                id: result.entry.id,
                score: result.score,
                content: result.entry.content,
                metadata: result.entry.metadata
            )
        }
    }
    
    /// Searches using both vector similarity and keyword matching.
    ///
    /// Combines cosine similarity (70% weight) with term frequency
    /// matching (30% weight) for improved relevance.
    ///
    /// - Parameters:
    ///   - queryVector: The query embedding
    ///   - queryText: Original query text for keyword matching
    ///   - topK: Maximum number of results
    ///   - threshold: Minimum combined score
    /// - Returns: Matching results sorted by combined score
    func hybridSearch(queryVector: [Float], queryText: String, topK: Int, threshold: Float) async throws -> [VectorSearchResult] {
        guard await isInitialized else {
            throw VectorStoreError.storeNotInitialized
        }
        
        let currentVectors = lock.withLock { vectors }
        var results: [(entry: VectorEntry, score: Float)] = []
        let queryTerms = queryText.lowercased().split(separator: " ").map { String($0) }
        
        for entry in currentVectors {
            let vectorScore = cosineSimilarity(queryVector, entry.vector)
            
            // Simple term frequency scoring
            let contentLower = entry.content.lowercased()
            var textScore: Float = 0
            for term in queryTerms {
                if contentLower.contains(term) {
                    textScore += 1.0 / Float(queryTerms.count)
                }
            }
            
            // Weighted combination: vector similarity dominates
            let combinedScore = 0.7 * vectorScore + 0.3 * textScore
            
            if combinedScore >= threshold {
                results.append((entry, combinedScore))
            }
        }
        
        results.sort { $0.score > $1.score }
        let topResults = results.prefix(topK)
        
        return topResults.map { result in
            VectorSearchResult(
                id: result.entry.id,
                score: result.score,
                content: result.entry.content,
                metadata: result.entry.metadata
            )
        }
    }
    
    // MARK: - Delete Operations
    
    /// Deletes entries with the specified IDs.
    ///
    /// - Parameter ids: IDs of entries to delete
    func delete(ids: [String]) async throws {
        guard await isInitialized else {
            throw VectorStoreError.storeNotInitialized
        }
        
        let idsSet = Set(ids)
        
        lock.withLock {
            vectors.removeAll { idsSet.contains($0.id) }
        }
        
        saveToDisk()
    }
    
    /// Deletes all entries associated with a document.
    ///
    /// Matches on the "documentId" metadata field.
    ///
    /// - Parameter documentId: ID of the document to remove
    func deleteByDocument(documentId: String) async throws {
        guard await isInitialized else {
            throw VectorStoreError.storeNotInitialized
        }
        
        lock.withLock {
            vectors.removeAll { $0.metadata["documentId"] == documentId }
        }
        
        saveToDisk()
    }
    
    /// Removes all vectors from the store.
    func clear() async throws {
        guard await isInitialized else {
            throw VectorStoreError.storeNotInitialized
        }
        
        lock.withLock {
            vectors.removeAll()
        }
        
        saveToDisk()
    }
    
    /// Returns the total number of stored vectors.
    func count() async throws -> Int {
        guard await isInitialized else {
            throw VectorStoreError.storeNotInitialized
        }
        
        return lock.withLock { vectors.count }
    }
    
    // MARK: - Similarity Calculation
    
    /// Calculates cosine similarity between two vectors.
    ///
    /// Cosine similarity measures the angle between vectors, returning
    /// a value from -1 (opposite) to 1 (identical direction).
    ///
    /// - Parameters:
    ///   - a: First vector
    ///   - b: Second vector
    /// - Returns: Cosine similarity score
    private func cosineSimilarity(_ a: [Float], _ b: [Float]) -> Float {
        guard a.count == b.count, !a.isEmpty else { return 0 }
        
        var dotProduct: Float = 0
        var normA: Float = 0
        var normB: Float = 0
        
        for i in 0..<a.count {
            dotProduct += a[i] * b[i]
            normA += a[i] * a[i]
            normB += b[i] * b[i]
        }
        
        let denominator = sqrt(normA) * sqrt(normB)
        guard denominator > 0 else { return 0 }
        
        return dotProduct / denominator
    }
    
    // MARK: - Persistence
    
    /// Loads vectors from disk storage.
    private func loadFromDisk() {
        guard FileManager.default.fileExists(atPath: storageURL.path) else { return }
        
        do {
            let data = try Data(contentsOf: storageURL)
            let loaded = try JSONDecoder().decode([VectorEntry].self, from: data)
            lock.withLock {
                vectors = loaded
            }
        } catch {
            // Start with empty store if loading fails
        }
    }
    
    /// Persists vectors to disk storage.
    private func saveToDisk() {
        let currentVectors = lock.withLock { vectors }
        
        do {
            let data = try JSONEncoder().encode(currentVectors)
            try data.write(to: storageURL, options: .atomic)
        } catch {
            // Persistence errors are handled silently
        }
    }
}
