import Foundation

/// One turn in a chat-style AI exchange, sent to the edge functions as-is.
nonisolated struct AIMessage: Codable, Sendable {
    let role: String
    let content: String

    static func user(_ content: String) -> AIMessage { AIMessage(role: "user", content: content) }
    static func assistant(_ content: String) -> AIMessage { AIMessage(role: "assistant", content: content) }
}
