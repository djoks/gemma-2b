//
//  ChatViewModel.swift
//  gemma
//
//  This file implements the ViewModel for the chat interface following the
//  MVVM architecture pattern. It manages chat state, user input, document
//  attachment, and coordinates with the LLM service for response generation.
//

import Foundation
import Observation
import PDFKit

// MARK: - ChatViewModel

/// ViewModel managing the chat interface state and user interactions.
///
/// This class serves as the intermediary between the chat view and the
/// LLM service. It handles:
/// - Message history management
/// - User input processing
/// - Document attachment and parsing
/// - Model loading and inference coordination
///
/// The ViewModel is marked as `@MainActor` to ensure all state updates
/// occur on the main thread for safe UI binding.
@Observable
@MainActor
final class ChatViewModel {
    
    // MARK: - Observable State
    
    /// All messages in the current conversation
    private(set) var messages: [ChatMessage] = []
    
    /// Indicates whether a response is currently being generated
    private(set) var isLoading: Bool = false
    
    /// Indicates whether the language model is loaded and ready
    private(set) var isModelLoaded: Bool = false
    
    /// Current error message to display, nil if no error
    private(set) var errorMessage: String?
    
    /// Current text in the input field
    var inputText: String = ""
    
    // MARK: - Document Attachment State
    
    /// Name of the currently attached document
    private(set) var attachedDocumentName: String?
    
    /// Parsed text content of the attached document
    private(set) var attachedDocumentContent: String?
    
    /// Indicates whether a document is being processed
    private(set) var isProcessingDocument: Bool = false
    
    /// Returns true if a document is currently attached to the chat
    var hasAttachedDocument: Bool {
        attachedDocumentContent != nil
    }
    
    // MARK: - Dependencies
    
    private let llmService: LLMServiceProtocol
    
    // MARK: - Configuration Constants
    
    /// Maximum characters to include from attached documents
    /// Smaller values result in faster inference but less context
    private let maxDocumentLength = 2000
    
    // MARK: - Initialization
    
    /// Creates a ViewModel with a custom LLM service.
    ///
    /// - Parameter llmService: The service to use for inference
    init(llmService: LLMServiceProtocol) {
        self.llmService = llmService
    }
    
    /// Creates a ViewModel with the default GemmaService.
    convenience init() {
        self.init(llmService: GemmaService())
    }
    
    // MARK: - Model Management
    
    /// Loads the language model from the app bundle.
    ///
    /// This method copies the model file to a writable location if needed,
    /// then initializes the inference engine. Progress is indicated through
    /// the `isLoading` property.
    ///
    /// Call this method when the view appears to ensure the model is ready.
    func loadModel() async {
        guard !isModelLoaded else { return }
        
        isLoading = true
        errorMessage = nil
        
        do {
            let modelPath = try prepareModelFile()
            let configuration = LLMConfiguration.with(modelPath: modelPath)
            try await llmService.loadModel(with: configuration)
            
            isModelLoaded = true
            isLoading = false
        } catch {
            errorMessage = error.localizedDescription
            isLoading = false
        }
    }
    
    // MARK: - Document Handling
    
    /// Attaches a document from the given URL for context in chat.
    ///
    /// The document content is parsed and truncated to fit within the
    /// model's context window. Supported formats: PDF, TXT, MD.
    ///
    /// - Parameter url: File URL of the document to attach
    func attachDocument(from url: URL) async {
        isProcessingDocument = true
        errorMessage = nil
        
        // Acquire access to security-scoped resource for file picker URLs
        let accessing = url.startAccessingSecurityScopedResource()
        defer {
            if accessing {
                url.stopAccessingSecurityScopedResource()
            }
        }
        
        do {
            let content = try parseDocument(at: url)
            attachedDocumentName = url.lastPathComponent
            
            // Truncate long documents to maintain reasonable inference time
            if content.count > maxDocumentLength {
                attachedDocumentContent = String(content.prefix(maxDocumentLength)) + "\n\n[Document truncated for faster processing...]"
            } else {
                attachedDocumentContent = content
            }
        } catch {
            errorMessage = "Failed to read document: \(error.localizedDescription)"
        }
        
        isProcessingDocument = false
    }
    
    /// Removes the currently attached document.
    func removeAttachedDocument() {
        attachedDocumentName = nil
        attachedDocumentContent = nil
    }
    
    // MARK: - Message Handling
    
