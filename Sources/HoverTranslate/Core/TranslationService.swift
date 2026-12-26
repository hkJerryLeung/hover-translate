import Foundation

/// Keep selected text and translations in memory only.
@MainActor
final class TranslationService: ObservableObject {
    typealias Loader = (URLRequest) async throws -> (Data, URLResponse)
    private let load: Loader
    private var cache = [String: String]()
    private let maxCacheSize = 300
    private var cacheGeneration = 0

    @Published private(set) var targetLanguageCode = "zh-TW"

    init(load: Loader? = nil) {
        if let load {
            self.load = load
        } else {
            let configuration = URLSessionConfiguration.ephemeral
            configuration.urlCache = nil
            configuration.httpCookieStorage = nil
            let session = URLSession(configuration: configuration)
            self.load = { try await session.data(for: $0) }
        }
    }

    func translate(_ text: String) async throws -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 2 else { return text }
        try Task.checkCancellation()
        if let cached = cache[trimmed] { return cached }

        let generation = cacheGeneration
        var components = URLComponents()
        components.scheme = "https"
        components.host = "translate.googleapis.com"
        components.path = "/translate_a/single"
        components.queryItems = [
            URLQueryItem(name: "client", value: "gtx"),
            URLQueryItem(name: "sl", value: "auto"),
            URLQueryItem(name: "tl", value: targetLanguageCode),
            URLQueryItem(name: "dt", value: "t"),
            URLQueryItem(name: "q", value: trimmed)
        ]
        // Form decoders read a literal plus as a space, even in "C++".
        components.percentEncodedQuery = components.percentEncodedQuery?
            .replacingOccurrences(of: "+", with: "%2B")
        guard let url = components.url else { throw TranslationError.invalidURL }

        let request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 5)
        let (data, response) = try await load(request)
        try Task.checkCancellation()
        guard generation == cacheGeneration else { throw CancellationError() }
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            throw TranslationError.httpError
        }

        // Google returns nested arrays of [translated fragment, original, ...].
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [Any],
              let sentences = json.first as? [Any] else {
            throw TranslationError.parseError
        }
        let result = sentences.compactMap { ($0 as? [Any])?.first as? String }.joined()
        guard !result.isEmpty else { throw TranslationError.parseError }

        if cache.count >= maxCacheSize {
            for key in Array(cache.keys.prefix(maxCacheSize / 2)) {
                cache.removeValue(forKey: key)
            }
        }
        cache[trimmed] = result
        return result
    }

    func setTargetLanguage(code: String) {
        let next: String
        switch code {
        case "zh-Hant": next = "zh-TW"
        case "zh-Hans": next = "zh-CN"
        default: next = code
        }
        guard targetLanguageCode != next else { return }
        targetLanguageCode = next
        clearCache()
    }

    func clearCache() {
        cacheGeneration += 1
        cache.removeAll()
    }
}

enum TranslationError: Error, LocalizedError {
    case invalidURL
    case httpError
    case parseError

    var errorDescription: String? {
        switch self {
        case .invalidURL: return "Invalid URL"
        case .httpError: return "HTTP request failed"
        case .parseError: return "Failed to parse response"
        }
    }
}
