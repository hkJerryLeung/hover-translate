import Foundation

/// A translation URL contains the selected text. Never follow a redirect.
final class TranslationRequestPolicy: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
                    completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

/// Keep selected text and translations in memory only.
@MainActor
final class TranslationService: ObservableObject {
    typealias Loader = (URLRequest) async throws -> (Data, URLResponse)
    private let load: Loader
    private var cache = TranslationCache()
    private var cacheGeneration = 0

    @Published private(set) var targetLanguageCode = "zh-TW"

    init(load: Loader? = nil) {
        if let load {
            self.load = load
        } else {
            let configuration = URLSessionConfiguration.ephemeral
            configuration.urlCache = nil
            configuration.httpCookieStorage = nil
            configuration.urlCredentialStorage = nil
            let session = URLSession(configuration: configuration)
            let policy = TranslationRequestPolicy()
            self.load = { try await session.data(for: $0, delegate: policy) }
        }
    }

    func translate(_ text: String) async throws -> String {
        try Task.checkCancellation()
        guard text.utf8.count <= TranslationRequests.selectionByteLimit else {
            throw TranslationError.selectionTooLong
        }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 2 else { return text }
        if let cached = cache.lookup(trimmed) { return cached }

        let generation = cacheGeneration
        let plan = try TranslationRequests(trimmed, target: targetLanguageCode)
        var result = ""
        for part in plan.parts {
            try checkCurrent(generation)
            let data: Data
            let response: URLResponse
            do {
                (data, response) = try await load(part.request)
            } catch {
                try checkCurrent(generation)
                throw TranslationError.network
            }
            try checkCurrent(generation)
            guard let http = response as? HTTPURLResponse, http.url == part.request.url else {
                throw TranslationError.httpError
            }
            if http.statusCode == 429 { throw TranslationError.busy }
            guard http.statusCode == 200 else { throw TranslationError.httpError }
            result += try Self.decode(data)
            result += part.separator
        }
        try checkCurrent(generation)
        cache.store(result, for: trimmed)
        return result
    }

    private func checkCurrent(_ generation: Int) throws {
        try Task.checkCancellation()
        guard generation == cacheGeneration else { throw CancellationError() }
    }

    // A malformed sentence must not turn into a silently truncated translation.
    private static func decode(_ data: Data) throws -> String {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [Any],
              let sentences = json.first as? [[Any]], !sentences.isEmpty else {
            throw TranslationError.parseError
        }
        var result = ""
        for sentence in sentences {
            guard let fragment = sentence.first as? String, !fragment.isEmpty else {
                throw TranslationError.parseError
            }
            result += fragment
        }
        guard !result.allSatisfy(\.isWhitespace) else { throw TranslationError.parseError }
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
        cache = TranslationCache()
    }
}

enum TranslationError: Error, LocalizedError {
    case invalidURL, httpError, parseError, network, busy, selectionTooLong

    var errorDescription: String? {
        switch self {
        case .invalidURL: return "無法建立翻譯要求。"
        case .httpError: return "翻譯服務暫時無法使用，請稍後再試。"
        case .parseError: return "翻譯結果不完整，請重新選取文字。"
        case .network: return "無法連線至翻譯服務，請檢查網絡連線。"
        case .busy: return "翻譯要求過多，請稍後再試。"
        case .selectionTooLong: return "選取的文字過長，請分段選取。"
        }
    }
}
