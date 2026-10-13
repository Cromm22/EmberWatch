import Foundation
import UIKit
import Vision

// MARK: - Errors

enum FoodScanError: Error, Equatable, Sendable {
    case missingAPIKey
    case invalidAPIKey
    case imageEncodingFailed
    case network
    case rateLimited
    case outOfCredits
    case unparsable
    case emptyResult
    case api(String)

    var alertTitle: String {
        switch self {
        case .missingAPIKey:
            return "AI scan isn't set up yet"
        case .imageEncodingFailed:
            return "Couldn't use that photo"
        case .unparsable:
            return "Couldn't read that scan"
        case .emptyResult:
            return "No food detected"
        case .invalidAPIKey, .network, .rateLimited, .outOfCredits, .api(_):
            return "Couldn't analyze that photo"
        }
    }

    var alertMessage: String {
        switch self {
        case .missingAPIKey:
            return "Add an OpenAI API key on this device to estimate nutrition from photos, or enter the meal by hand."
        case .invalidAPIKey:
            return "AI scan key is invalid. Check OPENAI_API_KEY."
        case .imageEncodingFailed:
            return "Try another photo, or enter the food manually."
        case .network:
            return "No connection. Check your internet and try again."
        case .rateLimited:
            return "Too many scans right now, try again in a moment."
        case .outOfCredits:
            return "AI scan is out of credits. Add credits to your OpenAI account to keep scanning."
        case .unparsable:
            return "The estimate came back in a format we couldn't use. Try another photo, or enter the food manually."
        case .emptyResult:
            return "We couldn't identify food in that photo. Try a closer shot, or enter the food manually."
        case .api(let detail):
            return "Couldn't analyze that photo. \(detail)"
        }
    }

    static func from(_ error: Error) -> FoodScanError {
        if let scan = error as? FoodScanError {
            return scan
        }
        if error is DecodingError {
            return .unparsable
        }
        if error is CancellationError {
            return .network
        }
        if error is URLError {
            return .network
        }
        return .network
    }

    static func fromHTTP(statusCode: Int, data: Data) -> FoodScanError {
        let apiError = (try? JSONDecoder().decode(OpenAIErrorEnvelope.self, from: data))?.error
        let type = apiError?.type
        let code = apiError?.code

        if statusCode == 401 {
            return .invalidAPIKey
        }
        if statusCode == 429 {
            if code == "credit_balance_exhausted" || type == "insufficient_quota" {
                return .outOfCredits
            }
            return .rateLimited
        }

        if let detail = shortenedOpenAIMessage(apiError?.message) {
            return .api(detail)
        }
        return .api("HTTP \(statusCode)")
    }

    private static func shortenedOpenAIMessage(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if trimmed.count <= 180 { return trimmed }
        return String(trimmed.prefix(177)) + "..."
    }
}

// MARK: - Codable models

struct FoodScanAPIItem: Codable, Equatable, Sendable {
    var name: String
    var estimatedPortion: String
    var grams: Double
    var calories: Double
    var proteinG: Double
    var carbsG: Double
    var fatG: Double
    var sodiumMg: Double
    var confidence: Double

    enum CodingKeys: String, CodingKey {
        case name
        case estimatedPortion = "estimated_portion"
        case grams
        case calories
        case proteinG = "protein_g"
        case carbsG = "carbs_g"
        case fatG = "fat_g"
        case sodiumMg = "sodium_mg"
        case confidence
    }
}

struct FoodScanAPITotals: Codable, Equatable, Sendable {
    var calories: Double
    var proteinG: Double
    var carbsG: Double
    var fatG: Double
    var sodiumMg: Double

    enum CodingKeys: String, CodingKey {
        case calories
        case proteinG = "protein_g"
        case carbsG = "carbs_g"
        case fatG = "fat_g"
        case sodiumMg = "sodium_mg"
    }
}

struct FoodScanAPIResponse: Codable, Equatable, Sendable {
    var items: [FoodScanAPIItem]
    var totals: FoodScanAPITotals
}

// MARK: - JPEG prep

enum FoodScanJPEG {
    static let maxPixel: CGFloat = 1024
    static let quality: CGFloat = 0.7

