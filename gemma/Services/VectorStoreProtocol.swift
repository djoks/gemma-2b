//
//  VectorStoreProtocol.swift
//  gemma
//
//  Protocol for vector storage and similarity search
//

import Foundation

/// Errors that can occur during vector store operations
enum VectorStoreError: LocalizedError {
    case storeNotInitialized
    case initializationFailed(String)
    case insertFailed(String)
    case searchFailed(String)
    case deleteFailed(String)

    var errorDescription: String? {
        switch self {
        case .storeNotInitialized:
            return "Vector store is not initialized."
        case .initializationFailed(let reason):
            return "Failed to initialize vector store: \(reason)"
        case .insertFailed(let reason):
            return "Failed to insert into vector store: \(reason)"
        case .searchFailed(let reason):
            return "Vector search failed: \(reason)"
        case .deleteFailed(let reason):
            return "Failed to delete from vector store: \(reason)"
        }
    }
}

/// Result of a vector similarity search
struct VectorSearchResult: Sendable {
    let id: String
    let score: Float
    let content: String
    let metadata: [String: String]
}

/// Protocol for vector storage and retrieval
protocol VectorStoreProtocol: AnyObject, Sendable {
    /// Whether the store is initialized and ready
    var isInitialized: Bool { get async }

    /// Initialize the vector store
    /// - Parameter dimension: Dimension of the vectors to store
    func initialize(dimension: Int) async throws

    /// Insert a vector with associated metadata
    /// - Parameters:
    ///   - id: Unique identifier for the vector
    ///   - vector: The embedding vector
    ///   - content: Text content for BM25 search
    ///   - metadata: Associated metadata
    func insert(id: String, vector: [Float], content: String, metadata: [String: String]) async throws

    /// Insert multiple vectors in batch
    /// - Parameters:
    ///   - ids: Array of unique identifiers
    ///   - vectors: Array of embedding vectors
    ///   - contents: Array of text contents
    ///   - metadatas: Array of metadata dictionaries
    func insertBatch(ids: [String], vectors: [[Float]], contents: [String], metadatas: [[String: String]]) async throws

    /// Search for similar vectors
    /// - Parameters:
    ///   - queryVector: The query embedding vector
    ///   - topK: Number of results to return
    ///   - threshold: Minimum similarity threshold
    /// - Returns: Array of search results
    func search(queryVector: [Float], topK: Int, threshold: Float) async throws -> [VectorSearchResult]

    /// Hybrid search combining vector similarity and BM25
    /// - Parameters:
    ///   - queryVector: The query embedding vector
    ///   - queryText: The query text for BM25
    ///   - topK: Number of results to return
    ///   - threshold: Minimum similarity threshold
    /// - Returns: Array of search results
    func hybridSearch(queryVector: [Float], queryText: String, topK: Int, threshold: Float) async throws -> [VectorSearchResult]

    /// Delete vectors by IDs
    /// - Parameter ids: Array of vector IDs to delete
    func delete(ids: [String]) async throws

    /// Delete all vectors associated with a document
    /// - Parameter documentId: The document ID
    func deleteByDocument(documentId: String) async throws

    /// Clear all vectors from the store
    func clear() async throws

    /// Get the total count of vectors
    func count() async throws -> Int
}
