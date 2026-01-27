//
//  RAGServiceProtocol.swift
//  gemma
//
//  Protocol for RAG (Retrieval-Augmented Generation) orchestration
//

import Foundation

/// Errors that can occur during RAG operations
enum RAGError: LocalizedError {
    case notReady
    case embeddingServiceUnavailable
    case vectorStoreUnavailable
    case documentProcessingFailed(String)
    case retrievalFailed(String)
    case noDocumentsIndexed

    var errorDescription: String? {
        switch self {
        case .notReady:
            return "RAG service is not ready. Please wait for initialization."
        case .embeddingServiceUnavailable:
            return "Embedding service is not available."
        case .vectorStoreUnavailable:
            return "Vector store is not available."
        case .documentProcessingFailed(let reason):
            return "Document processing failed: \(reason)"
        case .retrievalFailed(let reason):
            return "Context retrieval failed: \(reason)"
        case .noDocumentsIndexed:
            return "No documents have been indexed yet."
        }
    }
}

/// Result of RAG context retrieval
struct RAGContext: Sendable {
    let retrievedChunks: [RetrievedChunk]
    let augmentedPrompt: String

    var hasContext: Bool {
        !retrievedChunks.isEmpty
    }
}

/// Protocol for RAG orchestration service
protocol RAGServiceProtocol: AnyObject, Sendable {
    /// Current RAG configuration
    var configuration: RAGConfiguration { get }

    /// Whether the RAG service is ready
    var isReady: Bool { get async }

    /// Initialize the RAG service
    func initialize() async throws

    /// Process and index a document
    /// - Parameter document: The document to process
    /// - Returns: Number of chunks created
    func processDocument(_ document: Document) async throws -> Int

    /// Remove a document from the index
    /// - Parameter documentId: ID of the document to remove
    func removeDocument(documentId: UUID) async throws

    /// Retrieve relevant context for a query
    /// - Parameter query: The user's query
    /// - Returns: Retrieved context with augmented prompt
    func retrieveContext(for query: String) async throws -> RAGContext

    /// Create an augmented prompt with retrieved context
    /// - Parameters:
    ///   - query: The user's original query
    ///   - context: The retrieved context
    /// - Returns: Formatted prompt with context
    func createAugmentedPrompt(query: String, context: RAGContext) -> String

    /// Get the number of indexed chunks
    func getIndexedChunkCount() async throws -> Int

    /// Clear all indexed data
    func clearIndex() async throws

    /// Shutdown and cleanup resources
    func shutdown() async
}
