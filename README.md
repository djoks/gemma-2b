# Gemma iOS

A native iOS chat application powered by Google's Gemma 2B language model, running entirely on-device for complete privacy and offline capability. Upload documents, ask questions, and get AI-powered answers—all without an internet connection.

## ✨ Features

### Core Capabilities
- **100% Offline** — All AI processing happens locally on your device
- **Privacy-First** — No data leaves your device, no internet required after setup
- **Document Intelligence** — Upload PDFs and text files for context-aware conversations
- **Markdown Rendering** — Rich text responses with bold, italic, code, and more
- **Streaming Responses** — Real-time token-by-token response generation

### User Experience
- **Native iOS Design** — Built with SwiftUI for a smooth, responsive interface
- **Animated UI** — Typing indicators with smooth bouncing dot animations
- **Text Selection** — Copy any part of AI responses with native text selection
- **Document Library** — Manage and organize uploaded documents for RAG

### Technical Excellence
- **GPU-Accelerated** — Leverages Metal for fast on-device inference
- **Non-Blocking UI** — Background task architecture keeps the app responsive during inference
- **Clean Architecture** — MVVM pattern with protocol-oriented service layer
- **Actor-Based Concurrency** — Modern Swift concurrency for thread-safe operations

## 📋 Requirements

| Requirement | Version |
|-------------|---------|
| iOS | 17.0+ |
| Xcode | 15.0+ |
| CocoaPods | Latest |
| Device | Physical iOS device (iPhone/iPad) |

> **Note:** Simulator support is limited due to GPU acceleration requirements. A physical device is strongly recommended.

## 🚀 Quick Start

### 1. Clone the Repository

```bash
git clone <repository-url>
cd gemma
```

### 2. Install Dependencies

```bash
pod install
```

### 3. Download the Gemma Model