    /// Downscales on the main actor, then returns JPEG bytes (Sendable).
    @MainActor
    static func prepare(_ image: UIImage) -> Data? {
        let sourceSize = image.size
        guard sourceSize.width > 0, sourceSize.height > 0 else { return nil }

        let longest = max(sourceSize.width, sourceSize.height)
        let scale = longest > maxPixel ? (maxPixel / longest) : 1
        let outputSize = CGSize(
            width: max(1, (sourceSize.width * scale).rounded()),
            height: max(1, (sourceSize.height * scale).rounded())
        )

        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: outputSize, format: format)
        let rendered = renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: outputSize))
        }
        return rendered.jpegData(compressionQuality: quality)
    }
}

// MARK: - Service

enum FoodScanService: Sendable {
    nonisolated private static let endpoint = URL(string: "https://api.openai.com/v1/chat/completions")!
    nonisolated private static let modelName = "gpt-4o"

    nonisolated private static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 45
        config.timeoutIntervalForResource = 60
        config.waitsForConnectivity = true
        config.urlCache = nil
        return URLSession(configuration: config)
    }()

    nonisolated private static func sanitizedCredential(_ key: String) -> String? {
        guard let value = Bundle.main.object(forInfoDictionaryKey: key) as? String else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let lower = trimmed.lowercased()
        let rejected = [
            "your_client_id",
            "your_client_secret",
            "your_app_id",
            "your_api_key",
            "changeme",
            "todo",
            "xxx",
            "null",
            "none"
        ]
        if rejected.contains(lower) { return nil }
        return trimmed
    }

    nonisolated private static var apiKey: String? {
        sanitizedCredential("OPENAI_API_KEY")
    }

    nonisolated static var isConfigured: Bool {
        apiKey != nil
    }

    nonisolated static func analyze(jpegData: Data) async throws -> FoodScanAPIResponse {
        guard let apiKey else {
            throw FoodScanError.missingAPIKey
        }
        guard !jpegData.isEmpty else {
            throw FoodScanError.imageEncodingFailed
        }

        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try makeRequestBody(jpegData: jpegData)

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw FoodScanError.network
        }

        try Task.checkCancellation()

        guard let http = response as? HTTPURLResponse else {
            throw FoodScanError.network
        }

        guard (200..<300).contains(http.statusCode) else {
            throw FoodScanError.fromHTTP(statusCode: http.statusCode, data: data)
        }

        let envelope: OpenAIChatEnvelope
        do {
            envelope = try JSONDecoder().decode(OpenAIChatEnvelope.self, from: data)
        } catch {
            throw FoodScanError.unparsable
        }

        guard let content = envelope.choices.first?.message.content else {
            throw FoodScanError.unparsable
        }

        let parsed = try parseScanPayload(content)
        let sanitized = sanitizedResponse(parsed)
        if sanitized.items.isEmpty {
            throw FoodScanError.emptyResult
        }
        return sanitized
    }

    nonisolated static func parseScanPayload(_ content: String) throws -> FoodScanAPIResponse {
        let json = extractJSONObject(from: content)
        guard let payload = json.data(using: .utf8) else {
            throw FoodScanError.unparsable
        }
        do {
            return try JSONDecoder().decode(FoodScanAPIResponse.self, from: payload)
        } catch {
            throw FoodScanError.unparsable
        }
    }

    nonisolated private static func sanitizedResponse(_ response: FoodScanAPIResponse) -> FoodScanAPIResponse {
        let items = response.items.compactMap { item -> FoodScanAPIItem? in
            let name = item.name.trimmingCharacters(in: .whitespacesAndNewlines).foodDisplayName
            guard !name.isEmpty else { return nil }
            return FoodScanAPIItem(
                name: name,
                estimatedPortion: item.estimatedPortion.trimmingCharacters(in: .whitespacesAndNewlines),
                grams: max(item.grams, 0),
                calories: max(item.calories, 0),
                proteinG: max(item.proteinG, 0),
                carbsG: max(item.carbsG, 0),
                fatG: max(item.fatG, 0),
                sodiumMg: max(item.sodiumMg, 0),
                confidence: min(max(item.confidence, 0), 1)
            )
        }
        let totals = FoodScanAPITotals(
            calories: items.reduce(0) { $0 + $1.calories },
            proteinG: items.reduce(0) { $0 + $1.proteinG },
            carbsG: items.reduce(0) { $0 + $1.carbsG },
            fatG: items.reduce(0) { $0 + $1.fatG },
            sodiumMg: items.reduce(0) { $0 + $1.sodiumMg }
        )
        return FoodScanAPIResponse(items: items, totals: totals)
    }

    nonisolated private static func extractJSONObject(from content: String) -> String {
        let trimmed = content.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("```") {
            var inner = trimmed
            if let firstNewline = inner.firstIndex(of: "\n") {
                inner = String(inner[inner.index(after: firstNewline)...])
            }
            if inner.hasSuffix("```") {
                inner = String(inner.dropLast(3))
            }
            return inner.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if let start = trimmed.firstIndex(of: "{"), let end = trimmed.lastIndex(of: "}") {
            return String(trimmed[start...end])
        }
        return trimmed
    }

    nonisolated private static func makeRequestBody(jpegData: Data) throws -> Data {
        let base64 = jpegData.base64EncodedString()
        let dataURI = "data:image/jpeg;base64,\(base64)"
        let body: [String: Any] = [
            "model": modelName,
            "temperature": 0.2,
            "response_format": [
                "type": "json_schema",
                "json_schema": [
                    "name": "food_scan_result",
                    "strict": true,
                    "schema": try jsonSchemaObject()
                ]
            ],
            "messages": [
                [
                    "role": "system",
                    "content": systemPrompt
                ],
                [
                    "role": "user",
                    "content": [
                        [
                            "type": "text",
                            "text": userPrompt
                        ],
                        [
                            "type": "image_url",
                            "image_url": [
                                "url": dataURI,
                                "detail": "high"
                            ]
                        ]
                    ]
                ]
            ]
        ]
        return try JSONSerialization.data(withJSONObject: body)
    }

    nonisolated private static let systemPrompt = """
    You estimate nutrition from a photo of food. Identify each distinct edible item \
    and estimate portion size plus calories, protein, carbs, fat, and sodium. \
    Use common packaged or restaurant values when the brand or dish is recognizable. \
    If the photo is not food, return an empty items array. Respond only with the JSON schema.
    """

    nonisolated private static let userPrompt = """
    Identify every food item in this photo. For each item provide a short name, \
    a human-readable estimated_portion, grams, calories, protein_g, carbs_g, \
    fat_g, sodium_mg, and confidence from 0 to 1. Also provide totals for the \
    whole photo. Prefer typical cooked/served portions.
    """

    nonisolated private static func jsonSchemaObject() throws -> Any {
        let json = """
        {
          "type": "object",
          "additionalProperties": false,
          "required": ["items", "totals"],
          "properties": {
            "items": {
              "type": "array",
              "items": {
                "type": "object",
                "additionalProperties": false,
                "required": [
                  "name",
                  "estimated_portion",
                  "grams",
                  "calories",
                  "protein_g",
                  "carbs_g",
                  "fat_g",
                  "sodium_mg",
                  "confidence"
                ],
                "properties": {
                  "name": { "type": "string" },
                  "estimated_portion": { "type": "string" },
                  "grams": { "type": "number" },
                  "calories": { "type": "number" },
                  "protein_g": { "type": "number" },
                  "carbs_g": { "type": "number" },
                  "fat_g": { "type": "number" },
                  "sodium_mg": { "type": "number" },
                  "confidence": { "type": "number" }
                }
              }
            },
            "totals": {
              "type": "object",
              "additionalProperties": false,
              "required": ["calories", "protein_g", "carbs_g", "fat_g", "sodium_mg"],
              "properties": {
                "calories": { "type": "number" },
                "protein_g": { "type": "number" },
                "carbs_g": { "type": "number" },
                "fat_g": { "type": "number" },
                "sodium_mg": { "type": "number" }
              }
            }
          }
        }
        """
        guard let data = json.data(using: .utf8) else {
            throw FoodScanError.unparsable
        }
        return try JSONSerialization.jsonObject(with: data)
    }
}

