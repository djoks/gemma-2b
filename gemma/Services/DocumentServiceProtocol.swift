//
//  DocumentServiceProtocol.swift
//  gemma
//
//  Protocol for document parsing and management
//

import Foundation

/// Errors that can occur during document operations
enum DocumentError: LocalizedError {
    case fileNotFound
    case unsupportedFormat
    case parsingFailed(String)
    case storageFailed(String)
    case documentNotFound

    var errorDescription: String? {
        switch self {
        case .fileNotFound:
            return "Document file not found."
        case .unsupportedFormat:
            return "Unsupported document format."
        case .parsingFailed(let reason):
            return "Failed to parse document: \(reason)"
        case .storageFailed(let reason):
            return "Failed to store document: \(reason)"
        case .documentNotFound:
            return "Document not found."
        }
    }
}

/// Result of parsing a document
struct ParsedDocument: Sendable {
    let content: String
    let pageCount: Int?
    let metadata: [String: String]
}

/// Protocol for document parsing and persistence
protocol DocumentServiceProtocol: AnyObject, Sendable {
    /// Import a document from a URL
    /// - Parameter url: File URL of the document
    /// - Returns: The created Document model
    func importDocument(from url: URL) async throws -> Document

    /// Parse document content
    /// - Parameter document: The document to parse
    /// - Returns: Parsed content and metadata
    func parseDocument(_ document: Document) async throws -> ParsedDocument

    /// Get all stored documents
    func getAllDocuments() async throws -> [Document]

    /// Get a document by ID
    /// - Parameter id: Document ID
    func getDocument(by id: UUID) async throws -> Document?

    /// Update document status
    /// - Parameters:
    ///   - id: Document ID
    ///   - status: New status
    ///   - chunkCount: Optional chunk count to update
    ///   - errorMessage: Optional error message
    func updateDocument(id: UUID, status: DocumentStatus, chunkCount: Int?, errorMessage: String?) async throws

    /// Delete a document and its associated data
    /// - Parameter id: Document ID to delete
    func deleteDocument(id: UUID) async throws

    /// Get the storage path for a document's content
    /// - Parameter document: The document
    /// - Returns: File path to the stored content
    func getStoragePath(for document: Document) -> URL
}
