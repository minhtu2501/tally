import Foundation
import XCTest
@testable import TallyEngine

/// Yahoo Finance chart responses recorded on 2026-12-18 with a plain request, trimmed to `meta`.
enum StockFixtures {
    static let now = Date(timeIntervalSince1970: 1_797_568_200)
    static let notFound = #"{"chart":{"result":null,"error":{"code":"Not Found","description":"No data found, symbol may be delisted"}}}"#

    static let recorded: [String: String] = [
        "FPT.VN": meta(#""currency":"VND","symbol":"FPT.VN","fullExchangeName":"HOSE","instrumentType":"EQUITY","regularMarketTime":1797566525,"regularMarketPrice":47900.0,"longName":"FPT Corporation""#),
        "HPG.VN": meta(#""currency":"VND","symbol":"HPG.VN","fullExchangeName":"HOSE","instrumentType":"EQUITY","regularMarketTime":1797566545,"regularMarketPrice":20000.0,"longName":"Hoa Phat Group Joint Stock Company""#),
        "VNM.VN": meta(#""currency":"VND","symbol":"VNM.VN","fullExchangeName":"HOSE","instrumentType":"EQUITY","regularMarketTime":1797566545,"regularMarketPrice":52900.0,"longName":"Vietnam Dairy Products Joint Stock Company""#),
        "VNM": meta(#""currency":"USD","symbol":"VNM","fullExchangeName":"Cboe US","instrumentType":"ETF","regularMarketTime":1797541200,"regularMarketPrice":16.06,"longName":"VanEck Vietnam ETF""#),
        "AMD": meta(#""currency":"USD","symbol":"AMD","fullExchangeName":"NasdaqGS","instrumentType":"EQUITY","regularMarketTime":1797541201,"regularMarketPrice":507.18,"longName":"Advanced Micro Devices, Inc.""#),
        "AAPL": meta(#""currency":"USD","symbol":"AAPL","fullExchangeName":"NasdaqGS","instrumentType":"EQUITY","regularMarketTime":1797541201,"regularMarketPrice":328.73,"longName":"Apple Inc.""#),
        "BRK-B": meta(#""currency":"USD","symbol":"BRK-B","fullExchangeName":"NYSE","instrumentType":"EQUITY","regularMarketTime":1797541202,"regularMarketPrice":566.62,"longName":"Berkshire Hathaway Inc.""#),
        "MSN": meta(#""currency":"USD","symbol":"MSN","fullExchangeName":"NYSE American","instrumentType":"EQUITY","regularMarketTime":1797541200,"regularMarketPrice":0.2467,"longName":"Emerson Radio Corp.""#),
        // A dead listing that still answers 200.
        "PVS": meta(#""currency":null,"symbol":"PVS","fullExchangeName":"NasdaqGS","instrumentType":"ECNQUOTE","regularMarketTime":null"#),
    ]

    /// VNDirect `/v4/stock_prices` rows recorded on 2026-12-18, trimmed to the fields Tally could use.
    static let recordedVNDirect: [String: String] = [
        "MBS": rows(#"{"code":"MBS","date":"2026-12-18","time":"11:29:57","floor":"HNX","type":"STOCK","basicPrice":14.6,"close":14.5,"average":14.5745467224547,"nmVolume":860400.0}"#),
        "FOX": rows(#"{"code":"FOX","date":"2026-12-18","time":"11:23:36","floor":"UPCOM","type":"STOCK","basicPrice":46.8,"close":47.0,"average":46.8011764705882,"nmVolume":8500.0}"#),
        // No trade since the 16th.
        "BAX": rows(#"{"code":"BAX","date":"2026-12-16","time":"15:12:06","floor":"HNX","type":"STOCK","basicPrice":29.0,"close":29.0,"average":29.0,"nmVolume":1.0}"#),
    ]

    /// The row VNDirect shows for a day without a trade yet: `close` only repeats the reference price.
    static let untradedFOX = #"{"code":"FOX","date":"2026-12-18","time":"08:01:32","floor":"UPCOM","type":"STOCK","basicPrice":46.8,"close":46.8,"average":0.0,"nmVolume":0.0}"#

    static func rows(_ rows: String...) -> String { #"{"data":[\#(rows.joined(separator: ","))],"currentPage":1}"# }

    static func meta(_ fields: String) -> String { #"{"chart":{"result":[{"meta":{\#(fields)}}],"error":null}}"# }

    /// The FPT recording with another price or time.
    static func fpt(price: String = "47900.0", time: TimeInterval = 1_797_566_525) -> String {
        recorded["FPT.VN"]!.replacingOccurrences(of: "47900.0", with: price)
            .replacingOccurrences(of: "1797566525", with: String(Int(time)))
    }

    static func ticker(_ text: String) -> StockTicker {
        StockTicker.scan(text[...])!.ticker
    }

    static func temporaryFolder() -> URL {
        FileManager.default.temporaryDirectory.appending(path: "TallyStockTests-\(UUID().uuidString)")
    }
}

/// Answers each symbol from a table and records which were asked for. VNDirect's are written `vnd:MBS`.
actor StockTransport {
    struct Reply: Sendable {
        var status = 200
        var body = ""
        var headers: [String: String] = [:]
        var error: URLError?
    }

    private(set) var requests: [URLRequest] = []
    private var replies: [String: Reply]

    init(_ replies: [String: Reply] = [:]) {
        let vndirect = StockFixtures.recordedVNDirect.map { ("vnd:\($0)", Reply(body: $1)) }
        self.replies = StockFixtures.recorded.mapValues { Reply(body: $0) }
            .merging(vndirect) { $1 }.merging(replies) { $1 }
    }

    var symbols: [String] { requests.map(Self.symbol) }
    func set(_ symbol: String, _ reply: Reply) { replies[symbol] = reply }
    func clear() { requests = [] }

    private static func symbol(_ request: URLRequest) -> String {
        guard request.url!.host() == "api-finfo.vndirect.com.vn" else { return request.url!.lastPathComponent }
        return "vnd:" + request.url!.query()!.firstMatch(of: #/code:([A-Z0-9]+)/#)!.output.1
    }

    func send(_ request: URLRequest) throws -> (Data, URLResponse) {
        requests.append(request)
        let symbol = Self.symbol(request)
        let reply = replies[symbol]
            ?? (symbol.hasPrefix("vnd:") ? Reply(body: StockFixtures.rows()) : Reply(status: 404, body: StockFixtures.notFound))
        if let error = reply.error { throw error }
        let response = HTTPURLResponse(url: request.url!, statusCode: reply.status, httpVersion: nil, headerFields: reply.headers)!
        return (Data(reply.body.utf8), response)
    }
}