// MARK: - OpenAI envelope

private struct OpenAIChatEnvelope: Codable, Sendable {
    var choices: [Choice]

    struct Choice: Codable, Sendable {
        var message: Message
    }

    struct Message: Codable, Sendable {
        var content: String?
    }
}

private struct OpenAIErrorEnvelope: Decodable, Sendable {
    var error: APIError?

    struct APIError: Decodable, Sendable {
        var message: String?
        var type: String?
        var code: String?

        enum CodingKeys: String, CodingKey {
            case message
            case type
            case code
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            message = try container.decodeIfPresent(String.self, forKey: .message)
            type = try container.decodeIfPresent(String.self, forKey: .type)
            if let value = try? container.decodeIfPresent(String.self, forKey: .code) {
                code = value
            } else if let value = try? container.decodeIfPresent(Int.self, forKey: .code) {
                code = String(value)
            } else {
                code = nil
            }
        }
    }
}


// MARK: - Nutrition / Supplement Facts label

/// Values read from a Nutrition Facts or Supplement Facts panel, per serving.
struct NutritionLabelResult: Codable, Equatable, Sendable {
    var name: String = ""
    var servingSizeText: String = ""
    var servingGrams: Double = 0
    var servingsPerContainer: Double = 0
    var calories: Double? = nil
    var proteinG: Double = 0
    var carbsG: Double = 0
    var sugarsG: Double = 0
    var fiberG: Double = 0
    var fatG: Double = 0
    var saturatedFatG: Double = 0
    var sodiumMg: Double = 0

