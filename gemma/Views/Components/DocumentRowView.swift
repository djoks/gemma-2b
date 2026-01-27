//
//  DocumentRowView.swift
//  gemma
//
//  Document list row component
//

import SwiftUI

/// A row view for displaying a document in a list
struct DocumentRowView: View {
    let document: Document
    let onDelete: () -> Void
    let onRetry: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            // Document type icon
            documentIcon
                .frame(width: 44, height: 44)

            // Document info
            VStack(alignment: .leading, spacing: 4) {
                Text(document.name)
                    .font(.headline)
                    .lineLimit(1)

                HStack(spacing: 8) {
                    statusBadge
                    if document.status == .ready {
                        Text("\(document.chunkCount) chunks")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            Spacer()

            // Actions
            actionButtons
        }
        .padding(.vertical, 8)
    }

    // MARK: - Subviews

    private var documentIcon: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 8)
                .fill(iconBackgroundColor)

            Image(systemName: iconName)
                .font(.title2)
                .foregroundStyle(iconColor)
        }
    }

    private var iconName: String {
        switch document.type {
        case .pdf:
            return "doc.fill"
        case .text:
            return "doc.text.fill"
        case .markdown:
            return "doc.richtext.fill"
        }
    }

    private var iconBackgroundColor: Color {
        switch document.type {
        case .pdf:
            return Color.red.opacity(0.15)
        case .text:
            return Color.blue.opacity(0.15)
        case .markdown:
            return Color.purple.opacity(0.15)
        }
    }

    private var iconColor: Color {
        switch document.type {
        case .pdf:
            return .red
        case .text:
            return .blue
        case .markdown:
            return .purple
        }
    }

    private var statusBadge: some View {
        HStack(spacing: 4) {
            statusIcon
            Text(statusText)
                .font(.caption)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 2)
        .background(statusBackgroundColor)
        .foregroundStyle(statusForegroundColor)
        .clipShape(Capsule())
    }

    @ViewBuilder
    private var statusIcon: some View {
        switch document.status {
        case .pending:
            Image(systemName: "clock")
                .font(.caption2)
        case .processing:
            ProgressView()
                .scaleEffect(0.6)
        case .ready:
            Image(systemName: "checkmark")
                .font(.caption2)
        case .failed:
            Image(systemName: "exclamationmark.triangle")
                .font(.caption2)
        }
    }

    private var statusText: String {
        switch document.status {
        case .pending:
            return "Pending"
        case .processing:
            return "Processing"
        case .ready:
            return "Ready"
        case .failed:
            return "Failed"
        }
    }

    private var statusBackgroundColor: Color {
        switch document.status {
        case .pending:
            return Color.orange.opacity(0.15)
        case .processing:
            return Color.blue.opacity(0.15)
        case .ready:
            return Color.green.opacity(0.15)
        case .failed:
            return Color.red.opacity(0.15)
        }
    }

    private var statusForegroundColor: Color {
        switch document.status {
        case .pending:
            return .orange
        case .processing:
            return .blue
        case .ready:
            return .green
        case .failed:
            return .red
        }
    }

    @ViewBuilder
    private var actionButtons: some View {
        if document.status == .failed {
            Button(action: onRetry) {
                Image(systemName: "arrow.clockwise")
                    .foregroundStyle(.blue)
            }
            .buttonStyle(.plain)
        }

        Button(action: onDelete) {
            Image(systemName: "trash")
                .foregroundStyle(.red)
        }
        .buttonStyle(.plain)
    }
}

#Preview("Ready Document") {
    DocumentRowView(
        document: Document(
            name: "Sample Document.pdf",
            type: .pdf,
            status: .ready,
            chunkCount: 42
        ),
        onDelete: {},
        onRetry: {}
    )
    .padding()
}

#Preview("Processing Document") {
    DocumentRowView(
        document: Document(
            name: "Processing Document.txt",
            type: .text,
            status: .processing
        ),
        onDelete: {},
        onRetry: {}
    )
    .padding()
}

#Preview("Failed Document") {
    DocumentRowView(
        document: Document(
            name: "Failed Document.md",
            type: .markdown,
            status: .failed,
            errorMessage: "Failed to parse content"
        ),
        onDelete: {},
        onRetry: {}
    )
    .padding()
}
