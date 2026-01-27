//
//  ChatView.swift
//  gemma
//
//  Main chat interface view
//

import SwiftUI
import UniformTypeIdentifiers

/// Main chat interface for interacting with Gemma
struct ChatView: View {
    @State private var viewModel = ChatViewModel()
    @FocusState private var isInputFocused: Bool
    @State private var isShowingFilePicker = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if !viewModel.isModelLoaded {
                    modelLoadingView
                } else {
                    chatContent
                }
            }
            .navigationTitle("Gemma")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    if viewModel.isModelLoaded && !viewModel.messages.isEmpty {
                        Button("Clear", action: viewModel.clearChat)
                    }
                }
            }
            .fileImporter(
                isPresented: $isShowingFilePicker,
                allowedContentTypes: [.pdf, .plainText, UTType(filenameExtension: "md") ?? .plainText],
                allowsMultipleSelection: false
            ) { result in
                handleFileImport(result)
            }
            .alert("Error", isPresented: .init(
                get: { viewModel.errorMessage != nil },
                set: { if !$0 { viewModel.dismissError() } }
            )) {
                Button("OK", role: .cancel, action: viewModel.dismissError)
            } message: {
                Text(viewModel.errorMessage ?? "")
            }
            .task {
                await viewModel.loadModel()
            }
        }
    }

    // MARK: - Subviews

    private var modelLoadingView: some View {
        VStack(spacing: 20) {
            Spacer()

            if viewModel.isLoading {
                ProgressView()
                    .scaleEffect(1.5)
                Text("Loading Gemma model...")
                    .font(.headline)
                    .foregroundStyle(.secondary)
                Text("This may take a moment")
                    .font(.subheadline)
                    .foregroundStyle(.tertiary)
            } else if viewModel.errorMessage != nil {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 50))
                    .foregroundStyle(.orange)
                Text("Failed to load model")
                    .font(.headline)
                Button("Retry") {
                    Task { await viewModel.loadModel() }
                }
                .buttonStyle(.borderedProminent)
            }

            Spacer()
        }
        .frame(maxWidth: .infinity)
    }

    private var chatContent: some View {
        VStack(spacing: 0) {
            // Attached document banner
            if viewModel.hasAttachedDocument {
                attachedDocumentBanner
            }

            messagesList
            inputBar
        }
    }

    private var attachedDocumentBanner: some View {
        HStack(spacing: 8) {
            Image(systemName: "doc.fill")
                .font(.caption)
                .foregroundStyle(.blue)

            Text(viewModel.attachedDocumentName ?? "Document")
                .font(.caption)
                .fontWeight(.medium)
                .lineLimit(1)

            Spacer()

            Button(action: viewModel.removeAttachedDocument) {
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(Color.blue.opacity(0.1))
    }

    private var messagesList: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 12) {
                    if viewModel.messages.isEmpty {
                        emptyStateView
                    } else {
                        ForEach(viewModel.messages) { message in
                            MessageBubbleView(message: message)
                                .id(message.id)
                        }
                    }
                }
                .padding()
            }
            .onChange(of: viewModel.messages.count) { _, _ in
                scrollToBottom(proxy: proxy)
            }
            .onChange(of: viewModel.messages.last?.content) { _, _ in
                scrollToBottom(proxy: proxy)
            }
        }
    }

    private func scrollToBottom(proxy: ScrollViewProxy) {
        if let lastMessage = viewModel.messages.last {
            withAnimation(.easeOut(duration: 0.2)) {
                proxy.scrollTo(lastMessage.id, anchor: .bottom)
            }
        }
    }

    private var emptyStateView: some View {
        VStack(spacing: 16) {
            Spacer()
                .frame(height: 100)

            Image(systemName: "bubble.left.and.bubble.right")
                .font(.system(size: 60))
                .foregroundStyle(.tertiary)

            Text("Start a conversation")
                .font(.title2)
                .fontWeight(.medium)

            Text("Ask Gemma anything. Tap + to attach a document for questions about its content.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)
        }
    }

    private var inputBar: some View {
        HStack(spacing: 8) {
            // Plus button for attaching documents
            Button(action: { isShowingFilePicker = true }) {
                Image(systemName: viewModel.hasAttachedDocument ? "doc.fill" : "plus.circle.fill")
                    .font(.system(size: 24))
                    .foregroundStyle(viewModel.hasAttachedDocument ? .blue : .gray)
            }
            .disabled(viewModel.isProcessingDocument)

            // Text input
            TextField("Message", text: $viewModel.inputText, axis: .vertical)
                .textFieldStyle(.plain)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(Color(.systemGray6))
                .clipShape(RoundedRectangle(cornerRadius: 20))
                .lineLimit(1...5)
                .focused($isInputFocused)
                .onSubmit { sendMessage() }

            // Send button
            Button(action: sendMessage) {
                Image(systemName: "arrow.up.circle.fill")
                    .font(.system(size: 28))
                    .foregroundStyle(canSend ? .blue : .gray)
            }
            .disabled(!canSend)
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
        .background(.bar)
    }

    // MARK: - Computed Properties

    private var canSend: Bool {
        !viewModel.inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        !viewModel.isLoading &&
        viewModel.isModelLoaded
    }

    // MARK: - Actions

    private func sendMessage() {
        guard canSend else { return }
        isInputFocused = false
        Task { await viewModel.sendMessage() }
    }

    private func handleFileImport(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            if let url = urls.first {
                Task { await viewModel.attachDocument(from: url) }
            }
        case .failure(let error):
            viewModel.setError(error.localizedDescription)
        }
    }
}

#Preview {
    ChatView()
}
