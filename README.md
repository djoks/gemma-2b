# Gemma iOS

A native iOS chat application powered by Google's Gemma 2B language model, running entirely on-device for complete privacy and offline capability.

## Features

- **100% Offline** - All AI processing happens locally on your device
- **Privacy-First** - No data leaves your device, no internet required after setup
- **Streaming Responses** - Real-time token-by-token response generation
- **Native iOS Experience** - Built with SwiftUI for a smooth, responsive interface
- **Animated UI** - Typing indicators with smooth bouncing dot animations
- **Clean Architecture** - MVVM pattern with protocol-oriented service layer

## Requirements

| Requirement | Version |
|-------------|---------|
| iOS | 17.0+ |
| Xcode | 15.0+ |
| CocoaPods | Latest |
| Device | Physical iOS device (iPhone/iPad) |

> **Note:** Simulator support is limited due to GPU acceleration requirements. A physical device is strongly recommended.

## Quick Start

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

## Architecture

This project follows **MVVM (Model-View-ViewModel)** architecture with a **Service Pattern** for clean separation of concerns.

```
gemma/
├── gemmaApp.swift              # App entry point
│
├── Models/
│   ├── ChatMessage.swift       # Chat message domain model
│   └── LLMConfiguration.swift  # Inference configuration
│
├── Services/
│   ├── LLMServiceProtocol.swift # Service interface (abstraction)
│   └── GemmaService.swift       # MediaPipe implementation
│
├── ViewModels/
│   └── ChatViewModel.swift      # Chat presentation logic
│
└── Views/
    ├── ChatView.swift           # Main chat interface
    └── Components/
        └── MessageBubbleView.swift  # Reusable message bubble
```

### Design Principles

| Principle | Implementation |
|-----------|----------------|
| **Single Responsibility** | Each class has one reason to change |
| **Open/Closed** | Protocol-based service allows extension without modification |
| **Dependency Inversion** | ViewModel depends on `LLMServiceProtocol`, not `GemmaService` |
| **DRY** | `MessageBubbleView` reused for all message types |
| **KISS** | Simple, focused components with minimal complexity |

### Data Flow

```
User Input → ChatView → ChatViewModel → LLMServiceProtocol → GemmaService → MediaPipe
                ↑                                                              ↓
            UI Updates ← @Observable State ← Response Stream ← LlmInference.Session
```

## Configuration

### Model Parameters

Configure inference behavior in `LLMConfiguration.swift`:

| Parameter | Default | Range | Description |
|-----------|---------|-------|-------------|
| `maxTokens` | 1024 | 1-4096 | Maximum tokens for input + output combined |
| `topK` | 40 | 1-100 | Number of top tokens to consider for sampling |
| `temperature` | 0.8 | 0.0-2.0 | Randomness of output (lower = more deterministic) |
| `randomSeed` | 0 | Any | Seed for reproducible outputs (0 = random) |

### Prompt Format

The app uses Gemma's instruction-tuned format:

```
<start_of_turn>user
{user_message}<end_of_turn>
<start_of_turn>model
```

## API Reference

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
    var messages: [ChatMessage]      // All chat messages
    var isLoading: Bool              // Whether a response is being generated
    var isModelLoaded: Bool          // Whether the model is ready
    var inputText: String            // Current user input
    var errorMessage: String?        // Current error (if any)

    func loadModel() async           // Load the Gemma model
    func sendMessage() async         // Send current input and get response
    func clearChat()                 // Clear all messages
    func dismissError()              // Dismiss current error
}
```

### ChatMessage

Domain model for messages:

```swift
struct ChatMessage: Identifiable, Sendable {
    let id: UUID
    let role: MessageRole           // .user or .assistant
    var content: String             // Message text
    let timestamp: Date
    var isStreaming: Bool           // Whether still receiving tokens

    static func user(_ content: String) -> ChatMessage
    static func assistant(_ content: String, isStreaming: Bool) -> ChatMessage
}
```

## Supported Models

| Model | File Format | Size | Performance |
|-------|-------------|------|-------------|
| Gemma-2 2B IT GPU INT8 | `.bin` | ~1.5 GB | Recommended |
| Gemma-2 2B IT GPU INT4 | `.bin` | ~0.8 GB | Faster, lower quality |
| Gemma 2B IT | `.bin` | ~1.3 GB | Supported |

> **Important:** Only GPU variants (`.bin` format) are supported. CPU variants (`.task` format) are not compatible.

## Troubleshooting

### "No such module 'MediaPipeTasksGenAI'"

**Cause:** Opened `.xcodeproj` instead of `.xcworkspace`

**Solution:**
```bash
# Close Xcode, then:
open gemma.xcworkspace
```

### "Model file not found in bundle"

**Cause:** Model file not added to the Xcode target

**Solution:**
1. Select the `.bin` file in Xcode
2. In the File Inspector, check **"Target Membership: gemma"**

### "XNNPack weight cache could not be saved"

**Cause:** App bundle is read-only

**Solution:** This is handled automatically. The app copies the model to the Caches directory on first launch.

### "Response generation is already in progress"

**Cause:** MediaPipe doesn't support concurrent inference

**Solution:** This is handled automatically with a serial dispatch queue. If you still see this error, restart the app.

### Developer Certificate Not Trusted

**Cause:** Free Apple Developer account requires manual trust

**Solution:**
1. Go to **Settings > General > VPN & Device Management**
2. Tap your developer certificate
3. Tap **"Trust"**

> Note: This is required each time you reinstall with a free developer account.

### App Crashes on Launch (Simulator)

**Cause:** MediaPipe requires GPU acceleration

**Solution:** Use a physical iOS device instead of the simulator.

## Performance Tips

1. **First Launch:** Model loading takes 5-15 seconds on first launch as XNNPack creates optimized caches
2. **Subsequent Launches:** Model loads faster (~3-5 seconds) using cached data
3. **Memory:** The model uses ~2-3 GB RAM during inference
4. **Battery:** Extended use may drain battery due to GPU usage

## Customization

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
let mockService = MockLLMService()
let viewModel = ChatViewModel(llmService: mockService)

// Or use a different LLM backend
let cloudService = CloudLLMService()
let viewModel = ChatViewModel(llmService: cloudService)
```

## Dependencies

| Package | Version | Purpose |
|---------|---------|---------|
| MediaPipeTasksGenAI | Latest | LLM inference framework |
| MediaPipeTasksGenAIC | Latest | C bindings for MediaPipe |

## License

This project is provided as-is for educational purposes.

### Third-Party Licenses

- **MediaPipe**: Apache License 2.0
- **Gemma Model**: [Gemma Terms of Use](https://ai.google.dev/gemma/terms)

## Acknowledgments

- [Google MediaPipe](https://developers.google.com/mediapipe) for the LLM inference framework
- [Google Gemma](https://ai.google.dev/gemma) for the open-weights language model
