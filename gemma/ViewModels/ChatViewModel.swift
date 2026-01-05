//
//  ChatViewModel.swift
//  gemma
//
//  ViewModel for chat functionality - follows MVVM pattern
//

import Foundation
import Observation

/// ViewModel managing chat state and interactions
/// Follows Single Responsibility - handles chat logic only
@Observable
@MainActor
final class ChatViewModel {
    // MARK: - Published State

    private(set) var messages: [ChatMessage] = []
    private(set) var isLoading: Bool = false
    private(set) var isModelLoaded: Bool = false
    private(set) var errorMessage: String?

    var inputText: String = ""

    // MARK: - Dependencies

    private let llmService: LLMServiceProtocol

    // MARK: - Initialization

    /// Initialize with an LLM service (Dependency Injection - SOLID)
    init(llmService: LLMServiceProtocol) {
        self.llmService = llmService
    }

    /// Convenience initializer with default GemmaService
    convenience init() {
        self.init(llmService: GemmaService())
    }

    // MARK: - Public Methods

    /// Load the Gemma model from the bundle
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

    /// Send a message and get a streaming response
    func sendMessage() async {
        let trimmedInput = inputText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedInput.isEmpty else { return }
        guard isModelLoaded else {
            errorMessage = "Please wait for the model to load"
            return
        }
        guard !isLoading else { return }

        // Add user message
        let userMessage = ChatMessage.user(trimmedInput)
        messages.append(userMessage)

        // Clear input
        inputText = ""
        isLoading = true
        errorMessage = nil

        // Create placeholder for assistant response
        let assistantMessage = ChatMessage.assistant("", isStreaming: true)
        messages.append(assistantMessage)
        let assistantIndex = messages.count - 1

        do {
            let stream = try await llmService.generateResponseStream(for: formatPrompt(trimmedInput))

            for try await token in stream {
                messages[assistantIndex].content += token
            }

            // Mark as complete
            messages[assistantIndex].isStreaming = false
        } catch {
            // Remove empty assistant message on error
            if messages[assistantIndex].content.isEmpty {
                messages.remove(at: assistantIndex)
            } else {
                messages[assistantIndex].isStreaming = false
            }
            errorMessage = error.localizedDescription
        }

        isLoading = false
    }

    /// Clear all messages
    func clearChat() {
        messages.removeAll()
        errorMessage = nil
    }

    /// Dismiss error message
    func dismissError() {
        errorMessage = nil
    }

    // MARK: - Private Methods

    /// Copy model from bundle to writable location (required for XNNPack cache)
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

        // Copy if not already present
        if !fileManager.fileExists(atPath: destinationPath) {
            try fileManager.copyItem(atPath: bundlePath, toPath: destinationPath)
        }

        return destinationPath
    }

    /// Format the prompt with chat context for better responses
    private func formatPrompt(_ userInput: String) -> String {
        // For Gemma instruction-tuned models, use the appropriate format
        // Keep it simple - just the user's input for now
        // Can be extended to include conversation history if needed
        return "<start_of_turn>user\n\(userInput)<end_of_turn>\n<start_of_turn>model\n"
    }
}