    enum CodingKeys: String, CodingKey {
        case name
        case servingSizeText = "serving_size_text"
        case servingGrams = "serving_grams"
        case servingsPerContainer = "servings_per_container"
        case calories
        case proteinG = "protein_g"
        case carbsG = "carbs_g"
        case sugarsG = "sugars_g"
        case fiberG = "fiber_g"
        case fatG = "fat_g"
        case saturatedFatG = "saturated_fat_g"
        case sodiumMg = "sodium_mg"
    }

    /// On-device parse is trusted only when the core fields are present.
    var isConfident: Bool {
        guard let calories, calories >= 0 else { return false }
        return !servingSizeText.isEmpty || servingGrams > 0
    }
}

/// On-device OCR (Vision, accurate) + regex parsing of a facts panel.
enum NutritionLabelReader {
    static func recognizeLines(in image: UIImage) async -> [String] {
        guard let cgImage = image.cgImage else { return [] }
        let orientation = CGImagePropertyOrientation(image.imageOrientation)
        return await withCheckedContinuation { continuation in
            let request = VNRecognizeTextRequest { request, _ in
                let observations = (request.results as? [VNRecognizedTextObservation]) ?? []
                let sorted = observations.sorted { a, b in
                    let ay = a.boundingBox.midY, by = b.boundingBox.midY
                    if abs(ay - by) > 0.012 { return ay > by }
                    return a.boundingBox.minX < b.boundingBox.minX
                }
                // Merge observations that sit on the same visual row.
                var rows: [(y: CGFloat, text: String)] = []
                for obs in sorted {
                    guard let text = obs.topCandidates(1).first?.string else { continue }
                    let y = obs.boundingBox.midY
                    if let last = rows.last, abs(last.y - y) <= 0.012 {
                        rows[rows.count - 1].text += " " + text
                    } else {
                        rows.append((y, text))
                    }
                }
                continuation.resume(returning: rows.map { $0.text })
            }
            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = false
            let handler = VNImageRequestHandler(cgImage: cgImage, orientation: orientation, options: [:])
            DispatchQueue.global(qos: .userInitiated).async {
                do {
                    try handler.perform([request])
                } catch {
                    continuation.resume(returning: [])
                }
            }
        }
    }

