//
//  Document.swift
//  gemma
//
//  Domain model for uploaded documents
//

import Foundation

/// Processing status of a document
enum DocumentStatus: String, Codable, Sendable {
    case pending
    case processing
    case ready
    case failed
}

/// Represents a user-uploaded document for RAG
struct Document: Identifiable, Codable, Sendable {
    let id: UUID
    let name: String
    let type: DocumentType
    var status: DocumentStatus
    var chunkCount: Int
    let createdAt: Date
    var processedAt: Date?
    var errorMessage: String?

    init(
        id: UUID = UUID(),
        name: String,
        type: DocumentType,
        status: DocumentStatus = .pending,
        chunkCount: Int = 0,
        createdAt: Date = Date(),
        processedAt: Date? = nil,
        errorMessage: String? = nil
    ) {
        self.id = id
        self.name = name
        self.type = type
        self.status = status
        self.chunkCount = chunkCount
        self.createdAt = createdAt
        self.processedAt = processedAt
        self.errorMessage = errorMessage
    }
}

/// Supported document types
enum DocumentType: String, Codable, Sendable {
    case pdf
    case text
    case markdown

    var fileExtensions: [String] {
        switch self {
        case .pdf:
            return ["pdf"]
        case .text:
            return ["txt"]
        case .markdown:
            return ["md", "markdown"]
        }
    }

    static func from(fileExtension: String) -> DocumentType? {
        let ext = fileExtension.lowercased()
        if DocumentType.pdf.fileExtensions.contains(ext) { return .pdf }
        if DocumentType.text.fileExtensions.contains(ext) { return .text }
        if DocumentType.markdown.fileExtensions.contains(ext) { return .markdown }
        return nil
    }
}
