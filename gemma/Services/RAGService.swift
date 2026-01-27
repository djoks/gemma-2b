//
//  RAGService.swift
//  gemma
//
//  This file implements the Retrieval-Augmented Generation (RAG) pipeline.
//  It orchestrates document processing, text chunking, embedding generation,
//  vector storage, and context retrieval for enhanced response generation.
//

import Foundation

// MARK: - RAGService

/// Orchestrates the retrieval-augmented generation pipeline.
///
/// This service coordinates the full RAG workflow:
/// 1. Document processing: parsing and chunking text
/// 2. Embedding generation: converting chunks to vector representations
/// 3. Vector storage: persisting embeddings for similarity search
/// 4. Context retrieval: finding relevant chunks for a query
/// 5. Prompt augmentation: incorporating retrieved context
///
/// Thread Safety:
/// - Uses `NSLock` to protect ready state
/// - Marked as `@unchecked Sendable` due to internal synchronization
final class RAGService: RAGServiceProtocol, @unchecked Sendable {
    
    // MARK: - Properties
    
    /// Configuration settings for the RAG pipeline
    let configuration: RAGConfiguration
    
    /// Service for generating text embeddings
    private let embeddingService: EmbeddingServiceProtocol
    
    /// Storage for vector embeddings and similarity search
    private let vectorStore: VectorStoreProtocol
    
    /// Service for document parsing and metadata
    private let documentService: DocumentServiceProtocol
    
    /// Lock for thread-safe access to ready state
    private let lock = NSLock()
    
    /// Internal ready state flag
    private var _isReady = false
    
    /// Returns true when the service is initialized and ready for use
    var isReady: Bool {
        get async {
            lock.withLock { _isReady }
        }
    }
    
    // MARK: - Initialization
    
    /// Creates a RAG service with explicit dependencies.
    ///
    /// Use this initializer for testing or custom configurations.
    ///
    /// - Parameters:
    ///   - configuration: RAG pipeline settings
    ///   - embeddingService: Service for text embedding
    ///   - vectorStore: Storage for vector embeddings
    ///   - documentService: Service for document operations
    init(
        configuration: RAGConfiguration = .default,
        embeddingService: EmbeddingServiceProtocol,
        vectorStore: VectorStoreProtocol,
        documentService: DocumentServiceProtocol
    ) {
        self.configuration = configuration
        self.embeddingService = embeddingService
        self.vectorStore = vectorStore
        self.documentService = documentService
    }
    
    /// Creates a RAG service with default service implementations.
    ///
    /// - Parameter configuration: RAG pipeline settings
    convenience init(configuration: RAGConfiguration = .default) {
        self.init(
            configuration: configuration,
            embeddingService: EmbeddingService(configuration: configuration),
            vectorStore: VectorStoreService(),
            documentService: DocumentService()
        )
    }
    
    // MARK: - Lifecycle
    
    /// Initializes the RAG pipeline components.
    ///
    /// Must be called before processing documents or retrieving context.
    /// Initializes the vector store and loads the embedding model.
    ///
    /// - Throws: Error if initialization of any component fails
    func initialize() async throws {
        if !(await vectorStore.isInitialized) {
            try await vectorStore.initialize(dimension: configuration.embeddingDimension)
        }
        
        if !(await embeddingService.isModelLoaded) {
            try await embeddingService.loadModel()
        }
        
        lock.withLock {
            _isReady = true
        }
    }
    
    /// Releases resources and marks the service as not ready.
    func shutdown() async {
        await embeddingService.unloadModel()
        lock.withLock {
            _isReady = false
        }
    }
    
    // MARK: - Document Processing
    
