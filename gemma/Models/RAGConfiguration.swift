//
//  RAGConfiguration.swift
//  gemma
//
//  Configuration settings for RAG pipeline
//

import Foundation

/// Configuration for the RAG (Retrieval-Augmented Generation) pipeline
struct RAGConfiguration: Sendable {
    /// Number of characters per chunk
    let chunkSize: Int

    /// Overlap between consecutive chunks in characters
    let chunkOverlap: Int

    /// Number of top similar chunks to retrieve
    let topK: Int

    /// Minimum similarity threshold for retrieved chunks
    let similarityThreshold: Float

    /// Whether to use hybrid search (vector + BM25)
    let useHybridSearch: Bool

    /// Maximum tokens to include from retrieved context
    let maxContextTokens: Int

    /// Embedding model dimension
    let embeddingDimension: Int

    /// Default configuration with sensible defaults
    static var `default`: RAGConfiguration {
        RAGConfiguration(
            chunkSize: 512,
            chunkOverlap: 50,
            topK: 3,
            similarityThreshold: 0.5,
            useHybridSearch: true,
            maxContextTokens: 1024,
            embeddingDimension: 512  // NLEmbedding dimension
        )
    }

    /// Configuration optimized for smaller documents
    static var smallDocuments: RAGConfiguration {
        RAGConfiguration(
            chunkSize: 256,
            chunkOverlap: 25,
            topK: 5,
            similarityThreshold: 0.4,
            useHybridSearch: true,
            maxContextTokens: 800,
            embeddingDimension: 512
        )
    }

    /// Configuration for large documents with more context
    static var largeDocuments: RAGConfiguration {
        RAGConfiguration(
            chunkSize: 1024,
            chunkOverlap: 100,
            topK: 3,
            similarityThreshold: 0.55,
            useHybridSearch: true,
            maxContextTokens: 1500,
            embeddingDimension: 512
        )
    }
}
