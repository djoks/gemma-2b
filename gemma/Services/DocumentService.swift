//
//  DocumentService.swift
//  gemma
//
//  This file implements document management including importing, parsing,
//  storage, and metadata persistence. It handles PDF and text documents
//  with security-scoped resource access for file picker integration.
//

import Foundation
import PDFKit

// MARK: - DocumentService

/// Manages document lifecycle including import, storage, and parsing.
///
/// This service provides:
/// - Document import from file picker URLs
/// - Secure file copying to app storage
/// - PDF and text file parsing
/// - Metadata persistence to disk
///
/// Thread Safety:
/// - Uses `NSLock` to protect the document cache
/// - Safe for concurrent access from multiple tasks
final class DocumentService: DocumentServiceProtocol, @unchecked Sendable {
    
    // MARK: - Properties
    
    private let fileManager = FileManager.default
    
    /// Directory for storing imported documents
    private let documentsDirectory: URL
    
    /// Lock for thread-safe cache access
    private let lock = NSLock()
    
    /// In-memory document cache backed by JSON file storage
    private var documentCache: [UUID: Document] = [:]
    
    // MARK: - Initialization
    
    /// Creates a document service with default storage location.
    ///
    /// Documents are stored in the app's Documents directory under
    /// a "rag_documents" subdirectory. Existing documents are
    /// loaded from disk on initialization.
    init() {
        let appDocuments = fileManager.urls(for: .documentDirectory, in: .userDomainMask).first!
        self.documentsDirectory = appDocuments.appendingPathComponent("rag_documents", isDirectory: true)
        
        // Ensure storage directory exists
        try? fileManager.createDirectory(at: documentsDirectory, withIntermediateDirectories: true)
        
        loadDocumentsFromDisk()
    }
    
    // MARK: - Import and Storage
    
    /// Imports a document from an external URL.
    ///
    /// Copies the file to app storage and creates a document record.
    /// Handles security-scoped resources for file picker URLs.
    ///
    /// - Parameter url: Source URL of the document
    /// - Returns: The created document model
    /// - Throws: `DocumentError.fileNotFound` if source missing
    /// - Throws: `DocumentError.unsupportedFormat` if type unknown
    /// - Throws: `DocumentError.storageFailed` if copy fails
    func importDocument(from url: URL) async throws -> Document {
        // Acquire security-scoped access before any file operations
        let accessing = url.startAccessingSecurityScopedResource()
        defer {
            if accessing {
                url.stopAccessingSecurityScopedResource()
            }
        }
        
        guard fileManager.fileExists(atPath: url.path) else {
            throw DocumentError.fileNotFound
        }
        
        let fileExtension = url.pathExtension.lowercased()
        guard let documentType = DocumentType.from(fileExtension: fileExtension) else {
            throw DocumentError.unsupportedFormat
        }
        
        let fileName = url.lastPathComponent
        
        let document = Document(
            name: fileName,
            type: documentType,
            status: .pending
        )
        
        // Copy to app storage
        let destinationURL = getStoragePath(for: document)
        do {
            if fileManager.fileExists(atPath: destinationURL.path) {
                try fileManager.removeItem(at: destinationURL)
            }
            try fileManager.copyItem(at: url, to: destinationURL)
        } catch {
            throw DocumentError.storageFailed(error.localizedDescription)
        }
        
        lock.withLock {
            documentCache[document.id] = document
        }
        saveDocumentsToDisk()
        
        return document
    }
    
    /// Returns the storage path for a document.
    ///
    /// - Parameter document: The document to get path for
    /// - Returns: URL where the document file is stored
    func getStoragePath(for document: Document) -> URL {
        let ext = document.type.fileExtensions.first ?? "dat"
        return documentsDirectory.appendingPathComponent("\(document.id.uuidString).\(ext)")
    }
    
    // MARK: - Document Parsing
    
    /// Parses a document and extracts its text content.
    ///
    /// Supports PDF and plain text formats. For PDFs, extracts
    /// text from all pages and provides page count.
    ///
    /// - Parameter document: The document to parse
    /// - Returns: Parsed content with metadata
    /// - Throws: `DocumentError.fileNotFound` if storage file missing
    /// - Throws: `DocumentError.parsingFailed` if parsing fails
    func parseDocument(_ document: Document) async throws -> ParsedDocument {
        let storagePath = getStoragePath(for: document)
        
        guard fileManager.fileExists(atPath: storagePath.path) else {
            throw DocumentError.fileNotFound
        }
        
        switch document.type {
        case .pdf:
            return try parsePDF(at: storagePath, documentName: document.name)
        case .text, .markdown:
            return try parseTextFile(at: storagePath, documentName: document.name)
        }
    }
    
