//
//  LLMServiceProtocol.swift
//  gemma
//
//  Service protocol for LLM inference - follows Interface Segregation Principle
//

import Foundation

/// Errors that can occur during LLM operations
enum LLMError: LocalizedError {
    case modelNotLoaded
    case modelLoadFailed(String)
    case inferenceError(String)
    case invalidConfiguration

    var errorDescription: String? {
        switch self {
        case .modelNotLoaded:
            return "Model is not loaded. Please load the model first."
        case .modelLoadFailed(let reason):
            return "Failed to load model: \(reason)"
        case .inferenceError(let reason):
            return "Inference error: \(reason)"
        case .invalidConfiguration:
            return "Invalid configuration provided."
        }
    }
}

/// Protocol defining LLM service capabilities
/// Follows Dependency Inversion Principle - depend on abstractions, not concretions
protocol LLMServiceProtocol: AnyObject {
    /// Whether the model is currently loaded and ready for inference
    var isModelLoaded: Bool { get async }

    /// Load the LLM model with the given configuration
    /// - Parameter configuration: The configuration for the model
    func loadModel(with configuration: LLMConfiguration) async throws

    /// Generate a response for the given prompt (non-streaming)
    /// - Parameter prompt: The input prompt
    /// - Returns: The generated response
    func generateResponse(for prompt: String) async throws -> String

    /// Generate a response for the given prompt with streaming
    /// - Parameter prompt: The input prompt
    /// - Returns: An async stream of response tokens
    func generateResponseStream(for prompt: String) async throws -> AsyncThrowingStream<String, Error>

    /// Unload the model and free resources
    func unloadModel() async
}
