//
//  DocumentsView.swift
//  gemma
//
//  Document library view for managing RAG documents
//

import SwiftUI
import UniformTypeIdentifiers

/// View for managing documents in the RAG system
struct DocumentsView: View {
    @State private var viewModel: DocumentsViewModel
    @State private var isImportingDocument = false
    @State private var showingDeleteConfirmation = false
    @State private var documentToDelete: Document?

    init(ragService: RAGServiceProtocol) {
        _viewModel = State(initialValue: DocumentsViewModel(ragService: ragService))
    }

    var body: some View {
        NavigationStack {
            Group {
                if viewModel.isLoading && viewModel.documents.isEmpty {
                    loadingView
                } else if viewModel.documents.isEmpty {
                    emptyStateView
                } else {
                    documentsList
                }
            }
            .navigationTitle("Documents")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(action: { isImportingDocument = true }) {
                        Image(systemName: "plus")
                    }
                }
            }
            .fileImporter(
                isPresented: $isImportingDocument,
                allowedContentTypes: DocumentsViewModel.supportedFileTypes,
                allowsMultipleSelection: false
            ) { result in
                handleFileImport(result)
            }
            .alert("Delete Document", isPresented: $showingDeleteConfirmation) {
                Button("Cancel", role: .cancel) {
                    documentToDelete = nil
                }
                Button("Delete", role: .destructive) {
                    if let document = documentToDelete {
                        Task { await viewModel.deleteDocument(document) }
                    }
                    documentToDelete = nil
                }
            } message: {
                Text("Are you sure you want to delete this document? This will also remove it from the knowledge base.")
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
                await viewModel.loadDocuments()
            }
        }
    }

    // MARK: - Subviews

    private var loadingView: some View {
        VStack(spacing: 16) {
            ProgressView()
            Text("Loading documents...")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }

    private var emptyStateView: some View {
        VStack(spacing: 20) {
            Spacer()

            Image(systemName: "doc.text.magnifyingglass")
                .font(.system(size: 60))
                .foregroundStyle(.tertiary)

            Text("No Documents")
                .font(.title2)
                .fontWeight(.medium)

            Text("Import PDF or text files to enable RAG.\nGemma will use these documents to answer your questions.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)

            Button(action: { isImportingDocument = true }) {
                Label("Import Document", systemImage: "plus.circle.fill")
            }
            .buttonStyle(.borderedProminent)

            Spacer()
        }
    }

    private var documentsList: some View {
        List {
            // Stats section
            Section {
                statsView
            }

            // Documents section
            Section("Documents") {
                ForEach(viewModel.documents) { document in
                    DocumentRowView(
                        document: document,
                        onDelete: {
                            documentToDelete = document
                            showingDeleteConfirmation = true
                        },
                        onRetry: {
                            Task { await viewModel.retryProcessing(document) }
                        }
                    )
                }
            }
        }
        .refreshable {
            await viewModel.loadDocuments()
        }
    }

    private var statsView: some View {
        HStack(spacing: 20) {
            StatItemView(
                title: "Documents",
                value: "\(viewModel.readyDocumentsCount)",
                icon: "doc.fill",
                color: .blue
            )

            Divider()
                .frame(height: 40)

            StatItemView(
                title: "Chunks",
                value: "\(viewModel.totalChunksIndexed)",
                icon: "square.split.2x2.fill",
                color: .green
            )
        }
        .padding(.vertical, 4)
    }

    // MARK: - Actions

    private func handleFileImport(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            if let url = urls.first {
                Task { await viewModel.importDocument(from: url) }
            }
        case .failure(let error):
            viewModel.setError(error.localizedDescription)
        }
    }
}

/// Helper view for stats display
struct StatItemView: View {
    let title: String
    let value: String
    let icon: String
    let color: Color

    var body: some View {
        VStack(spacing: 4) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.caption)
                    .foregroundStyle(color)
                Text(value)
                    .font(.title2)
                    .fontWeight(.semibold)
            }
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }
}

#Preview {
    DocumentsView(ragService: RAGService())
}
