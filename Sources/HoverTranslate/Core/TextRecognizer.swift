import Foundation
import Vision
import CoreGraphics

/// Performs OCR text recognition on captured screen images
class TextRecognizer {
    
    /// Result of text recognition
    struct RecognizedText {
        let text: String
        let confidence: Float
        let boundingBox: CGRect  // Normalized coordinates (0-1)
    }
    
    /// A single word with its position
    struct RecognizedWord {
        let word: String
        let confidence: Float
        let boundingBox: CGRect  // Normalized coordinates (0-1)
    }
    
    /// Supported recognition languages
    var recognitionLanguages: [String] = ["en", "zh-Hans", "zh-Hant", "ja", "ko", "fr", "de", "es", "it", "pt"]
    
    /// Recognize text and extract individual words with positions
    func recognizeWords(in image: CGImage) async throws -> [RecognizedWord] {
        return try await withCheckedThrowingContinuation { continuation in
            let request = VNRecognizeTextRequest { request, error in
                if let error = error {
                    continuation.resume(throwing: error)
                    return
                }
                
                guard let observations = request.results as? [VNRecognizedTextObservation] else {
                    continuation.resume(returning: [])
                    return
                }
                
                var words: [RecognizedWord] = []
                
                for observation in observations {
                    guard let candidate = observation.topCandidates(1).first,
                          candidate.confidence > 0.4 else { continue }
                    
                    let fullText = candidate.string
                    // Split into words
                    let wordParts = fullText.components(separatedBy: .whitespaces).filter { !$0.isEmpty }
                    
                    for wordStr in wordParts {
                        // Try to get bounding box for this specific word
                        if let range = fullText.range(of: wordStr) {
                            let nsRange = NSRange(range, in: fullText)
                            if let box = try? candidate.boundingBox(for: range) {
                                words.append(RecognizedWord(
                                    word: wordStr,
                                    confidence: candidate.confidence,
                                    boundingBox: box.boundingBox
                                ))
                            } else {
                                // Fallback: use the entire observation's bounding box
                                words.append(RecognizedWord(
                                    word: wordStr,
                                    confidence: candidate.confidence,
                                    boundingBox: observation.boundingBox
                                ))
                            }
                        }
                    }
                }
                
                continuation.resume(returning: words)
            }
            
            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = true
            request.recognitionLanguages = recognitionLanguages
            request.customWords = []
            
            let handler = VNImageRequestHandler(cgImage: image, options: [:])
            do {
                try handler.perform([request])
            } catch {
                continuation.resume(throwing: error)
            }
        }
    }
    
    /// Find the word closest to the center of the image (cursor position)
    func findWordClosestToCenter(_ words: [RecognizedWord]) -> RecognizedWord? {
        guard !words.isEmpty else { return nil }
        
        let center = CGPoint(x: 0.5, y: 0.5)
        
        return words.min(by: { a, b in
            let aDist = hypot(a.boundingBox.midX - center.x, a.boundingBox.midY - center.y)
            let bDist = hypot(b.boundingBox.midX - center.x, b.boundingBox.midY - center.y)
            return aDist < bDist
        })
    }
}
