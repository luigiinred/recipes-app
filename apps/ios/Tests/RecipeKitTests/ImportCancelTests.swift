import XCTest
@testable import RecipeKit

final class ImportCancelTests: XCTestCase {
    override func setUp() { URLProtocol.registerClass(StubSite.self) }
    override func tearDown() { URLProtocol.unregisterClass(StubSite.self) }

    func testCancellingStopsTheImportBeforeItFinishes() async throws {
        let steps = Steps()
        let work = Task {
            try await RecipeImporter.importResult(from: URL(string: "https://slow.stub.example.com/soup")!) { steps.add($0) }
        }
        try await Task.sleep(for: .milliseconds(100))
        work.cancel()
        let result = await work.result
        XCTAssertThrowsError(try result.get())
        XCTAssertEqual(steps.finished, 0)
    }

    func testARefusedOrUnreachableSearchIsAnErrorNotAnEmptyList() async {
        do {
            _ = try await RecipeSearch.web("soup")
            XCTFail("Expected an error")
        } catch {}
        do {
            _ = try await RecipeSearch.youTube("soup")
            XCTFail("Expected an error")
        } catch {}
    }

    func testAFollowedSiteThatIsNotWordPressHasNoResultsAndNoError() async throws {
        let found = try await RecipeSearch.wordPress(site: URL(string: "https://missing.stub.example.com")!, query: "soup")
        XCTAssertEqual(found, [])
    }
}

private final class Steps: @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0
    var finished: Int { lock.withLock { count } }
    func add(_ event: ImportEvent) { if case .finished = event { lock.withLock { count += 1 } } }
}

private final class StubSite: URLProtocol, @unchecked Sendable {
    private var stopped = false

    override class func canInit(with request: URLRequest) -> Bool {
        guard let host = request.url?.host() else { return false }
        return host.hasSuffix("stub.example.com") || host.hasSuffix("duckduckgo.com") || host.hasSuffix("youtube.com")
    }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() { stopped = true }

    override func startLoading() {
        switch request.url?.host() ?? "" {
        case "slow.stub.example.com":
            Thread.detachNewThread { [self] in
                Thread.sleep(forTimeInterval: 2)
                if !stopped { answer(200) }
            }
        case "missing.stub.example.com": answer(404)
        case "html.duckduckgo.com": answer(202)
        default: client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
        }
    }

    private func answer(_ status: Int) {
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data())
        client?.urlProtocolDidFinishLoading(self)
    }
}
