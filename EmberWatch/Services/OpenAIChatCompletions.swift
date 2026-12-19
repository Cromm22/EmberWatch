import Foundation

/// Shared `/v1/chat/completions` request shape for GPT-6 Luna.
///
/// OpenAI retires GPT-4.x model IDs (including `gpt-4o` and `gpt-4o-mini`) on
/// 14 Jan 2027. Luna is a reasoning model: omit `reasoning_effort` and it
/// defaults to `medium`. Temperature is only accepted when effort is
/// explicitly `none`. `max_tokens` is rejected; use `max_completion_tokens`.
enum OpenAIChatCompletions: Sendable {
    nonisolated static let endpoint = URL(string: "https://api.openai.com/v1/chat/completions")!
    nonisolated static let modelName = "gpt-6-luna"
    nonisolated static let reasoningEffort = "none"

    /// Builds a Chat Completions body compatible with `gpt-6-luna`.
    nonisolated static func requestBody(
        messages: [[String: Any]],
        temperature: Double? = nil,
        maxCompletionTokens: Int? = nil,
        responseFormat: [String: Any]? = nil
    ) -> [String: Any] {
        var body: [String: Any] = [
            "model": modelName,
            "reasoning_effort": reasoningEffort,
            "messages": messages
        ]
        if let temperature {
            body["temperature"] = temperature
        }
        if let maxCompletionTokens {
            body["max_completion_tokens"] = maxCompletionTokens
        }
        if let responseFormat {
            body["response_format"] = responseFormat
        }
        return body
    }

    nonisolated static func jsonSchemaFormat(name: String, schema: Any) -> [String: Any] {
        [
            "type": "json_schema",
            "json_schema": [
                "name": name,
                "strict": true,
                "schema": schema
            ]
        ]
    }

    nonisolated static func jpegDataURI(_ jpegData: Data) -> String {
        "data:image/jpeg;base64,\(jpegData.base64EncodedString())"
    }

    nonisolated static func visionUserContent(
        text: String,
        jpegData: Data,
        detail: String = "high"
    ) -> [[String: Any]] {
        [
            ["type": "text", "text": text],
            [
                "type": "image_url",
                "image_url": [
                    "url": jpegDataURI(jpegData),
                    "detail": detail
                ]
            ]
        ]
    }
}
