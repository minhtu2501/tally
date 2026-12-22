import Foundation
import XCTest
@testable import TallyEngine

/// PNJ responses recorded on 2026-12-21 with a plain request, trimmed to a few products.
enum GoldFixtures {
    /// 2026-12-21 15:00 in Vietnam, a few minutes after the recorded board.
    static let now = Date(timeIntervalSince1970: 1_797_840_000)
    /// `21/12/2026 14:54:12` in Vietnam.
    static let boardTime = Date(timeIntervalSince1970: 1_797_839_652)
    /// `21/12/2026 07:52:19` in Vietnam, when the newer board says the SJC price last changed.
    static let sjcChanged = Date(timeIntervalSince1970: 1_797_814_339)

    /// `edge-api.pnj.io/ecom-frontend/v1/get-gold-price?zone=00`: thousands of dong per chỉ.
    static let board = """
        {"data":[{"masp":"SJC","tensp":"Vàng miếng SJC 999.9","giaban":13550,"giamua":13150},\
        {"masp":"N24K","tensp":"Nhẫn Trơn PNJ 999.9","giaban":13050,"giamua":12600},\
        {"masp":"PNJ","tensp":"Vàng PNJ - Phượng Hoàng","giaban":13050,"giamua":12600},\
        {"masp":"24K","tensp":"Vàng nữ trang 999.9","giaban":12950,"giamua":12500},\
        {"masp":"RAW_9999","tensp":"Vàng nguyên liệu mua ngoài 99.99","giaban":"","giamua":11850,"note":"(*)"}],\
        "chinhanh":"hochiminh","updateDate":"21/12/2026 14:54:12"}
        """

    /// `edge-cf-api.pnj.io/ecom-frontend/v3/get-gold-price`: thousands of dong per lượng.
    static let newerBoard = """
        {"updated_text":"Giá vàng ngày:  21/12/2026 14:54:12","locations":[{"name":"TPHCM","gold_type":[\
        {"name":"PNJ","gia_ban":"130.500","gia_mua":"126.000","updated_at":"21/12/2026 14:53:55","note":""},\
        {"name":"SJC","gia_ban":"135.500","gia_mua":"131.500","updated_at":"21/12/2026 07:52:19","note":""}]}]}
        """

    /// The board with other prices and time.
    static func board(sjcSell: String = "13550", sjcBuy: String = "13150", time: String = "21/12/2026 14:54:12") -> String {
        board.replacingOccurrences(of: #""giaban":13550,"giamua":13150"#, with: #""giaban":\#(sjcSell),"giamua":\#(sjcBuy)"#)
            .replacingOccurrences(of: "21/12/2026 14:54:12", with: time)
    }

    static func snapshot() -> GoldSnapshot {
        var snapshot = GoldSnapshot()
        for quote in try! PNJGold.decode(Data(board.utf8), now: now) { snapshot.quotes[quote.type] = quote }
        return snapshot
    }

    static func temporaryFolder() -> URL {
        FileManager.default.temporaryDirectory.appending(path: "TallyGoldTests-\(UUID().uuidString)")
    }
}

/// Answers PNJ's two boards from fixtures and records each request.
actor GoldTransport {
    struct Reply: Sendable {
        var status = 200
        var body = ""
        var headers: [String: String] = [:]
        var error: URLError?
    }

    private(set) var requests: [URLRequest] = []
    var board = Reply(body: GoldFixtures.board)
    var newerBoard = Reply(body: GoldFixtures.newerBoard)

    func set(board: Reply? = nil, newerBoard: Reply? = nil) {
        if let board { self.board = board }
        if let newerBoard { self.newerBoard = newerBoard }
    }

    var hosts: [String] { requests.compactMap { $0.url?.host() } }

    func send(_ request: URLRequest) throws -> (Data, URLResponse) {
        requests.append(request)
        let reply = request.url == PNJGoldBoard.url ? newerBoard : board
        if let error = reply.error { throw error }
        let response = HTTPURLResponse(url: request.url!, statusCode: reply.status, httpVersion: nil, headerFields: reply.headers)!
        return (Data(reply.body.utf8), response)
    }

    nonisolated func sources() -> [any GoldPriceSource] {
        [PNJGold(transport: { try await self.send($0) }), PNJGoldBoard(transport: { try await self.send($0) })]
    }
}
