import Foundation
import XCTest
@testable import HoverTranslate

@MainActor
final class TranslationServiceTests: XCTestCase {
    private func response(_ request: URLRequest, status: Int = 200, body: String = #"[[["翻","A"],["譯","B"]]]"#) -> (Data, URLResponse) {
        (Data(body.utf8), HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!)
    }

    func testPreservesEveryQueryCharacterInOneParameter() async throws {
        let selection = "C++ & R&D = 100% #1?\n繁體中文 ✂️ / x+y &tl=ja"
        let service = TranslationService { request in
            let url = try XCTUnwrap(request.url)
            XCTAssertEqual(url.scheme, "https")
            XCTAssertEqual(url.host, "translate.googleapis.com")
            XCTAssertEqual(url.path, "/translate_a/single")
            // Query form decoders interpret a literal + as a space.
            let raw = try XCTUnwrap(url.query)
            let fields = raw.split(separator: "&").map { $0.replacingOccurrences(of: "+", with: " ").removingPercentEncoding }
            XCTAssertEqual(fields, ["client=gtx", "sl=auto", "tl=zh-TW", "dt=t", "q=" + selection])
            XCTAssertEqual(request.timeoutInterval, 5)
            XCTAssertEqual(request.cachePolicy, .reloadIgnoringLocalCacheData)
            return self.response(request)
        }
        let result = try await service.translate("  " + selection + "  ")
        XCTAssertEqual(result, "翻譯")
    }

    func testRepeatedAndTrivialInputAvoidsUnnecessaryRequests() async throws {
        var requests = 0
        let service = TranslationService { request in
            requests += 1
            return self.response(request)
        }
        for trivial in ["", "   ", "字", "👩🏽‍💻"] {
            let result = try await service.translate(trivial)
            XCTAssertEqual(result, trivial)
        }
        XCTAssertEqual(requests, 0)
        _ = try await service.translate("test")
        _ = try await service.translate("  test\n")
        service.setTargetLanguage(code: "zh-Hant")
        _ = try await service.translate("test")
        XCTAssertEqual(requests, 1)
        service.setTargetLanguage(code: "zh-Hans")
        XCTAssertEqual(service.targetLanguageCode, "zh-CN")
        _ = try await service.translate("test")
        XCTAssertEqual(requests, 2)
        service.clearCache()
        _ = try await service.translate("test")
        XCTAssertEqual(requests, 3)
    }

    func testErrorsAndEmptyTranslationsAreNeverCached() async throws {
        var requests = 0
        let service = TranslationService { request in
            requests += 1
            switch requests {
            case 1: return self.response(request, status: 429)
            case 2: return self.response(request, body: "[]")
            case 3: return self.response(request, body: "[[[]]]")
            default: return self.response(request)
            }
        }
        for _ in 1...3 {
            do {
                _ = try await service.translate("sample")
                XCTFail("Expected a failed translation")
            } catch {
                XCTAssertTrue(error is TranslationError)
            }
        }
        let value = try await service.translate("sample")
        XCTAssertEqual(value, "翻譯")
        XCTAssertEqual(requests, 4)
    }

