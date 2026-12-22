//
//  SeasonSetupAI.swift
//  FrisFocus
//
//  Thin client for the `season-setup` Supabase edge function — the
//  server-mediated season conversation. The v15 system prompt, the model
//  key, and the calibration validator all live on the backend; the app
//  only sends the running message history and decodes the clean envelope.
//
//  History contract: user turns are the user's words; assistant turns are
//  the `raw` string echoed back by the server (the model's own structured
//  output), replayed verbatim so the model keeps full context.
//

import Foundation

nonisolated enum SeasonSetupAIError: LocalizedError {
    case notSignedIn
    case server(String)
    case badResponse

    var errorDescription: String? {
        switch self {
        case .notSignedIn: return "You need to be signed in to set up a season."
        case .server(let message): return message
        case .badResponse: return "The setup service returned an unexpected response."
        }
    }
}

private nonisolated struct SetupRequestBody: Encodable, Sendable {
    let messages: [AIMessage]
    /// The warm-start envelope. Omitted from the JSON when nil so legacy
    /// (cold) conversations send exactly what they always did.
    let coldStartContext: ColdStartContext?
    /// Whole days since the conversation was put down, sent only on the
    /// first turn after a resume. The model has no idea time passed
    /// otherwise, so it picks up mid-drill as though the last answer
    /// were seconds old — on a question the person no longer remembers
    /// being asked.
    let pausedDays: Int?

    enum CodingKeys: String, CodingKey {
        case messages
        case coldStartContext = "cold_start_context"
        case pausedDays = "paused_days"
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(messages, forKey: .messages)
        try container.encodeIfPresent(coldStartContext, forKey: .coldStartContext)
        try container.encodeIfPresent(pausedDays, forKey: .pausedDays)
    }
}

private nonisolated struct SetupErrorBody: Decodable, Sendable {
    let error: String?
}

enum SeasonSetupAI {
    /// What the banner says when the phone can't reach the service. The
    /// words they were sending are kept for Try again.
    nonisolated static let offlineMessage = "You're offline right now. What you said is kept — try again when you're back online."
    private nonisolated static let offlineCodes: Set<URLError.Code> = [
        .notConnectedToInternet, .networkConnectionLost, .cannotFindHost,
        .cannotConnectToHost, .timedOut, .dataNotAllowed,
    ]

    private nonisolated static var functionURL: URL {
        URL(string: "\(AppEnv.supabaseURL)/functions/v1/season-setup")!
    }

    /// Send the running history; receive the next assistant turn. An empty
    /// history asks the model to open the conversation. An optional
    /// `coldStartContext` warm-starts the chat — pass it on the opening
    /// turn so the model references what the person already chose/built.
    nonisolated static func send(
        history: [AIMessage],
        coldStartContext: ColdStartContext? = nil,
        pausedDays: Int? = nil
    ) async throws -> SetupWireEnvelope {
        guard let token = KeychainHelper.get("access_token"), !token.isEmpty else {
            throw SeasonSetupAIError.notSignedIn
        }
        var request = URLRequest(url: functionURL)
        request.httpMethod = "POST"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue(AppEnv.supabaseAnonKey, forHTTPHeaderField: "apikey")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 120
        request.httpBody = try JSONEncoder().encode(
            SetupRequestBody(
                messages: history,
                coldStartContext: coldStartContext,
                pausedDays: pausedDays
            )
        )

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch let error as URLError where Self.offlineCodes.contains(error.code) {
            throw SeasonSetupAIError.server(Self.offlineMessage)
        }
        guard let http = response as? HTTPURLResponse else { throw SeasonSetupAIError.badResponse }
        guard (200..<300).contains(http.statusCode) else {
            if let decoded = try? JSONDecoder().decode(SetupErrorBody.self, from: data),
               let message = decoded.error, !message.isEmpty {
                throw SeasonSetupAIError.server(message)
            }
            throw SeasonSetupAIError.server("Setup request failed (\(http.statusCode)).")
        }
        do {
            return try JSONDecoder().decode(SetupWireEnvelope.self, from: data)
        } catch {
            Log.seasonSetupAI.error("decode failed: \(error)")
            throw SeasonSetupAIError.badResponse
        }
    }
}
