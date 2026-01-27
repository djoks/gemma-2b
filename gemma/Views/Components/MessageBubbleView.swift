//
//  MessageBubbleView.swift
//  gemma
//
//  This file provides reusable UI components for displaying chat messages.
//  It includes the main message bubble view with markdown rendering support
//  and an animated typing indicator for pending responses.
//

import SwiftUI

// MARK: - MessageBubbleView

/// Displays a single chat message in a styled bubble.
///
/// This view handles both user and assistant messages with appropriate
/// styling, alignment, and content rendering. Features include:
/// - Markdown rendering for assistant responses
/// - Text selection support
/// - Typing indicator for streaming responses
/// - Responsive layout with minimum spacing
struct MessageBubbleView: View {
    
    /// The message to display
    let message: ChatMessage
    
    /// Returns true if this is a user message
    private var isUser: Bool {
        message.role == .user
    }
    
    var body: some View {
        HStack {
            // Push user messages to the right
            if isUser { Spacer(minLength: 60) }
            
            if message.content.isEmpty && message.isStreaming {
                typingBubble
            } else {
                messageBubble
            }
            
            // Push assistant messages to the left
            if !isUser { Spacer(minLength: 60) }
        }
    }
    
    // MARK: - Subviews
    
    /// The main message content bubble with styling
    private var messageBubble: some View {
        Text(markdownContent)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(bubbleBackground)
            .foregroundStyle(isUser ? .white : .primary)
            .clipShape(RoundedRectangle(cornerRadius: 18))
            .textSelection(.enabled)
    }
    
    /// Parses message content as markdown for assistant messages.
    ///
    /// User messages are displayed as plain text. Assistant messages
    /// support inline markdown syntax including bold, italic, code,
    /// and links.
    private var markdownContent: AttributedString {
        guard !isUser else {
            return AttributedString(message.content)
        }
        
        do {
            let options = AttributedString.MarkdownParsingOptions(
                interpretedSyntax: .inlineOnlyPreservingWhitespace
            )
            return try AttributedString(markdown: message.content, options: options)
        } catch {
            // Fall back to plain text if parsing fails
            return AttributedString(message.content)
        }
    }
    
    /// Bubble displayed while waiting for response to begin
    private var typingBubble: some View {
        TypingIndicator()
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
            .background(Color(.systemGray5))
            .clipShape(RoundedRectangle(cornerRadius: 18))
    }
    
    /// Background color based on message sender
    private var bubbleBackground: Color {
        isUser ? .blue : Color(.systemGray5)
    }
}

// MARK: - TypingIndicator

/// Animated indicator showing that a response is being generated.
///
/// Displays three bouncing dots that animate in sequence to indicate
/// processing is in progress. The animation runs continuously while
/// the view is visible.
struct TypingIndicator: View {
    
    /// Current phase of the bounce animation (0 to 1)
    @State private var animationPhase: CGFloat = 0
    
    var body: some View {
        HStack(spacing: 5) {
            ForEach(0..<3, id: \.self) { index in
                Circle()
                    .fill(Color.secondary)
                    .frame(width: 8, height: 8)
                    .offset(y: bounceOffset(for: index))
            }
        }
        .onAppear {
            withAnimation(
                .easeInOut(duration: 0.6)
                .repeatForever(autoreverses: true)
            ) {
                animationPhase = 1
            }
        }
    }
    
    /// Calculates the vertical bounce offset for a dot at the given index.
    ///
    /// Each dot is staggered slightly to create a wave effect.
    ///
    /// - Parameter index: The dot index (0, 1, or 2)
    /// - Returns: Vertical offset in points
    private func bounceOffset(for index: Int) -> CGFloat {
        let delay = Double(index) * 0.15
        let progress = max(0, animationPhase - CGFloat(delay))
        return -6 * sin(progress * .pi)
    }
}

// MARK: - Previews

#Preview("User Message") {
    MessageBubbleView(message: .user("Hello, how can you help me today?"))
        .padding()
}

#Preview("Assistant Message") {
    MessageBubbleView(message: .assistant("I can help you with questions about documents and general knowledge."))
        .padding()
}

#Preview("Typing Indicator") {
    MessageBubbleView(message: .assistant("", isStreaming: true))
        .padding()
}
