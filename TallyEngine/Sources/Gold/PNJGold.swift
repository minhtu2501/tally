import Foundation

/// A source of Vietnamese gold prices. One request returns every kind it lists, so a request never
/// reveals which gold a note uses.
public protocol GoldPriceSource: Sendable {
    /// Names the endpoint, which has its own wait between requests.
    var id: String { get }
    /// The kinds of gold it can list.
    var types: Set<GoldType> { get }
    /// Returns the sound prices the source lists, at most one for each kind. Throws when it does not
    /// answer, refuses, or lists none. The service compares them with world gold.
    func quotes(now: Date) async throws -> [GoldQuote]
}

/// PNJ's public price board, the one behind its gold price page (giavang.pnj.com.vn): SJC bars and
/// PNJ's plain 999.9 rings, in thousands of dong per chỉ. It is unofficial: there is no key, contract,
/// or published limit. Tally sends a plain request and, when refused, waits. It must never work
/// around a refusal.
public struct PNJGold: GoldPriceSource {
    public typealias Transport = @Sendable (URLRequest) async throws -> (Data, URLResponse)

    static let name = "PNJ"
    /// `zone=00` is Ho Chi Minh City; every region lists the same prices for these two kinds.
    static let url = URL(string: "https://edge-api.pnj.io/ecom-frontend/v1/get-gold-price?zone=00")!
    /// PNJ's product codes for the kinds Tally prices.
    static let codes: [String: GoldType] = ["SJC": .sjcBar, "N24K": .ring]

    public let id = "pnj-v1"
    public let types = Set(codes.values)
    private let transport: Transport

    public init(transport: Transport? = nil) {
        self.transport = transport ?? { try await PriceRequest.send($0) }
    }

    public func quotes(now: Date) async throws -> [GoldQuote] {
        let (data, response) = try await PriceRequest.answer(to: PriceRequest.make(Self.url), through: transport)
        try HTTPFailure.check(response, now: now)
        return try Self.decode(data, now: now)
    }

    static func decode(_ data: Data, now: Date) throws -> [GoldQuote] {
        let board = try JSONDecoder().decode(Board.self, from: data)
        guard let asOf = board.updateDate.flatMap(VietnamTime.parse) else { throw NoUsableGoldPrice() }
        return try GoldQuote.sound(board.data.compactMap { row in
            guard let code = row.masp, let type = codes[code], let buy = row.giamua, let sell = row.giaban else { return nil }
            // Thousands of dong per chỉ, ten chỉ to the lượng.
            return GoldQuote(type: type, product: row.tensp ?? code, buy: buy * 10_000, sell: sell * 10_000,
                             source: name, asOf: asOf, timeKind: .board, fetched: now)
        }, boardTime: asOf, now: now)
    }

    private struct Board: Decodable {
        let data: [Row]
        let updateDate: String?

        private enum Key: String, CodingKey { case data, updateDate }

        init(from decoder: any Decoder) throws {
            let values = try decoder.container(keyedBy: Key.self)
            data = try values.decode([Row].self, forKey: .data)
            updateDate = try? values.decode(String.self, forKey: .updateDate)
        }
    }

    /// One product. A field of an unexpected type, such as `""` for a price PNJ doesn't list, reads as missing.
    private struct Row: Decodable {
        var masp, tensp: String?
        var giaban, giamua: Decimal?

        private enum Key: String, CodingKey { case masp, tensp, giaban, giamua }

        init(from decoder: any Decoder) throws {
            let values = try decoder.container(keyedBy: Key.self)
            masp = try? values.decode(String.self, forKey: .masp)
            tensp = try? values.decode(String.self, forKey: .tensp)
            giaban = try? values.decode(Decimal.self, forKey: .giaban)
            giamua = try? values.decode(Decimal.self, forKey: .giamua)
        }
    }
}

/// The newer board PNJ's gold price page loads, used when the first one has no usable price. It lists SJC
/// bars with the time each price last changed, in thousands of dong per lượng written as `135.500`. Its
/// other row is named only `PNJ`, so Tally does not read rings from it.
public struct PNJGoldBoard: GoldPriceSource {
    public typealias Transport = @Sendable (URLRequest) async throws -> (Data, URLResponse)

