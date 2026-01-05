//
//  LLMConfiguration.swift
//  gemma
//
//  Configuration model for LLM inference settings
//

import Foundation

/// Configuration for LLM model inference
struct LLMConfiguration: Sendable {
    /// Path to the model file
    let modelPath: String

    /// Maximum number of tokens (input + output combined)
    let maxTokens: Int

    /// Top-k sampling parameter (constrains to top-k probable tokens)
    let topK: Int

    /// Temperature for randomness (higher = more creative)
    let temperature: Float

    /// Random seed for reproducibility (0 = random each time)
    let randomSeed: Int

    /// Default configuration with sensible defaults for Gemma 2B
    static var `default`: LLMConfiguration {
        LLMConfiguration(
            modelPath: "",
            maxTokens: 1024,
            topK: 40,
            temperature: 0.8,
            randomSeed: 0
        )
    }

    /// Create configuration with a specific model path
    /// - Parameter modelPath: Path to the .bin model file
    /// - Returns: Configuration with default parameters
    static func with(modelPath: String) -> LLMConfiguration {
        LLMConfiguration(
            modelPath: modelPath,
            maxTokens: 1024,
            topK: 40,
            temperature: 0.8,
            randomSeed: 0
        )
    }
}
