//
//  DocumentChunk.swift
//  gemma
//
//  Represents a chunk of text from a document with its embedding
//

import Foundation

/// A chunk of text from a document, ready for vector storage
struct DocumentChunk: Identifiable, Codable, Sendable {
    let id: UUID
    let documentId: UUID
    let content: String
    let position: Int
    let metadata: ChunkMetadata

    init(
        id: UUID = UUID(),
        documentId: UUID,
        content: String,
        position: Int,
        metadata: ChunkMetadata
    ) {
        self.id = id
        self.documentId = documentId
        self.content = content
        self.position = position
        self.metadata = metadata
    }
}

/// Metadata about a chunk's location in the source document
struct ChunkMetadata: Codable, Sendable {
    let documentName: String
    let pageNumber: Int?
    let startOffset: Int
    let endOffset: Int

    init(
        documentName: String,
        pageNumber: Int? = nil,
        startOffset: Int,
        endOffset: Int
    ) {
        self.documentName = documentName
        self.pageNumber = pageNumber
        self.startOffset = startOffset
        self.endOffset = endOffset
    }
}

/// A chunk retrieved from vector search with similarity score
struct RetrievedChunk: Identifiable, Sendable {
    let id: UUID
    let chunk: DocumentChunk
    let similarityScore: Float

    init(chunk: DocumentChunk, similarityScore: Float) {
        self.id = chunk.id
        self.chunk = chunk
        self.similarityScore = similarityScore
    }

    var documentName: String {
        chunk.metadata.documentName
    }

    var content: String {
        chunk.content
    }
}
