//
//  GemmaService.swift
//  gemma
//
//  This file provides the concrete implementation of LLM inference using
//  the MediaPipe Tasks GenAI framework. It handles model loading, session
//  management, and response generation with proper thread synchronization.
//

import Foundation
import UIKit
@preconcurrency import MediaPipeTasksGenAI

// MARK: - GemmaService

/// Provides on-device language model inference using MediaPipe.
///
/// This service manages the lifecycle of an LLM inference session including
/// model loading, response generation, and resource cleanup. It implements
/// the `LLMServiceProtocol` to allow for dependency injection and testing.
///
/// Thread Safety:
/// - Uses `NSLock` to protect shared state access
/// - Uses `DispatchSemaphore` to serialize inference requests
/// - Runs GPU operations on a dedicated dispatch queue
///
/// Usage:
/// ```swift
/// let service = GemmaService()
/// try await service.loadModel(with: configuration)
/// let response = try await service.generateResponse(for: "Hello")
/// ```
final class GemmaService: LLMServiceProtocol {
    
    // MARK: - Properties
    
    /// The active inference engine instance
    private var inference: LlmInference?
    
    /// Current configuration used for inference sessions
    private var configuration: LLMConfiguration?
    
    /// Lock for thread-safe access to inference and configuration
    private let lock = NSLock()
    
    /// Dedicated queue for GPU inference operations
    /// Uses userInteractive QoS for responsive UI feedback
    private let gpuQueue = DispatchQueue(label: "com.gemma.gpu", qos: .userInteractive)
    
    /// Semaphore limiting concurrent inference to one request at a time
    /// MediaPipe does not support concurrent inference sessions
    private let inferenceSemaphore = DispatchSemaphore(value: 1)
    
    // MARK: - LLMServiceProtocol
    
    var isModelLoaded: Bool {
        get async {
            lock.withLock { inference != nil }
        }
    }
    
    /// Loads the language model from disk with the specified configuration.
    ///
    /// This method initializes the MediaPipe inference engine with the model
    /// file and configuration options. The model must be a GPU-compatible
    /// binary format (.bin file).
    ///
    /// - Parameter configuration: Settings for model loading and inference
    /// - Throws: `LLMError.invalidConfiguration` if model path is empty
    /// - Throws: `LLMError.modelLoadFailed` if model file is missing or invalid
    func loadModel(with configuration: LLMConfiguration) async throws {
        guard !configuration.modelPath.isEmpty else {
            throw LLMError.invalidConfiguration
        }
        
        guard FileManager.default.fileExists(atPath: configuration.modelPath) else {
            throw LLMError.modelLoadFailed("Model file not found at: \(configuration.modelPath)")
        }
        
        do {
            let options = LlmInference.Options(modelPath: configuration.modelPath)
            options.maxTokens = configuration.maxTokens
            options.maxTopk = configuration.topK
            
            let loadedInference = try LlmInference(options: options)
            
            lock.withLock {
                self.inference = loadedInference
                self.configuration = configuration
            }
        } catch {
            throw LLMError.modelLoadFailed(error.localizedDescription)
        }
    }
    
    /// Generates a complete response for the given prompt.
    ///
    /// This method blocks until the full response is generated. For long
    /// responses, consider using `generateResponseStream` instead.
    ///
    /// - Parameter prompt: The formatted input text to send to the model
    /// - Returns: The complete generated response text
    /// - Throws: `LLMError.modelNotLoaded` if model is not loaded
    /// - Throws: `LLMError.inferenceError` if generation fails
    func generateResponse(for prompt: String) async throws -> String {
        let (inference, config) = lock.withLock { (self.inference, self.configuration) }
        
        guard let inference, let config else {
            throw LLMError.modelNotLoaded
        }
        
        return try await withCheckedThrowingContinuation { continuation in
            gpuQueue.async { [self] in
                // Acquire exclusive access to inference engine
                inferenceSemaphore.wait()
                
                // Register background task to maintain GPU permissions when app is backgrounded
                var backgroundTask: UIBackgroundTaskIdentifier = .invalid
                backgroundTask = UIApplication.shared.beginBackgroundTask {
                    UIApplication.shared.endBackgroundTask(backgroundTask)
                    backgroundTask = .invalid
                }
                
                defer {
                    inferenceSemaphore.signal()
                    if backgroundTask != .invalid {
                        UIApplication.shared.endBackgroundTask(backgroundTask)
                    }
                }
                
                do {
                    let sessionOptions = LlmInference.Session.Options()
                    sessionOptions.topk = config.topK
                    sessionOptions.temperature = config.temperature
                    sessionOptions.randomSeed = config.randomSeed
                    
                    let session = try LlmInference.Session(llmInference: inference, options: sessionOptions)
                    try session.addQueryChunk(inputText: prompt)
                    let response = try session.generateResponse()
                    continuation.resume(returning: response)
                } catch {
                    continuation.resume(throwing: LLMError.inferenceError(error.localizedDescription))
                }
            }
        }
    }
    
    /// Generates a streaming response for the given prompt.
    ///
    /// Returns an async stream that yields response tokens as they are generated.
    /// Note: Current implementation yields the complete response as a single token
    /// due to MediaPipe API limitations.
    ///
    /// - Parameter prompt: The formatted input text to send to the model
    /// - Returns: An async stream of response tokens
    /// - Throws: `LLMError.modelNotLoaded` if model is not loaded
    func generateResponseStream(for prompt: String) async throws -> AsyncThrowingStream<String, Error> {
        let (inference, config) = lock.withLock { (self.inference, self.configuration) }
        
        guard let inference, let config else {
            throw LLMError.modelNotLoaded
        }
        
        return AsyncThrowingStream { continuation in
            self.gpuQueue.async { [self] in
                // Acquire exclusive access to inference engine
                inferenceSemaphore.wait()
                
                // Register background task to maintain GPU permissions
                var backgroundTask: UIBackgroundTaskIdentifier = .invalid
                backgroundTask = UIApplication.shared.beginBackgroundTask {
                    UIApplication.shared.endBackgroundTask(backgroundTask)
                    backgroundTask = .invalid
                }
                
                defer {
                    inferenceSemaphore.signal()
                    if backgroundTask != .invalid {
                        UIApplication.shared.endBackgroundTask(backgroundTask)
                    }
                }
                
                do {
                    let sessionOptions = LlmInference.Session.Options()
                    sessionOptions.topk = config.topK
                    sessionOptions.temperature = config.temperature
                    sessionOptions.randomSeed = config.randomSeed
                    
                    let session = try LlmInference.Session(llmInference: inference, options: sessionOptions)
                    try session.addQueryChunk(inputText: prompt)
                    let response = try session.generateResponse()
                    
                    continuation.yield(response)
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: LLMError.inferenceError(error.localizedDescription))
                }
            }
        }
    }
    
    /// Unloads the model and releases associated resources.
    ///
    /// Call this method when the model is no longer needed to free memory.
    /// After calling this method, `isModelLoaded` will return false.
    func unloadModel() async {
        lock.withLock {
            inference = nil
            configuration = nil
        }
    }
}
