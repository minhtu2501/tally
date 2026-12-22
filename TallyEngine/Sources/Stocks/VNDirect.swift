import Foundation

/// VNDirect's public price API, for the Vietnamese exchanges that Yahoo lacks. It is unofficial: there is
/// no key, contract, or published limit. Tally sends a plain request and, when refused, waits. It must
/// never work around a refusal.
public struct VNDirect: StockQuoteSource {
    public typealias Transport = @Sendable (URLRequest) async throws -> (Data, URLResponse)

    private let transport: Transport

    public init(transport: Transport? = nil) {
        self.transport = transport ?? { try await PriceRequest.send($0) }
    }

    public func quote(for symbol: String, in market: StockMarket, now: Date) async throws -> StockQuote? {
        guard market == .vietnam else { return nil }
        // Before a day's first trade, `close` only repeats the reference price, which on UPCoM is the
        // average of the day before. Asking for days with volume skips those.
        let url = URL(string:
            "https://api-finfo.vndirect.com.vn/v4/stock_prices?sort=date&q=code:\(symbol)~nmVolume:gt:0&size=5")!
        let (data, response) = try await PriceRequest.answer(to: PriceRequest.make(url), through: transport)
        try HTTPFailure.check(response, now: now)
        return try Self.decode(data, symbol: symbol, now: now)
    }

    /// Reads the newest day with a real trade. Days come newest first.
    static func decode(_ data: Data, symbol: String, now: Date) throws -> StockQuote? {
        for day in try JSONDecoder().decode(Response.self, from: data).data {
            guard day.code == symbol, let volume = day.nmVolume, volume > 0,
                  let close = day.close, close.isFinite, close > 0,
                  let asOf = day.lastTrade, asOf.timeIntervalSince(now) < 24 * 60 * 60 else { continue }
            return StockQuote(
                // Prices are in thousands of dong.
                price: close * 1_000, currencyCode: "VND", company: VietnameseListings.company(symbol) ?? symbol,
                exchange: day.floor == "UPCOM" ? "UPCoM" : day.floor ?? "Unknown exchange", asOf: asOf, fetched: now
            )
        }
        return nil
    }

    private struct Response: Decodable { let data: [Day] }

    /// One trading day. A field of an unexpected type reads as missing.
    private struct Day: Decodable {
        var code, date, time, floor: String?
        var close, nmVolume: Decimal?

        private enum Key: String, CodingKey { case code, date, time, floor, close, nmVolume }

        init(from decoder: any Decoder) throws {
            let values = try decoder.container(keyedBy: Key.self)
            code = try? values.decode(String.self, forKey: .code)
            date = try? values.decode(String.self, forKey: .date)
            time = try? values.decode(String.self, forKey: .time)
            floor = try? values.decode(String.self, forKey: .floor)
            close = try? values.decode(Decimal.self, forKey: .close)
            nmVolume = try? values.decode(Decimal.self, forKey: .nmVolume)
        }

        /// `2026-12-18` and `11:30:02`, in Vietnam time.
        var lastTrade: Date? {
            guard let date, let time, let match = time.wholeMatch(of: #/(\d\d):(\d\d):(\d\d)/#),
                  let hours = Int(match.output.1), let minutes = Int(match.output.2), let seconds = Int(match.output.3),
                  hours < 24, minutes < 60, seconds < 60 else { return nil }
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = TimeZone(secondsFromGMT: 7 * 60 * 60)!
            return GregorianDay.parse(date, calendar: calendar)?
                .addingTimeInterval(TimeInterval(hours * 3_600 + minutes * 60 + seconds))
        }
    }
}
