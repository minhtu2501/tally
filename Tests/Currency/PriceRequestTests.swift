import Foundation
import XCTest
@testable import TallyEngine

/// Price sources may only answer from the host Tally asked, over HTTPS.
final class PriceRequestTests: XCTestCase {
    private let source = URL(string: "https://prices.example/board")!

    func testRedirectsStayAtTheSameHostOverHTTPS() async throws {
        for (target, isFollowed) in [
            ("https://prices.example/v2/board", true), ("https://PRICES.example/v2/board", true),
            ("https://elsewhere.example/board", false), ("https://prices.example.elsewhere.example/board", false),
            ("http://prices.example/board", false),
        ] {
            let configuration = URLSessionConfiguration.ephemeral
            configuration.protocolClasses = [RedirectingHost.self]
            RedirectingHost.start(redirecting: source, to: URL(string: target)!)
            let session = URLSession(configuration: configuration)
            defer { session.invalidateAndCancel() }
            let (data, response) = try await PriceRequest.send(PriceRequest.make(source), in: session)
            XCTAssertEqual((response as? HTTPURLResponse)?.statusCode, isFollowed ? 200 : 302, target)
            XCTAssertEqual(String(decoding: data, as: UTF8.self), isFollowed ? "prices" : "", target)
            // A refused address never gets a request.
            XCTAssertEqual(RedirectingHost.requested.map(\.absoluteString), isFollowed ? [source.absoluteString, target] : [source.absoluteString])
        }
    }

    /// Whatever carries the request, every price source rejects an answer from another address.
    func testEverySourceRejectsAnAnswerFromAnotherAddress() async throws {
        let folder = GoldFixtures.temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        for address in ["https://elsewhere.example/board", "http://"] {
            @Sendable func answer(_ request: URLRequest) -> (Data, URLResponse) {
                let url = address == "http://"
                    ? URL(string: request.url!.absoluteString.replacingOccurrences(of: "https://", with: address))! : URL(string: address)!
                let body = request.url == PNJGoldBoard.url ? GoldFixtures.newerBoard : GoldFixtures.board
                return (Data(body.utf8), HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!)
            }
            let coins = CoinPriceService(scheduleURL: folder.appending(path: "\(UUID()).json"), transport: { answer($0) })
            let currencies = CurrencyRateService(cacheURL: folder.appending(path: "\(UUID()).json"), transport: { answer($0) })
            let sources: [(String, () async throws -> Void)] = [
                ("PNJ", { _ = try await PNJGold(transport: { answer($0) }).quotes(now: GoldFixtures.now) }),
                ("PNJ's newer board", { _ = try await PNJGoldBoard(transport: { answer($0) }).quotes(now: GoldFixtures.now) }),
                ("Yahoo", { _ = try await YahooFinance(transport: { answer($0) }).quote(for: "FPT", in: .vietnam, now: .now) }),
                ("VNDirect", { _ = try await VNDirect(transport: { answer($0) }).quote(for: "MBS", in: .vietnam, now: .now) }),
                ("CoinGecko", { try await coins.refresh(for: ["BTC"], isActive: true) }),
                ("the currency table", { try await currencies.refresh() }),
            ]
            for (name, ask) in sources {
                do {
                    try await ask()
                    XCTFail("\(name) accepted \(address)")
                } catch {
                    XCTAssertTrue(error is UnexpectedHost, "\(name): \(error)")
                }
            }
        }
    }
}

/// Redirects one address and answers every other with `prices`, without the network.
private final class RedirectingHost: URLProtocol, @unchecked Sendable {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var redirect: (from: URL, to: URL)?
    nonisolated(unsafe) private static var urls: [URL] = []

    static func start(redirecting source: URL, to target: URL) {
        lock.withLock {
            redirect = (source, target)
            urls = []
        }
    }

    static var requested: [URL] { lock.withLock { urls } }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        let url = request.url!
        let target = Self.lock.withLock {
            Self.urls.append(url)
            return Self.redirect?.from == url ? Self.redirect?.to : nil
        }
        if let target {
            let response = HTTPURLResponse(url: url, statusCode: 302, httpVersion: nil, headerFields: ["Location": target.absoluteString])!
            var next = request
            next.url = target
            client?.urlProtocol(self, wasRedirectedTo: next, redirectResponse: response)
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        } else {
            client?.urlProtocol(self, didReceive: HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: Data("prices".utf8))
        }
        client?.urlProtocolDidFinishLoading(self)
    }
}
