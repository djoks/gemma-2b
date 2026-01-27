//
//  SourceCitationView.swift
//  gemma
//
//  Component to display source citations from RAG retrieval
//

import SwiftUI

/// View to display source citations under assistant messages
struct SourceCitationView: View {
    let sources: [RetrievedChunk]
    @State private var isExpanded: Bool = false

    var body: some View {
        if !sources.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                // Header button to expand/collapse
                Button(action: { withAnimation { isExpanded.toggle() } }) {
                    HStack(spacing: 6) {
                        Image(systemName: "doc.text.magnifyingglass")
                            .font(.caption)
                        Text("\(sources.count) source\(sources.count == 1 ? "" : "s")")
                            .font(.caption)
                            .fontWeight(.medium)
                        Spacer()
                        Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                            .font(.caption2)
                    }
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Color(.systemGray6))
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                }
                .buttonStyle(.plain)

                // Expanded sources list
                if isExpanded {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(sources) { source in
                            SourceItemView(source: source)
                        }
                    }
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
        }
    }
}

/// Individual source item view
struct SourceItemView: View {
    let source: RetrievedChunk
    @State private var isContentExpanded: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            // Source header
            HStack {
                Image(systemName: "doc.fill")
                    .font(.caption2)
                    .foregroundStyle(.blue)

                Text(source.documentName)
                    .font(.caption)
                    .fontWeight(.medium)
                    .lineLimit(1)

                Spacer()

                // Relevance score
                Text(String(format: "%.0f%%", source.similarityScore * 100))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color(.systemGray5))
                    .clipShape(Capsule())
            }

            // Preview of content (truncated)
            if !source.content.isEmpty {
                Button(action: { withAnimation { isContentExpanded.toggle() } }) {
                    Text(source.content)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(isContentExpanded ? nil : 2)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(10)
        .background(Color(.systemGray6).opacity(0.5))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }
}

/// Compact version of source citation for inline display
struct CompactSourceCitationView: View {
    let sources: [RetrievedChunk]

    var body: some View {
        if !sources.isEmpty {
            HStack(spacing: 4) {
                Image(systemName: "link")
                    .font(.caption2)

                Text(uniqueDocumentNames.joined(separator: ", "))
                    .font(.caption2)
                    .lineLimit(1)
            }
            .foregroundStyle(.secondary)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Color(.systemGray6))
            .clipShape(Capsule())
        }
    }

    private var uniqueDocumentNames: [String] {
        Array(Set(sources.map { $0.documentName })).sorted()
    }
}

#Preview("Source Citation") {
    let mockSources = [
        RetrievedChunk(
            chunk: DocumentChunk(
                documentId: UUID(),
                content: "This is a sample chunk of text that was retrieved from the document. It contains relevant information about the topic.",
                position: 0,
                metadata: ChunkMetadata(
                    documentName: "Sample Document.pdf",
                    pageNumber: 1,
                    startOffset: 0,
                    endOffset: 100
                )
            ),
            similarityScore: 0.92
        ),
        RetrievedChunk(
            chunk: DocumentChunk(
                documentId: UUID(),
                content: "Another chunk with different content that also matches the query reasonably well.",
                position: 1,
                metadata: ChunkMetadata(
                    documentName: "Another Doc.txt",
                    pageNumber: nil,
                    startOffset: 200,
                    endOffset: 300
                )
            ),
            similarityScore: 0.78
        )
    ]

    VStack(alignment: .leading, spacing: 20) {
        SourceCitationView(sources: mockSources)
        Divider()
        CompactSourceCitationView(sources: mockSources)
    }
    .padding()
}
