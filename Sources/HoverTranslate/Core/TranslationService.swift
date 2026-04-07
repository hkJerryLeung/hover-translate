import Foundation

/// Provides translation using Google Translate free endpoint
class TranslationService: ObservableObject {
    
    /// Cached translation results
    private var cache = [String: String]()
    private let maxCacheSize = 300
    
    /// Target language code
    @Published var targetLanguageCode: String = "zh-TW"
    
    /// Translate text via Google Translate
    func translate(_ text: String) async throws -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return text }
        guard trimmed.count >= 2 else { return text }  // Skip single characters
        
        // Check cache
        let cacheKey = "\(trimmed)_\(targetLanguageCode)"
        if let cached = cache[cacheKey] {
            return cached
        }
        
        // URL-encode the text
        guard let encoded = trimmed.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) else {
            throw TranslationError.invalidURL
        }
        
        // Google Translate free endpoint
        let urlString = "https://translate.googleapis.com/translate_a/single?client=gtx&sl=auto&tl=\(targetLanguageCode)&dt=t&q=\(encoded)"
        
        guard let url = URL(string: urlString) else {
            throw TranslationError.invalidURL
        }
        
        var request = URLRequest(url: url)
        request.timeoutInterval = 5.0
        
        let (data, response) = try await URLSession.shared.data(for: request)
        
        guard let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 else {
            throw TranslationError.httpError
        }
        
        // Parse the response — Google returns nested arrays: [[[translated, original, ...]]]
        guard let json = try JSONSerialization.jsonObject(with: data) as? [Any],
              let sentences = json.first as? [Any] else {
            throw TranslationError.parseError
        }
        
        // Concatenate all translated sentence fragments
        var translatedText = ""
        for sentence in sentences {
            if let sentenceArray = sentence as? [Any],
               let translated = sentenceArray.first as? String {
                translatedText += translated
            }
        }
        
        guard !translatedText.isEmpty else {
            throw TranslationError.parseError
        }
        
        // Cache result
        if cache.count >= maxCacheSize {
            let keysToRemove = Array(cache.keys.prefix(maxCacheSize / 2))
            for key in keysToRemove {
                cache.removeValue(forKey: key)
            }
        }
        cache[cacheKey] = translatedText
        
        return translatedText
    }
    
    /// Update target language
    func setTargetLanguage(code: String) {
        switch code {
        case "zh-Hant": targetLanguageCode = "zh-TW"
        case "zh-Hans": targetLanguageCode = "zh-CN"
        default: targetLanguageCode = code
        }
        cache.removeAll()
    }
    
    func clearCache() {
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