    /// Processes a document for RAG indexing.
    ///
    /// This method performs the full indexing pipeline:
    /// 1. Parses document content
    /// 2. Chunks text into smaller segments
    /// 3. Generates embeddings for each chunk
    /// 4. Stores embeddings in the vector database
    ///
    /// - Parameter document: The document to process
    /// - Returns: Number of chunks created
    /// - Throws: `RAGError.notReady` if service not initialized
    /// - Throws: `RAGError.documentProcessingFailed` if processing fails
    func processDocument(_ document: Document) async throws -> Int {
        guard await isReady else {
            throw RAGError.notReady
        }
        
        // Mark document as processing
        try await documentService.updateDocument(
            id: document.id,
            status: .processing,
            chunkCount: nil,
            errorMessage: nil
        )
        
        do {
            let parsedDocument = try await documentService.parseDocument(document)
            
            let chunks = chunkText(
                content: parsedDocument.content,
                documentId: document.id,
                documentName: document.name,
                pageCount: parsedDocument.pageCount
            )
            
            guard !chunks.isEmpty else {
                try await documentService.updateDocument(
                    id: document.id,
                    status: .failed,
                    chunkCount: 0,
                    errorMessage: "Document produced no chunks"
                )
                return 0
            }
            
            // Generate embeddings for all chunks
            let texts = chunks.map { $0.content }
            let embeddings = try await embeddingService.embedBatch(texts: texts)
            
            // Prepare metadata for storage
            let ids = chunks.map { $0.id.uuidString }
            let metadatas = chunks.map { chunk -> [String: String] in
                [
                    "documentId": chunk.documentId.uuidString,
                    "documentName": chunk.metadata.documentName,
                    "position": String(chunk.position),
                    "pageNumber": chunk.metadata.pageNumber.map { String($0) } ?? ""
                ]
            }
            
            // Store in vector database
            try await vectorStore.insertBatch(
                ids: ids,
                vectors: embeddings,
                contents: texts,
                metadatas: metadatas
            )
            
            // Mark document as ready
            try await documentService.updateDocument(
                id: document.id,
                status: .ready,
                chunkCount: chunks.count,
                errorMessage: nil
            )
            
            return chunks.count
        } catch {
            try await documentService.updateDocument(
                id: document.id,
                status: .failed,
                chunkCount: nil,
                errorMessage: error.localizedDescription
            )
            throw RAGError.documentProcessingFailed(error.localizedDescription)
        }
    }
    
    /// Removes a document from the vector index.
    ///
    /// - Parameter documentId: ID of the document to remove
    /// - Throws: `RAGError.notReady` if service not initialized
    func removeDocument(documentId: UUID) async throws {
        guard await isReady else {
            throw RAGError.notReady
        }
        
        try await vectorStore.deleteByDocument(documentId: documentId.uuidString)
    }
    
    // MARK: - Context Retrieval
    
    /// Retrieves relevant context for a query.
    ///
    /// Searches the vector store for chunks similar to the query
    /// and returns them with an augmented prompt.
    ///
    /// - Parameter query: The user query to find context for
    /// - Returns: Retrieved chunks and augmented prompt
    /// - Throws: `RAGError.notReady` if service not initialized
    func retrieveContext(for query: String) async throws -> RAGContext {
        guard await isReady else {
            throw RAGError.notReady
        }
        
        // Return empty context if no documents indexed
        let count = try await vectorStore.count()
        guard count > 0 else {
            return RAGContext(
                retrievedChunks: [],
                augmentedPrompt: query
            )
        }
        
        // Generate embedding for the query
        let queryEmbedding = try await embeddingService.embed(text: query)
        
        // Search for similar chunks
        let results: [VectorSearchResult]
        if configuration.useHybridSearch {
            results = try await vectorStore.hybridSearch(
                queryVector: queryEmbedding,
                queryText: query,
                topK: configuration.topK,
                threshold: configuration.similarityThreshold
            )
        } else {
            results = try await vectorStore.search(
                queryVector: queryEmbedding,
                topK: configuration.topK,
                threshold: configuration.similarityThreshold
            )
        }
        
        // Convert search results to retrieved chunks
        let retrievedChunks = results.compactMap { result -> RetrievedChunk? in
            guard let documentIdString = result.metadata["documentId"],
                  let documentId = UUID(uuidString: documentIdString),
                  let documentName = result.metadata["documentName"],
                  let positionString = result.metadata["position"],
                  let position = Int(positionString) else {
                return nil
            }
            
            let pageNumber = result.metadata["pageNumber"].flatMap { Int($0) }
            
            let chunk = DocumentChunk(
                id: UUID(uuidString: result.id) ?? UUID(),
                documentId: documentId,
                content: result.content,
                position: position,
                metadata: ChunkMetadata(
                    documentName: documentName,
                    pageNumber: pageNumber,
                    startOffset: 0,
                    endOffset: 0
                )
            )
            
            return RetrievedChunk(chunk: chunk, similarityScore: result.score)
        }
        
        let augmentedPrompt = createAugmentedPrompt(
            query: query,
            context: RAGContext(retrievedChunks: retrievedChunks, augmentedPrompt: "")
        )
        
        return RAGContext(
            retrievedChunks: retrievedChunks,
            augmentedPrompt: augmentedPrompt
        )
    }
    
    // MARK: - Prompt Augmentation
    