    /// Sends the current input text and generates a response.
    ///
    /// This method:
    /// 1. Validates input and model state
    /// 2. Adds user message to history
    /// 3. Creates placeholder for response
    /// 4. Streams response tokens from the model
    /// 5. Updates the placeholder with received content
    func sendMessage() async {
        let trimmedInput = inputText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedInput.isEmpty else { return }
        guard isModelLoaded else {
            errorMessage = "Please wait for the model to load"
            return
        }
        guard !isLoading else { return }
        
        // Add user message to history
        let userMessage = ChatMessage.user(trimmedInput)
        messages.append(userMessage)
        
        // Clear input field
        inputText = ""
        isLoading = true
        errorMessage = nil
        
        // Create placeholder for streaming response
        let assistantMessage = ChatMessage.assistant("", isStreaming: true)
        messages.append(assistantMessage)
        let assistantIndex = messages.count - 1
        
        do {
            let prompt = formatPrompt(trimmedInput)
            let stream = try await llmService.generateResponseStream(for: prompt)
            
            // Append tokens as they arrive
            for try await token in stream {
                messages[assistantIndex].content += token
            }
            
            messages[assistantIndex].isStreaming = false
        } catch {
            // Remove empty placeholder on error, keep partial responses
            if messages[assistantIndex].content.isEmpty {
                messages.remove(at: assistantIndex)
            } else {
                messages[assistantIndex].isStreaming = false
            }
            errorMessage = error.localizedDescription
        }
        
        isLoading = false
    }
    
    /// Clears all messages and removes any attached document.
    func clearChat() {
        messages.removeAll()
        attachedDocumentName = nil
        attachedDocumentContent = nil
        errorMessage = nil
    }
    
    /// Sets an error message to display to the user.
    ///
    /// - Parameter message: The error message text
    func setError(_ message: String) {
        errorMessage = message
    }
    
    /// Dismisses the current error message.
    func dismissError() {
        errorMessage = nil
    }
    
    // MARK: - Document Parsing
    
    /// Parses document content based on file extension.
    ///
    /// - Parameter url: File URL to parse
    /// - Returns: Extracted text content
    /// - Throws: Error if format is unsupported or parsing fails
    private func parseDocument(at url: URL) throws -> String {
        let fileExtension = url.pathExtension.lowercased()
        
        switch fileExtension {
        case "pdf":
            return try parsePDF(at: url)
        case "txt", "md", "markdown":
            return try String(contentsOf: url, encoding: .utf8)
        default:
            throw NSError(
                domain: "ChatViewModel",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "Unsupported file format"]
            )
        }
    }
    
    /// Extracts text content from a PDF file.
    ///
    /// - Parameter url: File URL of the PDF
    /// - Returns: Concatenated text from all pages
    /// - Throws: Error if PDF cannot be opened
    private func parsePDF(at url: URL) throws -> String {
        guard let pdfDocument = PDFDocument(url: url) else {
            throw NSError(
                domain: "ChatViewModel",
                code: 2,
                userInfo: [NSLocalizedDescriptionKey: "Could not open PDF"]
            )
        }
        
        var fullText = ""
        for pageIndex in 0..<pdfDocument.pageCount {
            if let page = pdfDocument.page(at: pageIndex),
               let pageText = page.string {
                fullText += pageText + "\n\n"
            }
        }
        
        return fullText.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    
    // MARK: - Model File Preparation
    
    /// Copies the model from the app bundle to a writable location.
    ///
    /// The model file must be writable for MediaPipe to create optimization
    /// caches. This method copies to the Caches directory on first launch.
    ///
    /// - Returns: Path to the writable model file
    /// - Throws: `LLMError.modelLoadFailed` if model is missing or copy fails
    private func prepareModelFile() throws -> String {
        let fileName = "gemma2-2b-it-gpu-int8"
        let fileExtension = "bin"
        
        guard let bundlePath = Bundle.main.path(forResource: fileName, ofType: fileExtension) else {
            throw LLMError.modelLoadFailed("Model file '\(fileName).\(fileExtension)' not found in bundle")
        }
        
        let fileManager = FileManager.default
        guard let cachesDir = fileManager.urls(for: .cachesDirectory, in: .userDomainMask).first else {
            throw LLMError.modelLoadFailed("Could not access caches directory")
        }
        
        let destinationURL = cachesDir.appendingPathComponent("\(fileName).\(fileExtension)")
        let destinationPath = destinationURL.path
        
        // Only copy if not already present
        if !fileManager.fileExists(atPath: destinationPath) {
            try fileManager.copyItem(atPath: bundlePath, toPath: destinationPath)
        }
        
        return destinationPath
    }
    
    // MARK: - Prompt Formatting
    
    /// Formats the user input into the model's expected prompt structure.
    ///
    /// If a document is attached, includes it in the prompt as context.
    /// Uses the instruction-tuned format with turn markers.
    ///
    /// - Parameter userInput: The raw user message
    /// - Returns: Formatted prompt string ready for inference
    private func formatPrompt(_ userInput: String) -> String {
        if let documentContent = attachedDocumentContent,
           let documentName = attachedDocumentName {
            return """
            <start_of_turn>user
            I have attached a document for you to reference.

            --- DOCUMENT: \(documentName) ---
            \(documentContent)
            --- END DOCUMENT ---

            Based on the document above, please answer this question:
            \(userInput)<end_of_turn>
            <start_of_turn>model
            """
        } else {
            return "<start_of_turn>user\n\(userInput)<end_of_turn>\n<start_of_turn>model\n"
        }
    }
}
