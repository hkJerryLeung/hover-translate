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
}