    static let url = URL(string: "https://edge-cf-api.pnj.io/ecom-frontend/v3/get-gold-price")!
    /// Ho Chi Minh City, as for the other board.
    private static let city = "TPHCM"

    public let id = "pnj-v3"
    public let types: Set<GoldType> = [.sjcBar]
    private let transport: Transport

    public init(transport: Transport? = nil) {
        self.transport = transport ?? { try await PriceRequest.send($0) }
    }

    public func quotes(now: Date) async throws -> [GoldQuote] {
        let (data, response) = try await PriceRequest.answer(to: PriceRequest.make(Self.url), through: transport)
        try HTTPFailure.check(response, now: now)
        return try Self.decode(data, now: now)
    }

    static func decode(_ data: Data, now: Date) throws -> [GoldQuote] {
        let board = try JSONDecoder().decode(Board.self, from: data)
        let rows = board.locations.filter { $0.name == city }.flatMap(\.gold_type)
        return try GoldQuote.sound(rows.compactMap { row in
            guard row.name == "SJC", let buy = row.gia_mua.flatMap(thousands), let sell = row.gia_ban.flatMap(thousands),
                  let changed = row.updated_at.flatMap(VietnamTime.parse) else { return nil }
            return GoldQuote(type: .sjcBar, product: "Vàng miếng SJC", buy: buy * 1_000, sell: sell * 1_000,
                             source: PNJGold.name, asOf: changed, timeKind: .lastChange,
                             boardTime: board.updated, fetched: now)
        }, boardTime: board.updated, now: now)
    }

    /// `135.500`: whole thousands, grouped with periods.
    private static func thousands(_ text: String) -> Decimal? {
        guard text.wholeMatch(of: #/\d{1,3}(\.\d{3})*/#) != nil else { return nil }
        return Decimal(string: text.replacingOccurrences(of: ".", with: ""), locale: Locale(identifier: "en_US_POSIX"))
    }

    private struct Board: Decodable {
        struct Location: Decodable {
            let name: String?
            let gold_type: [Row]
        }
        let locations: [Location]
        /// The time in `Giá vàng ngày:  21/12/2026 14:54:12`, or nil when it is not readable.
        let updated: Date?

        private enum Key: String, CodingKey { case locations, updated_text }

        init(from decoder: any Decoder) throws {
            let values = try decoder.container(keyedBy: Key.self)
            locations = try values.decode([Location].self, forKey: .locations)
            updated = (try? values.decode(String.self, forKey: .updated_text))?
                .firstMatch(of: #/\d{1,2}/\d{1,2}/\d{4} \d{1,2}:\d{2}(?::\d{2})?/#)
                .flatMap { VietnamTime.parse(String($0.output)) }
        }
    }

    /// A field of an unexpected type reads as missing.
    private struct Row: Decodable {
        var name, gia_ban, gia_mua, updated_at: String?

        private enum Key: String, CodingKey { case name, gia_ban, gia_mua, updated_at }

        init(from decoder: any Decoder) throws {
            let values = try decoder.container(keyedBy: Key.self)
            name = try? values.decode(String.self, forKey: .name)
            gia_ban = try? values.decode(String.self, forKey: .gia_ban)
            gia_mua = try? values.decode(String.self, forKey: .gia_mua)
            updated_at = try? values.decode(String.self, forKey: .updated_at)
        }
    }
}

enum VietnamTime {
    /// `21/12/2026 14:54:12`, in Vietnam time.
    static func parse(_ text: String) -> Date? {
        guard let match = text.trimmingCharacters(in: .whitespaces)
            .wholeMatch(of: #/(\d{1,2})/(\d{1,2})/(\d{4}) (\d{1,2}):(\d{2})(?::(\d{2}))?/#) else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 7 * 60 * 60)!
        let components = DateComponents(
            year: Int(match.output.3), month: Int(match.output.2), day: Int(match.output.1),
            hour: Int(match.output.4), minute: Int(match.output.5), second: match.output.6.flatMap { Int($0) } ?? 0
        )
        guard let date = calendar.date(from: components),
              calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
                == DateComponents(year: components.year, month: components.month, day: components.day,
                                  hour: components.hour, minute: components.minute) else { return nil }
        return date
    }
}
