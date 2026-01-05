//
//  GemmaService.swift
//  gemma
//
//  Concrete implementation of LLMServiceProtocol using MediaPipe
//

import Foundation
@preconcurrency import MediaPipeTasksGenAI

/// Service for running Gemma model inference using MediaPipe
/// Implements Single Responsibility Principle - only handles LLM inference
final class GemmaService: LLMServiceProtocol {
    private var inference: LlmInference?
    private var configuration: LLMConfiguration?
    private let lock = NSLock()
    private let inferenceQueue = DispatchQueue(label: "com.gemma.inference", qos: .userInitiated)

    var isModelLoaded: Bool {
        get async {
            lock.withLock { inference != nil }
        }
    }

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

    func generateResponse(for prompt: String) async throws -> String {
        let (inference, config) = lock.withLock { (self.inference, self.configuration) }

        guard let inference, let config else {
            throw LLMError.modelNotLoaded
        }

        return try await withCheckedThrowingContinuation { continuation in
            // Use global queue to avoid blocking, but serialize via inferenceQueue.sync inside
            DispatchQueue.global(qos: .userInitiated).async { [self] in
                // This sync call ensures we wait for any previous inference to complete
                inferenceQueue.sync {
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
    }

    func generateResponseStream(for prompt: String) async throws -> AsyncThrowingStream<String, Error> {
        let (inference, config) = lock.withLock { (self.inference, self.configuration) }

        guard let inference, let config else {
            throw LLMError.modelNotLoaded
        }

        return AsyncThrowingStream { continuation in
            // Use global queue to avoid blocking main, but serialize via inferenceQueue.sync inside
            DispatchQueue.global(qos: .userInitiated).async { [self] in
                // This sync call ensures we wait for any previous inference to complete
                inferenceQueue.sync {
                    do {
                        let sessionOptions = LlmInference.Session.Options()
                        sessionOptions.topk = config.topK
                        sessionOptions.temperature = config.temperature
                        sessionOptions.randomSeed = config.randomSeed

                        let session = try LlmInference.Session(llmInference: inference, options: sessionOptions)
                        try session.addQueryChunk(inputText: prompt)

                        // Use synchronous method - blocks until complete
                        let response = try session.generateResponse()

                        // Yield the complete response
                        continuation.yield(response)
                        continuation.finish()
                    } catch {
                        continuation.finish(throwing: LLMError.inferenceError(error.localizedDescription))
                    }
                }
            }
        }
    }

    func unloadModel() async {
        lock.withLock {
            inference = nil
            configuration = nil
        }
    }
}
