//
//  EmbeddingService.swift
//  gemma
//
//  Embedding service using Apple's NaturalLanguage framework
//

import Foundation
import NaturalLanguage

/// Service for generating text embeddings using Apple's NLEmbedding
final class EmbeddingService: EmbeddingServiceProtocol, @unchecked Sendable {
    private var embedding: NLEmbedding?
    private let lock = NSLock()

    let embeddingDimension: Int = 512  // NLEmbedding dimension

    var isModelLoaded: Bool {
        get async {
            lock.withLock { embedding != nil }
        }
    }

    init(configuration: RAGConfiguration = .default) {
        // Configuration not used for NLEmbedding but kept for protocol compatibility
    }

    func loadModel() async throws {
        if await isModelLoaded { return }

        // Use the sentence embedding model
        guard let sentenceEmbedding = NLEmbedding.sentenceEmbedding(for: .english) else {
            throw EmbeddingError.modelLoadFailed("Failed to load NLEmbedding model for English")
        }

        lock.withLock {
            self.embedding = sentenceEmbedding
        }
    }

    func embed(text: String) async throws -> [Float] {
        let embedding = lock.withLock { self.embedding }

        guard let embedding else {
            throw EmbeddingError.modelNotLoaded
        }

        let trimmedText = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedText.isEmpty else {
            throw EmbeddingError.invalidInput
        }

        // Get the embedding vector
        guard let vector = embedding.vector(for: trimmedText) else {
            throw EmbeddingError.embeddingFailed("Failed to generate embedding for text")
        }

        return vector.map { Float($0) }
    }

    func embedBatch(texts: [String]) async throws -> [[Float]] {
        let embedding = lock.withLock { self.embedding }

        guard let embedding else {
            throw EmbeddingError.modelNotLoaded
        }

        guard !texts.isEmpty else {
            return []
        }

        var embeddings: [[Float]] = []
        embeddings.reserveCapacity(texts.count)

        for text in texts {
            let trimmedText = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmedText.isEmpty else {
                continue
            }

            if let vector = embedding.vector(for: trimmedText) {
                embeddings.append(vector.map { Float($0) })
            }
        }

        return embeddings
    }

    func unloadModel() async {
        lock.withLock {
            embedding = nil
        }
    }
}