    /// Extracts text content from a PDF file.
    private func parsePDF(at url: URL, documentName: String) throws -> ParsedDocument {
        guard let pdfDocument = PDFDocument(url: url) else {
            throw DocumentError.parsingFailed("Could not open PDF file")
        }
        
        var fullText = ""
        let pageCount = pdfDocument.pageCount
        
        for pageIndex in 0..<pageCount {
            if let page = pdfDocument.page(at: pageIndex),
               let pageText = page.string {
                fullText += pageText
                fullText += "\n\n"
            }
        }
        
        return ParsedDocument(
            content: fullText.trimmingCharacters(in: .whitespacesAndNewlines),
            pageCount: pageCount,
            metadata: [
                "documentName": documentName,
                "type": "pdf",
                "pageCount": String(pageCount)
            ]
        )
    }
    
    /// Reads content from a plain text file.
    private func parseTextFile(at url: URL, documentName: String) throws -> ParsedDocument {
        do {
            let content = try String(contentsOf: url, encoding: .utf8)
            
            return ParsedDocument(
                content: content.trimmingCharacters(in: .whitespacesAndNewlines),
                pageCount: nil,
                metadata: [
                    "documentName": documentName,
                    "type": url.pathExtension.lowercased()
                ]
            )
        } catch {
            throw DocumentError.parsingFailed(error.localizedDescription)
        }
    }
    
    // MARK: - Document Retrieval
    
    /// Returns all documents sorted by creation date (newest first).
    func getAllDocuments() async throws -> [Document] {
        return lock.withLock {
            Array(documentCache.values).sorted { $0.createdAt > $1.createdAt }
        }
    }
    
    /// Retrieves a document by its ID.
    ///
    /// - Parameter id: The document ID to look up
    /// - Returns: The document if found, nil otherwise
    func getDocument(by id: UUID) async throws -> Document? {
        return lock.withLock {
            documentCache[id]
        }
    }
    
    // MARK: - Document Updates
    
    /// Updates a document's status and processing metadata.
    ///
    /// - Parameters:
    ///   - id: ID of document to update
    ///   - status: New processing status
    ///   - chunkCount: Optional chunk count after processing
    ///   - errorMessage: Optional error message if failed
    func updateDocument(id: UUID, status: DocumentStatus, chunkCount: Int?, errorMessage: String?) async throws {
        lock.withLock {
            guard var document = documentCache[id] else { return }
            
            document.status = status
            if let count = chunkCount {
                document.chunkCount = count
            }
            document.errorMessage = errorMessage
            
            if status == .ready {
                document.processedAt = Date()
            }
            
            documentCache[id] = document
        }
        
        saveDocumentsToDisk()
    }
    
    /// Deletes a document and its stored file.
    ///
    /// - Parameter id: ID of document to delete
    /// - Throws: `DocumentError.documentNotFound` if ID not found
    func deleteDocument(id: UUID) async throws {
        let document = lock.withLock { documentCache[id] }
        
        guard let doc = document else {
            throw DocumentError.documentNotFound
        }
        
        // Remove stored file
        let storagePath = getStoragePath(for: doc)
        if fileManager.fileExists(atPath: storagePath.path) {
            try fileManager.removeItem(at: storagePath)
        }
        
        lock.withLock {
            documentCache.removeValue(forKey: id)
        }
        
        saveDocumentsToDisk()
    }
    
    // MARK: - Persistence
    
    /// URL for document metadata JSON file
    private var metadataFileURL: URL {
        documentsDirectory.appendingPathComponent("documents_metadata.json")
    }
    
    /// Loads document metadata from disk into cache.
    private func loadDocumentsFromDisk() {
        guard fileManager.fileExists(atPath: metadataFileURL.path) else { return }
        
        do {
            let data = try Data(contentsOf: metadataFileURL)
            let documents = try JSONDecoder().decode([Document].self, from: data)
            
            lock.withLock {
                documentCache = Dictionary(uniqueKeysWithValues: documents.map { ($0.id, $0) })
            }
        } catch {
            // Start with empty cache if loading fails
        }
    }
    
    /// Persists document metadata cache to disk.
    private func saveDocumentsToDisk() {
        let documents = lock.withLock { Array(documentCache.values) }
        
        do {
            let data = try JSONEncoder().encode(documents)
            try data.write(to: metadataFileURL, options: .atomic)
        } catch {
            // Persistence errors are handled silently
        }
    }
}
