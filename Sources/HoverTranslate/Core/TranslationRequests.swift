import Foundation

/// Plan the whole selection before sending the first byte. URL length is
/// measured after encoding, independently of the number of visible characters.
struct TranslationRequests {
    static let urlByteLimit = 7 * 1024
    static let selectionByteLimit = 24 * 1024
    private static let partUTF16Limit = 4096

    struct Part {
        let request: URLRequest
        let separator: String
    }

    let parts: [Part]

    init(_ text: String, target: String) throws {
        guard !text.isEmpty, text.utf8.count <= Self.selectionByteLimit else {
            throw TranslationError.selectionTooLong
        }
        let baseSize = try Self.url(for: "", target: target).absoluteString.utf8.count
        let budget = Self.urlByteLimit - baseSize
        guard budget > 0 else { throw TranslationError.invalidURL }
        var output: [Part] = []
        var start = text.startIndex
        while start < text.endIndex {
            try Task.checkCancellation()
            var boundary = Self.endOfPart(in: text, from: start, budget: budget)
            guard boundary > start else { throw TranslationError.selectionTooLong }
            // Keep whitespace at a split outside the requests. A service may
            // strip leading spaces or normalize adjacent paragraph breaks.
            var next = boundary
            while next < text.endIndex, text[next].isWhitespace { next = text.index(after: next) }
            while boundary > start {
                let previous = text.index(before: boundary)
                guard text[previous].isWhitespace else { break }
                boundary = previous
            }
            guard boundary > start else { throw TranslationError.invalidURL }
            let url = try Self.url(for: String(text[start..<boundary]), target: target)
            guard url.absoluteString.utf8.count <= Self.urlByteLimit else { throw TranslationError.invalidURL }
            let request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 5)
            output.append(Part(request: request, separator: String(text[boundary..<next])))
            start = next
        }
        parts = output
    }

    /// Reserve up to three bytes for each non-unreserved UTF-8 byte. Prefer
    /// paragraphs, sentences and words in the latter half of a full request.
    private static func endOfPart(in text: String, from start: String.Index, budget: Int) -> String.Index {
        var paragraph: String.Index?
        var sentence: String.Index?
        var space: String.Index?
        var cursor = start
        var bytes = 0
        var units = 0
        while cursor < text.endIndex {
            let character = text[cursor]
            let next = text.index(after: cursor)
            let slice = text[cursor..<next]
            units += slice.utf16.count
            bytes += slice.utf8.reduce(0) { total, byte in
                switch byte {
                case 65...90, 97...122, 48...57, 45, 46, 95, 126: return total + 1
                default: return total + 3
                }
            }
            if bytes > budget || units > partUTF16Limit {
                return paragraph ?? sentence ?? space ?? cursor
            }
            if bytes >= budget / 2 || units >= partUTF16Limit / 2 {
                if character.isNewline { paragraph = next }
                else if character.isWhitespace { space = next }
                else if ".!?。！？".contains(character) { sentence = next }
            }
            cursor = next
        }
        return cursor
    }

    private static func url(for query: String, target: String) throws -> URL {
        var components = URLComponents()
        components.scheme = "https"
        components.host = "translate.googleapis.com"
        components.path = "/translate_a/single"
        components.queryItems = [
            URLQueryItem(name: "client", value: "gtx"),
            URLQueryItem(name: "sl", value: "auto"),
            URLQueryItem(name: "tl", value: target),
            URLQueryItem(name: "dt", value: "t"),
            URLQueryItem(name: "q", value: query)
        ]
        // Form decoders read a literal plus as a space, even in "C++".
        components.percentEncodedQuery = components.percentEncodedQuery?
            .replacingOccurrences(of: "+", with: "%2B")
        guard let url = components.url else { throw TranslationError.invalidURL }
        return url
    }
}