    /// Creates an augmented prompt with retrieved context.
    ///
    /// Formats the query with relevant document chunks to provide
    /// context for response generation.
    ///
    /// - Parameters:
    ///   - query: The original user query
    ///   - context: Retrieved chunks to include
    /// - Returns: Formatted prompt string
    func createAugmentedPrompt(query: String, context: RAGContext) -> String {
        guard context.hasContext else {
            return "<start_of_turn>user\n\(query)<end_of_turn>\n<start_of_turn>model\n"
        }
        
        var contextSection = "Context from your knowledge base:\n---\n"
        
        for chunk in context.retrievedChunks {
            contextSection += "[Source: \(chunk.documentName)]\n"
            contextSection += "\(chunk.content)\n"
            contextSection += "---\n"
        }
        
        let prompt = """
        <start_of_turn>user
        \(contextSection)
        Based on the context above, answer this question:
        \(query)<end_of_turn>
        <start_of_turn>model
        """
        
        return prompt
    }
    
    // MARK: - Index Management
    
    /// Returns the total number of indexed chunks.
    ///
    /// - Returns: Count of chunks in the vector store
    /// - Throws: `RAGError.notReady` if service not initialized
    func getIndexedChunkCount() async throws -> Int {
        guard await isReady else {
            throw RAGError.notReady
        }
        return try await vectorStore.count()
    }
    
    /// Clears all indexed data from the vector store.
    ///
    /// - Throws: `RAGError.notReady` if service not initialized
    func clearIndex() async throws {
        guard await isReady else {
            throw RAGError.notReady
        }
        try await vectorStore.clear()
    }
    
    // MARK: - Text Chunking
    
    /// Splits document content into overlapping chunks.
    ///
    /// Uses a sliding window approach with sentence boundary detection
    /// to create chunks that preserve context at boundaries.
    ///
    /// - Parameters:
    ///   - content: Full document text
    ///   - documentId: ID of the source document
    ///   - documentName: Name for metadata
    ///   - pageCount: Optional page count for page estimation
    /// - Returns: Array of document chunks
    private func chunkText(
        content: String,
        documentId: UUID,
        documentName: String,
        pageCount: Int?
    ) -> [DocumentChunk] {
        guard !content.isEmpty else { return [] }
        
        var chunks: [DocumentChunk] = []
        let chunkSize = configuration.chunkSize
        let overlap = configuration.chunkOverlap
        
        var currentOffset = 0
        var position = 0
        
        while currentOffset < content.count {
            let startIndex = content.index(content.startIndex, offsetBy: currentOffset)
            let endOffset = min(currentOffset + chunkSize, content.count)
            let endIndex = content.index(content.startIndex, offsetBy: endOffset)
            
            var chunkContent = String(content[startIndex..<endIndex])
            
            // Try to break at sentence boundary when not at document end
            if endOffset < content.count {
                if let lastPeriod = chunkContent.lastIndex(of: "."),
                   lastPeriod > chunkContent.index(chunkContent.startIndex, offsetBy: chunkSize / 2) {
                    chunkContent = String(chunkContent[...lastPeriod])
                }
            }
            
            let trimmedChunk = chunkContent.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmedChunk.isEmpty {
                let chunk = DocumentChunk(
                    documentId: documentId,
                    content: trimmedChunk,
                    position: position,
                    metadata: ChunkMetadata(
                        documentName: documentName,
                        pageNumber: estimatePageNumber(
                            offset: currentOffset,
                            totalLength: content.count,
                            pageCount: pageCount
                        ),
                        startOffset: currentOffset,
                        endOffset: currentOffset + chunkContent.count
                    )
                )
                chunks.append(chunk)
                position += 1
            }
            
            // Advance with overlap for context continuity
            currentOffset += max(chunkContent.count - overlap, 1)
        }
        
        return chunks
    }
    
    /// Estimates the page number for a character offset.
    ///
    /// Assumes uniform character distribution across pages.
    ///
    /// - Parameters:
    ///   - offset: Character offset in document
    ///   - totalLength: Total document length
    ///   - pageCount: Number of pages in document
    /// - Returns: Estimated page number, or nil if pageCount unavailable
    private func estimatePageNumber(offset: Int, totalLength: Int, pageCount: Int?) -> Int? {
        guard let pageCount = pageCount, pageCount > 0 else { return nil }
        
        let progress = Double(offset) / Double(totalLength)
        let page = Int(progress * Double(pageCount)) + 1
        return min(page, pageCount)
    }
}
