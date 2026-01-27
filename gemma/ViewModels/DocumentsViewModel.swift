//
//  DocumentsViewModel.swift
//  gemma
//
//  ViewModel for document management
//

import Foundation
import Observation
import UniformTypeIdentifiers

/// ViewModel for managing documents in the RAG system
@Observable
@MainActor
final class DocumentsViewModel {
    // MARK: - Published State

    private(set) var documents: [Document] = []
    private(set) var isLoading: Bool = false
    private(set) var isProcessing: Bool = false
    private(set) var errorMessage: String?
    private(set) var processingDocumentId: UUID?

    // MARK: - Dependencies

    private let ragService: RAGServiceProtocol
    private let documentService: DocumentServiceProtocol

    // MARK: - Initialization

    init(ragService: RAGServiceProtocol, documentService: DocumentServiceProtocol) {
        self.ragService = ragService
        self.documentService = documentService
    }

    /// Convenience initializer with default services
    convenience init(ragService: RAGServiceProtocol) {
        self.init(
            ragService: ragService,
            documentService: DocumentService()
        )
    }

    // MARK: - Public Methods

    /// Load all documents and initialize RAG service
    func loadDocuments() async {
        isLoading = true
        errorMessage = nil

        // Initialize RAG service first
        do {
            try await ragService.initialize()
        } catch {
            errorMessage = "RAG initialization failed: \(error.localizedDescription)"
            isLoading = false
            return
        }

        do {
            documents = try await documentService.getAllDocuments()
        } catch {
            errorMessage = error.localizedDescription
        }

        isLoading = false
    }

    /// Import a document from a URL
    /// - Parameter url: File URL of the document to import
    func importDocument(from url: URL) async {
        isLoading = true
        errorMessage = nil

        do {
            // Import the document
            let document = try await documentService.importDocument(from: url)

            // Add to list
            documents.insert(document, at: 0)

            // Process the document
            await processDocument(document)
        } catch {
            errorMessage = error.localizedDescription
        }

        isLoading = false
    }

    /// Process a document (generate embeddings and index)
    /// - Parameter document: The document to process
    func processDocument(_ document: Document) async {
        guard !isProcessing else { return }

        isProcessing = true
        processingDocumentId = document.id
        errorMessage = nil

        do {
            let chunkCount = try await ragService.processDocument(document)

            // Update local document state
            if let index = documents.firstIndex(where: { $0.id == document.id }) {
                documents[index].status = .ready
                documents[index].chunkCount = chunkCount
                documents[index].processedAt = Date()
            }
        } catch {
            errorMessage = error.localizedDescription

            // Update local document state
            if let index = documents.firstIndex(where: { $0.id == document.id }) {
                documents[index].status = .failed
                documents[index].errorMessage = error.localizedDescription
            }
        }

        isProcessing = false
        processingDocumentId = nil
    }

    /// Delete a document
    /// - Parameter document: The document to delete
    func deleteDocument(_ document: Document) async {
        isLoading = true
        errorMessage = nil

        do {
            // Remove from vector store
            try await ragService.removeDocument(documentId: document.id)

            // Remove from document service
            try await documentService.deleteDocument(id: document.id)

            // Remove from local list
            documents.removeAll { $0.id == document.id }
        } catch {
            errorMessage = error.localizedDescription
        }

        isLoading = false
    }

    /// Retry processing a failed document
    /// - Parameter document: The document to retry
    func retryProcessing(_ document: Document) async {
        await processDocument(document)
    }

    /// Set an error message
    func setError(_ message: String) {
        errorMessage = message
    }

    /// Dismiss error message
    func dismissError() {
        errorMessage = nil
    }

    // MARK: - Computed Properties

    /// Supported file types for document import
    static var supportedFileTypes: [UTType] {
        [.pdf, .plainText, UTType(filenameExtension: "md") ?? .plainText]
    }

    /// Number of ready documents
    var readyDocumentsCount: Int {
        documents.filter { $0.status == .ready }.count
    }

    /// Total chunks indexed
    var totalChunksIndexed: Int {
        documents.filter { $0.status == .ready }.reduce(0) { $0 + $1.chunkCount }
    }
}
