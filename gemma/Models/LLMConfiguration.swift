//
//  LLMConfiguration.swift
//  gemma
//
//  This file defines the configuration model for language model inference.
//  It encapsulates all parameters needed to initialize and run inference
//  sessions with the on-device model.
//

import Foundation

// MARK: - LLMConfiguration

/// Configuration settings for language model inference.
///
/// This struct contains all parameters required to load and configure
/// the inference engine. Values are immutable after initialization
/// to ensure thread safety during inference.
///
/// Parameters:
/// - `maxTokens`: Controls the context window size (input + output combined).
///   Higher values allow longer conversations but require more memory.
/// - `topK`: Limits sampling to the K most probable tokens. Lower values
///   produce more focused responses, higher values add variety.
/// - `temperature`: Controls randomness in token selection. Range 0.0-2.0.
///   Lower values are more deterministic, higher values more creative.
/// - `randomSeed`: When non-zero, produces reproducible outputs for testing.
struct LLMConfiguration: Sendable {
    
    /// Path to the model binary file on disk
    let modelPath: String
    
    /// Maximum number of tokens for input and output combined
    /// Default: 2048 (balanced memory usage vs context length)
    let maxTokens: Int
    
    /// Top-k sampling parameter constraining token selection
    /// Default: 40
    let topK: Int
    
    /// Temperature for controlling output randomness
    /// Range: 0.0 (deterministic) to 2.0 (highly random)
    /// Default: 0.8
    let temperature: Float
    
    /// Random seed for reproducible outputs
    /// Use 0 for random behavior, any other value for reproducibility
    let randomSeed: Int
    
    /// Default configuration with balanced settings for mobile devices.
    ///
    /// Uses 2048 max tokens as a balance between context length and
    /// memory constraints on iOS devices.
    static var `default`: LLMConfiguration {
        LLMConfiguration(
            modelPath: "",
            maxTokens: 2048,
            topK: 40,
            temperature: 0.8,
            randomSeed: 0
        )
    }
    
    /// Creates a configuration with default parameters for the given model path.
    ///
    /// - Parameter modelPath: Absolute path to the model binary file
    /// - Returns: A configuration ready for model loading
    static func with(modelPath: String) -> LLMConfiguration {
        LLMConfiguration(
            modelPath: modelPath,
            maxTokens: 2048,
            topK: 40,
            temperature: 0.8,
            randomSeed: 0
        )
    }
}