    func testLanguageSwitchCannotCacheOrReturnAnOldResponse() async throws {
        var continuation: CheckedContinuation<Void, Never>?
        var requests = 0
        let service = TranslationService { request in
            requests += 1
            if requests == 1 {
                await withCheckedContinuation { continuation = $0 }
                return self.response(request, body: #"[[["old"]]]"#)
            }
            XCTAssertTrue(request.url!.query!.contains("tl=ja"))
            return self.response(request, body: #"[[["new"]]]"#)
        }
        let loading = Task { try await service.translate("unchanged") }
        let deadline = ContinuousClock.now + .seconds(2)
        while continuation == nil && ContinuousClock.now < deadline { await Task.yield() }
        let pending = try XCTUnwrap(continuation)
        service.setTargetLanguage(code: "ja")
        pending.resume()
        do {
            _ = try await loading.value
            XCTFail("Expected the old response to be discarded")
        } catch is CancellationError {}
        let result = try await service.translate("unchanged")
        XCTAssertEqual(result, "new")
        XCTAssertEqual(requests, 2)
    }

    func testMalformedMiddleFragmentDoesNotReturnOrCacheAPartialTranslation() async throws {
        var calls = 0
        let service = TranslationService { request in
            calls += 1
            return self.response(request, body: calls == 1
                ? #"[[["start"],[null],["end"]]]"#
                : #"[[["complete"]]]"#)
        }
        do {
            _ = try await service.translate("source")
            XCTFail("Silently dropped a malformed fragment")
        } catch TranslationError.parseError {}
        let recovered = try await service.translate("source")
        XCTAssertEqual(recovered, "complete")
        XCTAssertEqual(calls, 2)
    }

    func testLongSelectionUsesBoundedURLsWithoutLosingParagraphsOrSpecialCharacters() async throws {
        var requests = 0
        var longest = 0
        let sample = (1...150).map {
            "第 \($0) 場。  👩🏽‍💻 e\u{301}：C++ 與 R&D | 25% #? / +"
        }.joined(separator: "\r\n\r\n")
        let service = TranslationService { request in
            requests += 1
            let url = try XCTUnwrap(request.url)
            longest = max(longest, url.absoluteString.utf8.count)
            let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems
            let piece = try XCTUnwrap(query?.first { $0.name == "q" }?.value)
            XCTAssertFalse(piece.isEmpty)
            let data = try JSONSerialization.data(withJSONObject: [[[piece]]])
            return (data, self.response(request).1)
        }
        let output = try await service.translate(sample)
        XCTAssertTrue(output.utf8.elementsEqual(sample.utf8))
        XCTAssertGreaterThan(requests, 1)
        XCTAssertLessThanOrEqual(longest, 7168)
        let count = requests
        _ = try await service.translate(sample)
        XCTAssertEqual(requests, count)
    }

    func testCacheEvictsOneColdEntryInsteadOfDroppingHalfTheRecentWords() async throws {
        var requests = 0
        let service = TranslationService { request in
            requests += 1
            return self.response(request)
        }
        for index in 0..<300 { _ = try await service.translate("word \(index)") }
        _ = try await service.translate("word 0") // Refresh the first word.
        _ = try await service.translate("word 300")
        for index in 0...300 where index != 1 { _ = try await service.translate("word \(index)") }
        XCTAssertEqual(requests, 301)
        _ = try await service.translate("word 1")
        XCTAssertEqual(requests, 302)
    }

    func testCacheAlsoBoundsTheBytesInLongResults() async throws {
        var requests = 0
        let large = String(repeating: "文", count: 35_000)
        let service = TranslationService { request in
            requests += 1
            return self.response(request, body: "[[[\"\(large)\"]]]")
        }
        for index in 0..<11 { _ = try await service.translate("source \(index)") }
        _ = try await service.translate("source 10")
        XCTAssertEqual(requests, 11)
        _ = try await service.translate("source 0")
        XCTAssertEqual(requests, 12)
    }

    func testNoPartialRequestWhenTheLastGraphemeCannotFit() async throws {
        var requests = 0
        let service = TranslationService { request in
            requests += 1
            return self.response(request)
        }
        for sample in [
            String(repeating: "a", count: 25_000),
            String(repeating: "天", count: 900) + "e" + String(repeating: "\u{301}", count: 1800)
        ] {
            do {
                _ = try await service.translate(sample)
                XCTFail("Expected the entire selection to be declined before transmission")
            } catch TranslationError.selectionTooLong {}
        }
        XCTAssertEqual(requests, 0)
    }

    func testChangingLanguageOrPausingDuringAChunkStopsLaterRequests() async throws {
        let sample = String(repeating: "製作。", count: 900)
        for changeLanguage in [false, true] {
            var calls = 0
            var continuation: CheckedContinuation<Void, Never>?
            let service = TranslationService { request in
                calls += 1
                if calls == 2 { await withCheckedContinuation { continuation = $0 } }
                return self.response(request)
            }
            let pending = Task { try await service.translate(sample) }
            let deadline = ContinuousClock.now + .seconds(2)
            while continuation == nil && ContinuousClock.now < deadline { await Task.yield() }
            if changeLanguage { service.setTargetLanguage(code: "ja") }
            else { service.clearCache() }
            try XCTUnwrap(continuation).resume()
            do {
                _ = try await pending.value
                XCTFail("Expected a cancelled multi-part translation")
            } catch is CancellationError {}
            XCTAssertEqual(calls, 2)
            _ = try await service.translate(sample)
            XCTAssertGreaterThan(calls, 4)
        }
    }

    func testAFailedMiddleRequestLeavesNoPartialCacheEntry() async throws {
        let source = String(repeating: "再試一次。", count: 500)
        var calls = 0
        let service = TranslationService { request in
            calls += 1
            return self.response(request, status: calls == 2 ? 500 : 200)
        }
        do { _ = try await service.translate(source); XCTFail("Expected HTTP error") }
        catch TranslationError.httpError {}
        XCTAssertEqual(calls, 2)
        let recovered = try await service.translate(source)
        let plan = try TranslationRequests(source, target: "zh-TW")
        XCTAssertEqual(recovered, String(repeating: "翻譯", count: plan.parts.count))
        XCTAssertEqual(calls, plan.parts.count + 2)
        _ = try await service.translate(source)
        XCTAssertEqual(calls, plan.parts.count + 2)
    }

    func testUnexpectedOriginAndNetworkErrorsCannotExposeTheQueryOrPoisonTheCache() async throws {
        let source = "sample-with-private-text"
        var requests = 0
        let service = TranslationService { request in
            requests += 1
            switch requests {
            case 1:
                let unexpected = URL(string: "https://example.invalid/foreign")!
                let response = HTTPURLResponse(url: unexpected, statusCode: 200, httpVersion: nil, headerFields: nil)!
                return (self.response(request).0, response)
            case 2:
                throw NSError(domain: "Stub", code: 1, userInfo: [NSLocalizedDescriptionKey: source])
            default:
                return self.response(request)
            }
        }
        for _ in 1...2 {
            do { _ = try await service.translate(source); XCTFail("Expected a local error") }
            catch {
                XCTAssertTrue(error is TranslationError)
                XCTAssertFalse(error.localizedDescription.contains(source))
            }
        }
        let result = try await service.translate(source)
        XCTAssertEqual(result, "翻譯")
        XCTAssertEqual(requests, 3)
    }

    func testHardSplitsStayOnGraphemeBoundariesAcrossLanguages() throws {
        for pattern in ["👨‍👩‍👧‍👦", "A\u{030A}🇭🇰", "節奏", "a", "   \r\n", "+&?#"] {
            // Include non-whitespace text on both sides of a long separator.
            let sample = "Start " + String(repeating: pattern, count: 14_000 / pattern.utf8.count) + " End"
            let plan = try TranslationRequests(sample, target: "ja")
            var joined = ""
            let boundaries = Set(sample.indices.map { sample.utf8.distance(from: sample.startIndex, to: $0) } + [sample.utf8.count])
            for part in plan.parts {
                let url = try XCTUnwrap(part.request.url)
                let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems
                let input = try XCTUnwrap(items?.first { $0.name == "q" }?.value)
                XCTAssertLessThanOrEqual(url.absoluteString.utf8.count, 7168)
                XCTAssertFalse(input.isEmpty)
                joined += input
                XCTAssertTrue(boundaries.contains(joined.utf8.count))
                joined += part.separator
                XCTAssertTrue(boundaries.contains(joined.utf8.count))
            }
            XCTAssertTrue(joined.utf8.elementsEqual(sample.utf8))
        }
    }
}
