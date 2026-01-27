//
//  EmbeddingServiceProtocol.swift
//  gemma
//
//  Protocol for embedding generation service
//

import Foundation

/// Errors that can occur during embedding operations
enum EmbeddingError: LocalizedError {
    case modelNotLoaded
    case modelLoadFailed(String)
    case embeddingFailed(String)
    case invalidInput

    var errorDescription: String? {
        switch self {
        case .modelNotLoaded:
            return "Embedding model is not loaded."
        case .modelLoadFailed(let reason):
            return "Failed to load embedding model: \(reason)"
        case .embeddingFailed(let reason):
            return "Embedding generation failed: \(reason)"
        case .invalidInput:
            return "Invalid input provided for embedding."
        }
    }
}

/// Protocol for text embedding generation
protocol EmbeddingServiceProtocol: AnyObject, Sendable {
    /// Dimension of the embedding vectors
    var embeddingDimension: Int { get }

    /// Whether the model is loaded and ready
    var isModelLoaded: Bool { get async }

    /// Load the embedding model
    func loadModel() async throws

    /// Generate embedding for a single text
    /// - Parameter text: The text to embed
    /// - Returns: Embedding vector as array of floats
    func embed(text: String) async throws -> [Float]

    /// Generate embeddings for multiple texts (batch processing)
    /// - Parameter texts: Array of texts to embed
    /// - Returns: Array of embedding vectors
    func embedBatch(texts: [String]) async throws -> [[Float]]

    /// Unload the model and free resources
    func unloadModel() async
}