    static func parse(lines: [String]) -> NutritionLabelResult {
        var result = NutritionLabelResult()
        let normalized = lines.map { line -> String in
            line.replacingOccurrences(of: ",", with: ".")
                .replacingOccurrences(of: "  ", with: " ")
        }
        let lower = normalized.map { $0.lowercased() }

        for (index, line) in lower.enumerated() {
            if result.servingSizeText.isEmpty, line.contains("serving size") {
                var text = normalized[index]
                if let range = text.range(of: "serving size", options: .caseInsensitive) {
                    text = String(text[range.upperBound...])
                }
                text = text.trimmingCharacters(in: CharacterSet(charactersIn: " :"))
                if text.isEmpty, index + 1 < normalized.count {
                    text = normalized[index + 1]
                }
                result.servingSizeText = text
                if let grams = firstMatch(#"\(?(\d+(?:\.\d+)?)\s*(?:g|grams?)\b"#, in: text.lowercased()) {
                    result.servingGrams = grams
                }
            }
            if result.servingsPerContainer == 0, line.contains("per container") || line.contains("servings per") {
                if let value = firstMatch(#"(?:about\s*)?(\d+(?:\.\d+)?)\s*servings"#, in: line)
                    ?? firstMatch(#"per container\s*:?\s*(?:about\s*)?(\d+(?:\.\d+)?)"#, in: line) {
                    result.servingsPerContainer = value
                }
            }
            if result.calories == nil, line.contains("calories"), !line.contains("from fat"), !line.contains("diet") {
                if let value = firstMatch(#"calories\s*:?\s*(\d+(?:\.\d+)?)"#, in: line) {
                    result.calories = value
                } else if index + 1 < lower.count,
                          let value = firstMatch(#"^\s*(\d+(?:\.\d+)?)\s*$"#, in: lower[index + 1]) {
                    result.calories = value
                }
            }
            assign(&result.saturatedFatG, line, #"saturated fat\s*:?\s*(\d+(?:\.\d+)?)\s*g"#)
            if !line.contains("saturated"), !line.contains("trans") {
                assign(&result.fatG, line, #"(?:total )?fat\s*:?\s*(\d+(?:\.\d+)?)\s*g"#)
            }
            assign(&result.sodiumMg, line, #"sodium\s*:?\s*(\d+(?:\.\d+)?)\s*mg"#)
            assign(&result.carbsG, line, #"(?:total )?carbohydrate[s]?\.?\s*:?\s*(\d+(?:\.\d+)?)\s*g"#)
            assign(&result.carbsG, line, #"total carb\.?\s*:?\s*(\d+(?:\.\d+)?)\s*g"#)
            assign(&result.fiberG, line, #"fiber\s*:?\s*(\d+(?:\.\d+)?)\s*g"#)
            if !line.contains("added") {
                assign(&result.sugarsG, line, #"sugars?\s*:?\s*(\d+(?:\.\d+)?)\s*g"#)
            }
            assign(&result.proteinG, line, #"protein\s*:?\s*(\d+(?:\.\d+)?)\s*g"#)
        }
        // Supplement Facts often list no calories at all; treat as 0 when the
        // panel is clearly a supplement panel with a serving size.
        if result.calories == nil,
           lower.contains(where: { $0.contains("supplement facts") }),
           !result.servingSizeText.isEmpty {
            result.calories = 0
        }
        return result
    }

    private static func assign(_ target: inout Double, _ line: String, _ pattern: String) {
        guard target == 0, let value = firstMatch(pattern, in: line) else { return }
        target = value
    }

    private static func firstMatch(_ pattern: String, in text: String) -> Double? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return nil }
        let range = NSRange(text.startIndex..., in: text)
        guard let match = regex.firstMatch(in: text, range: range), match.numberOfRanges > 1,
              let r = Range(match.range(at: 1), in: text) else { return nil }
        return Double(text[r].replacingOccurrences(of: "O", with: "0"))
    }
}

extension CGImagePropertyOrientation {
    init(_ ui: UIImage.Orientation) {
        switch ui {
        case .up: self = .up
        case .upMirrored: self = .upMirrored
        case .down: self = .down
        case .downMirrored: self = .downMirrored
        case .left: self = .left
        case .leftMirrored: self = .leftMirrored
        case .right: self = .right
        case .rightMirrored: self = .rightMirrored
        @unknown default: self = .up
        }
    }
}

extension FoodScanService {
    /// Cloud fallback for facts panels the on-device parse can't read.
    nonisolated static func analyzeLabel(jpegData: Data) async throws -> NutritionLabelResult {
        guard let apiKey else { throw FoodScanError.missingAPIKey }
        guard !jpegData.isEmpty else { throw FoodScanError.imageEncodingFailed }

        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try makeLabelRequestBody(jpegData: jpegData)

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw FoodScanError.network
        }
        try Task.checkCancellation()
        guard let http = response as? HTTPURLResponse else { throw FoodScanError.network }
        guard (200..<300).contains(http.statusCode) else {
            throw FoodScanError.fromHTTP(statusCode: http.statusCode, data: data)
        }
        guard let envelope = try? JSONDecoder().decode(OpenAIChatEnvelope.self, from: data),
              let content = envelope.choices.first?.message.content,
              let payload = extractJSONObject(from: content).data(using: .utf8) else {
            throw FoodScanError.unparsable
        }
        guard let label = try? JSONDecoder().decode(NutritionLabelResult.self, from: payload) else {
            throw FoodScanError.unparsable
        }
        if label.calories == nil && label.servingSizeText.isEmpty && label.servingGrams == 0 {
            throw FoodScanError.emptyResult
        }
        return label
    }

    nonisolated private static func makeLabelRequestBody(jpegData: Data) throws -> Data {
        let dataURI = "data:image/jpeg;base64,\(jpegData.base64EncodedString())"
        let schemaJSON = """
        {"type":"object","additionalProperties":false,
         "required":["name","serving_size_text","serving_grams","servings_per_container","calories","protein_g","carbs_g","sugars_g","fiber_g","fat_g","saturated_fat_g","sodium_mg"],
         "properties":{
          "name":{"type":"string"},"serving_size_text":{"type":"string"},
          "serving_grams":{"type":"number"},"servings_per_container":{"type":"number"},
          "calories":{"type":"number"},"protein_g":{"type":"number"},"carbs_g":{"type":"number"},
          "sugars_g":{"type":"number"},"fiber_g":{"type":"number"},"fat_g":{"type":"number"},
          "saturated_fat_g":{"type":"number"},"sodium_mg":{"type":"number"}}}
        """
        guard let schemaData = schemaJSON.data(using: .utf8) else { throw FoodScanError.unparsable }
        let schema = try JSONSerialization.jsonObject(with: schemaData)
        let body: [String: Any] = [
            "model": modelName,
            "temperature": 0,
            "response_format": [
                "type": "json_schema",
                "json_schema": ["name": "nutrition_label", "strict": true, "schema": schema]
            ],
            "messages": [
                ["role": "system", "content": """
                You transcribe Nutrition Facts and Supplement Facts panels exactly as printed. \
                Report values PER SERVING as printed on the label, never estimates. Use 0 for \
                nutrients that are not listed. serving_grams is the gram weight of one serving \
                if printed, else 0. name is the product name if visible, else empty. \
                Respond only with the JSON schema.
                """],
                ["role": "user", "content": [
                    ["type": "text", "text": "Read this nutrition or supplement facts label."],
                    ["type": "image_url", "image_url": ["url": dataURI, "detail": "high"]]
                ]]
            ]
        ]
        return try JSONSerialization.data(withJSONObject: body)
    }
}

// MARK: - Custom foods (saved from label scans)

struct CustomFood: Codable, Identifiable, Equatable, Sendable {
    var id: UUID = UUID()
    var name: String
    var label: NutritionLabelResult
    var createdAt: Date = Date()

    /// Search result shape. FoodProduct is per-100 g; if grams are unknown
    /// one serving is treated as 100 g so a "1 serving" log matches the label.
    var product: FoodProduct {
        let grams = label.servingGrams > 0 ? label.servingGrams : 100
        let factor = 100 / grams
        return FoodProduct(
            barcode: "custom-\(id.uuidString)",
            name: name,
            servingSize: label.servingSizeText.isEmpty ? "1 serving" : label.servingSizeText,
            caloriesPer100g: (label.calories ?? 0) * factor,
            proteinPer100g: label.proteinG * factor,
            carbsPer100g: label.carbsG * factor,
            fatPer100g: label.fatG * factor,
            servingSizeGrams: grams,
            brand: "My Foods",
            source: .curated,
            sodiumPer100g: label.sodiumMg * factor
        )
    }
}

@MainActor
final class CustomFoodStore: ObservableObject {
    static let shared = CustomFoodStore()
    private static let key = "customFoods.v1"

    @Published private(set) var foods: [CustomFood] = []

    private init() {
        if let data = UserDefaults.standard.data(forKey: Self.key),
           let decoded = try? JSONDecoder().decode([CustomFood].self, from: data) {
            foods = decoded
        }
    }

    func save(_ food: CustomFood) {
        foods.removeAll { $0.id == food.id }
        foods.insert(food, at: 0)
        if let data = try? JSONEncoder().encode(foods) {
            UserDefaults.standard.set(data, forKey: Self.key)
        }
    }

    func matches(_ query: String) -> [FoodProduct] {
        let terms = query.lowercased().split(separator: " ").map(String.init)
        guard !terms.isEmpty else { return [] }
        return foods
            .filter { food in
                let name = food.name.lowercased()
                return terms.allSatisfy { name.contains($0) }
            }
            .map { $0.product }
    }
}
