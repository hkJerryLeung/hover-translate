import Foundation
import Vision
import CoreGraphics

/// Keep Vision's synchronous work off the main actor.
final class TextRecognizer {
    struct RecognizedWord {
        let word: String
        let confidence: Float
        let boundingBox: CGRect
    }

    private let recognitionLanguages = [
        "en-US", "zh-Hant", "zh-Hans", "ja-JP", "ko-KR", "fr-FR", "de-DE", "es-ES", "it-IT", "pt-BR"
    ]

    static func wordRanges(in text: String) -> [Range<String.Index>] {
        text.split(whereSeparator: \.isWhitespace).map { $0.startIndex..<$0.endIndex }
    }

    func recognizeWords(in image: CGImage) async throws -> [RecognizedWord] {
        try Task.checkCancellation()
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        request.recognitionLanguages = recognitionLanguages
        // A Latin-first model can miss an entire Chinese or Japanese control
        // between two English ones even when both languages are in the list.
        request.automaticallyDetectsLanguage = true
        let handler = VNImageRequestHandler(cgImage: image, options: [:])
        try handler.perform([request])
        try Task.checkCancellation()

        var words: [RecognizedWord] = []
        for observation in request.results ?? [] {
            guard let candidate = observation.topCandidates(1).first,
                  candidate.confidence > 0.4 else { continue }
            let text = candidate.string
            for range in Self.wordRanges(in: text) {
                let box = try? candidate.boundingBox(for: range)
                words.append(RecognizedWord(
                    word: String(text[range]),
                    confidence: candidate.confidence,
                    boundingBox: box?.boundingBox ?? observation.boundingBox
                ))
            }
        }
        return words
    }
}
