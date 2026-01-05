//
//  MessageBubbleView.swift
//  gemma
//
//  Reusable message bubble component - follows DRY principle
//

import SwiftUI

/// A reusable chat message bubble view
struct MessageBubbleView: View {
    let message: ChatMessage

    private var isUser: Bool {
        message.role == .user
    }

    var body: some View {
        HStack {
            if isUser { Spacer(minLength: 60) }

            if message.content.isEmpty && message.isStreaming {
                // Show typing indicator when waiting for response
                typingBubble
            } else {
                // Show message content
                messageBubble
            }

            if !isUser { Spacer(minLength: 60) }
        }
    }

    private var messageBubble: some View {
        Text(message.content)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(bubbleBackground)
            .foregroundStyle(isUser ? .white : .primary)
            .clipShape(RoundedRectangle(cornerRadius: 18))
    }

    private var typingBubble: some View {
        TypingIndicator()
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
            .background(Color(.systemGray5))
            .clipShape(RoundedRectangle(cornerRadius: 18))
    }

    private var bubbleBackground: Color {
        isUser ? .blue : Color(.systemGray5)
    }
}

/// Animated typing indicator with bouncing dots
struct TypingIndicator: View {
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

    private func bounceOffset(for index: Int) -> CGFloat {
        let delay = Double(index) * 0.15
        let progress = max(0, animationPhase - CGFloat(delay))
        return -6 * sin(progress * .pi)
    }
}

#Preview("User Message") {
    MessageBubbleView(message: .user("Hello, how can you help me today?"))
        .padding()
}

#Preview("Assistant Message") {
    MessageBubbleView(message: .assistant("I'm Gemma, a helpful AI assistant running locally on your device!"))
        .padding()
}

#Preview("Typing Indicator") {
    MessageBubbleView(message: .assistant("", isStreaming: true))
        .padding()
}