1. Visit [Kaggle Models - Gemma 2B](https://www.kaggle.com/models/google/gemma-2/tfLite/gemma2-2b-it-gpu-int8)
2. Download `gemma2-2b-it-gpu-int8.bin` (~1.5 GB)
3. Add to Xcode project:
   - Drag the `.bin` file into the `gemma` folder in Xcode
   - Check **"Copy items if needed"**
   - Ensure **"Add to targets: gemma"** is selected

### 4. Open the Workspace

```bash
open gemma.xcworkspace
```

> **Important:** Always use `.xcworkspace`, not `.xcodeproj`. The project won't compile otherwise.

### 5. Build and Run

1. Select your physical iOS device as the target
2. Build and run (Cmd + R)
3. On first launch, trust the developer certificate:
   - Go to **Settings > General > VPN & Device Management**
   - Tap your developer certificate and select **Trust**

## 📖 Usage

### Basic Chat
Simply type your message and tap send. The AI will generate a response using the Gemma 2B model running entirely on your device.

### Document-Powered Conversations
1. Tap the **document icon** in the chat input area
2. Select a PDF or text file from your device
3. The document content appears as context above the chat
4. Ask questions about the document—Gemma will use it as reference

### Supported Document Types
| Format | Extensions |
|--------|------------|
| PDF | `.pdf` |
| Plain Text | `.txt` |
| Markdown | `.md`, `.markdown` |

## 🏗️ Architecture

This project follows **MVVM (Model-View-ViewModel)** architecture with a **Service Pattern** for clean separation of concerns.

```
gemma/
├── gemmaApp.swift                  # App entry point
├── gemma.entitlements              # App sandbox permissions
│
├── Models/
│   ├── ChatMessage.swift           # Chat message domain model
│   ├── Document.swift              # Document metadata model
│   └── LLMConfiguration.swift      # Inference configuration
│
├── Services/
│   ├── LLMServiceProtocol.swift    # LLM service interface
│   ├── GemmaService.swift          # MediaPipe LLM implementation
│   ├── DocumentService.swift       # Document parsing & storage
│   ├── DocumentServiceProtocol.swift
│   └── RAGService.swift            # Retrieval-augmented generation
│
├── ViewModels/
│   ├── ChatViewModel.swift         # Chat presentation logic
│   └── DocumentsViewModel.swift    # Document library logic
│
└── Views/
    ├── ChatView.swift              # Main chat interface
    ├── DocumentsView.swift         # Document library
    └── Components/
        ├── MessageBubbleView.swift # Message with markdown rendering
        └── DocumentRowView.swift   # Document list item
```

### Design Principles

| Principle | Implementation |
|-----------|----------------|
| **Single Responsibility** | Each class has one reason to change |
| **Open/Closed** | Protocol-based services allow extension without modification |
| **Dependency Inversion** | ViewModels depend on protocols, not concrete implementations |
| **DRY** | `MessageBubbleView` reused for all message types |
| **Actor Isolation** | `InferenceSerializer` actor ensures thread-safe request queuing |

### Data Flow

```
User Input → ChatView → ChatViewModel → LLMServiceProtocol → GemmaService → MediaPipe
                ↑                                                              ↓
            UI Updates ← @Observable State ← Response Stream ← LlmInference.Session
```

### GPU Inference Architecture

The app uses a sophisticated background task architecture to maintain GPU access while keeping the UI responsive:

```swift
// Background queue maintains GPU permissions via UIBackgroundTask
gpuQueue.async {
    var backgroundTask = UIApplication.shared.beginBackgroundTask { ... }
    defer { UIApplication.shared.endBackgroundTask(backgroundTask) }
    
    // GPU inference runs here without blocking main thread
    let response = try session.generateResponse()
}
```

## ⚙️ Configuration

### Model Parameters

Configure inference behavior in `LLMConfiguration.swift`:

| Parameter | Default | Range | Description |
|-----------|---------|-------|-------------|
| `maxTokens` | 2048 | 1-4096 | Maximum tokens for input + output combined |
| `topK` | 40 | 1-100 | Number of top tokens to consider for sampling |
| `temperature` | 0.8 | 0.0-2.0 | Randomness of output (lower = more deterministic) |
| `randomSeed` | 0 | Any | Seed for reproducible outputs (0 = random) |

> **Note:** Higher `maxTokens` values allow longer contexts but increase memory usage. The default of 2048 balances capability with device constraints.

### Document Context Limits

Documents are automatically truncated to ~4000 characters to fit within the model's context window. This is configurable in `ChatViewModel.swift`.

### Prompt Format

The app uses Gemma's instruction-tuned format with optional document context:

```
<start_of_turn>user
I have attached a document for you to reference.

--- DOCUMENT: filename.pdf ---
{document_content}
--- END DOCUMENT ---

Based on the document above, please answer this question:
{user_message}<end_of_turn>
<start_of_turn>model
```

## 📚 API Reference

### LLMServiceProtocol

The core abstraction for LLM services:

```swift
protocol LLMServiceProtocol: AnyObject {
    var isModelLoaded: Bool { get async }
    func loadModel(with configuration: LLMConfiguration) async throws
    func generateResponse(for prompt: String) async throws -> String
    func generateResponseStream(for prompt: String) async throws -> AsyncThrowingStream<String, Error>
    func unloadModel() async
}
```

### ChatViewModel

Main interface for chat functionality:

```swift
@Observable @MainActor
final class ChatViewModel {
    // State
    var messages: [ChatMessage]           // All chat messages
    var isLoading: Bool                   // Whether generating response
    var isModelLoaded: Bool               // Whether model is ready
    var inputText: String                 // Current user input
    var errorMessage: String?             // Current error (if any)
    var attachedDocumentName: String?     // Attached document filename
    var hasAttachedDocument: Bool         // Whether document is attached
    
    // Actions
    func loadModel() async                // Load the Gemma model
    func sendMessage() async              // Send message with optional document context
    func attachDocument(from url: URL) async  // Attach a document
    func removeAttachedDocument()         // Remove attached document
    func clearChat()                      // Clear all messages
}
```

### DocumentService

Document parsing and storage:

```swift
protocol DocumentServiceProtocol {
    func importDocument(from url: URL) async throws -> Document
    func parseDocument(_ document: Document) async throws -> ParsedDocument
    func getAllDocuments() async throws -> [Document]
    func deleteDocument(id: UUID) async throws
}
```

## 📱 Supported Models

| Model | File Format | Size | Performance |
|-------|-------------|------|-------------|
| Gemma-2 2B IT GPU INT8 | `.bin` | ~1.5 GB | Recommended |
| Gemma-2 2B IT GPU INT4 | `.bin` | ~0.8 GB | Faster, lower quality |
| Gemma 2B IT | `.bin` | ~1.3 GB | Supported |

> **Important:** Only GPU variants (`.bin` format) are supported. CPU variants (`.task` format) are not compatible.

## 🔧 Troubleshooting

### "No such module 'MediaPipeTasksGenAI'"

**Cause:** Opened `.xcodeproj` instead of `.xcworkspace`

**Solution:**
```bash
open gemma.xcworkspace
```

### "Model file not found in bundle"

**Cause:** Model file not added to Xcode target

**Solution:**
1. Select the `.bin` file in Xcode
2. In File Inspector, check **"Target Membership: gemma"**

### "Input is too long for the model to process"

**Cause:** Combined input + document exceeds `maxTokens` limit

**Solution:** 
- Reduce document size or ask shorter questions
- Increase `maxTokens` in `LLMConfiguration.swift` (may increase memory usage)

### GPU Permission Error (Background Execution)

**Cause:** iOS restricts GPU access from background threads

**Solution:** This is handled automatically with `UIBackgroundTask`. Ensure the app stays in foreground during inference.

### App Freezes During Response Generation

**Cause:** Older code versions may block the main thread

**Solution:** Ensure `GemmaService.swift` uses the `gpuQueue` with `UIBackgroundTask` pattern for non-blocking inference.

### Developer Certificate Not Trusted

**Solution:**
1. Go to **Settings > General > VPN & Device Management**
2. Tap your developer certificate
3. Tap **"Trust"**

## ⚡ Performance Tips

| Aspect | Details |
|--------|---------|
| **First Launch** | Model loading takes 5-15 seconds as XNNPack creates optimized caches |
| **Subsequent Launches** | Model loads faster (~3-5 seconds) using cached data |
| **Memory Usage** | The model uses ~2-3 GB RAM during inference |
| **Battery** | Extended use may drain battery due to GPU usage |
| **Document Size** | Smaller documents process faster and leave more room for responses |

## 🎨 Customization

### Modifying Markdown Rendering

The app renders markdown in assistant messages using SwiftUI's `AttributedString`. Customize in `MessageBubbleView.swift`:

```swift
private var markdownContent: AttributedString {
    try AttributedString(
        markdown: message.content,
        options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)
    )
}
```

### Adding Conversation History

To include conversation context in prompts, modify `formatPrompt()` in `ChatViewModel.swift`:

```swift
private func formatPrompt(_ userInput: String) -> String {
    var prompt = ""
    
    // Include recent messages for context
    for message in messages.suffix(4) {
        let turn = message.role == .user ? "user" : "model"
        prompt += "<start_of_turn>\(turn)\n\(message.content)<end_of_turn>\n"
    }
    
    prompt += "<start_of_turn>user\n\(userInput)<end_of_turn>\n"
    prompt += "<start_of_turn>model\n"
    
    return prompt
}
```

### Swapping the LLM Service

Thanks to protocol-oriented design, you can easily swap implementations:

```swift
// Use a mock service for testing
let viewModel = ChatViewModel(llmService: MockLLMService())

// Or use a different LLM backend
let viewModel = ChatViewModel(llmService: CloudLLMService())
```

## 📦 Dependencies

| Package | Version | Purpose |
|---------|---------|---------|
| MediaPipeTasksGenAI | Latest | LLM inference framework |
| MediaPipeTasksGenAIC | Latest | C bindings for MediaPipe |

## 📄 License

This project is provided as-is for educational purposes.

### Third-Party Licenses

- **MediaPipe**: Apache License 2.0
- **Gemma Model**: [Gemma Terms of Use](https://ai.google.dev/gemma/terms)

## 🙏 Acknowledgments

- [Google MediaPipe](https://developers.google.com/mediapipe) for the LLM inference framework
- [Google Gemma](https://ai.google.dev/gemma) for the open-weights language model
