import Foundation

/// The bank account people pay into, and the tag that means its owner in settle-up lines.
public struct TransferAccount: Equatable, Sendable {
    public let bank: VietnameseBank
    public let number: String
    /// Nil when it isn't filled in.
    public let holder: String?
    /// The `TagName` key.
    let tag: String

    /// Reads what was typed in Settings. Nil until the bank, account number and tag are filled in and valid.
    public init?(bankBIN: String?, number: String, holder: String, tag: String) {
        let number = Self.cleanedNumber(number)
        guard let bank = bankBIN.flatMap(VietnameseBank.named(byBIN:)),
              TransferQRPayload.isAccountNumber(number), let tag = Self.tagKey(tag) else { return nil }
        let holder = holder.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        self.bank = bank
        self.number = number
        self.holder = holder.isEmpty ? nil : holder
        self.tag = tag
    }

    /// What is wrong with a typed account number, or nil when it is empty or valid.
    public static func numberProblem(_ typed: String) -> String? {
        let number = cleanedNumber(typed)
        guard !number.isEmpty, !TransferQRPayload.isAccountNumber(number) else { return nil }
        if number.contains(where: \.isNewline) { return "Type one account number, on one line." }
        return number.count > TransferQRPayload.maximumAccountLength
            ? "An account number has at most \(TransferQRPayload.maximumAccountLength) characters. This one has \(number.count)."
            : "Use only the digits 0–9 and letters without accents."
    }

    /// What is wrong with a typed tag, or nil when it is empty or valid.
    public static func tagProblem(_ typed: String) -> String? {
        guard !typed.allSatisfy(\.isWhitespace), tagKey(typed) == nil else { return nil }
        return "Type one tag, such as #an: a letter, then letters, digits, - or _."
    }

    /// One code per transfer to the owner that the last settle-up line of `lines` shows, in the order it shows them.
    /// Empty when that line has no result or isn't in dong or plain numbers; an earlier line never stands in for it.
    /// `title` is the note's, for the transfer message.
    public func codes(for lines: some BidirectionalCollection<LineResult>, title: String = "",
                      formatter: any ValueFormatting, locale: Locale) -> [TransferCode] {
        guard let line = lines.last(where: \.isSettleUp), let settlement = line.settlement else { return [] }
        let title = Self.plainTitle(title)
        var purposes: Set<String> = []
        return settlement.shownTransfers(formatter: formatter, locale: locale, isMarketDerived: line.isMarketDerived)
            .compactMap { transfer in
                guard TagName.key(transfer.to) == tag, let amount = Self.wholeDong(transfer.amount) else { return nil }
                let purpose = Self.purpose(payer: transfer.from, title: title, besides: purposes)
                guard let payload = TransferQRPayload.text(bankBIN: bank.bin, accountNumber: number, amount: amount,
                                                           purpose: purpose) else { return nil }
                purposes.insert(purpose.lowercased())
                return TransferCode(
                    payer: transfer.from,
                    amount: formatter.format(.money(amount, currencyCode: "VND"), locale: locale),
                    payload: payload
                )
            }
    }

    /// `lan tra tien di da lat`, "lan pays back for Đi Đà Lạt", in at most 25 characters. The payer is cut as if
    /// there were no title, `tra tien` is never cut, and the title gets what is left, cut at a word where it can be,
    /// or is left out when fewer than three characters would be left. Payers whose names read the same without
    /// accents, or once cut to fit, get a number, as in `tuan tra tien 2 di da lat`, so the owner can tell their
    /// transfers apart; the number comes before the title's characters. `taken` is in lowercase.
    private static func purpose(payer: String, title: String, besides taken: Set<String>) -> String {
        let limit = TransferQRPayload.maximumPurposeLength
        var number = 1
        while true {
            let ending = number == 1 ? " tra tien" : " tra tien \(number)"
            let name = TransferQRPayload.plainText(payer, limit: limit - ending.count)
            var purpose = (name + ending).trimmingCharacters(in: .whitespaces)
            let room = limit - purpose.count - 1
            if !title.isEmpty, room >= 3 {
                var cut = String(title.prefix(room))
                if cut.count < title.count, title[title.index(title.startIndex, offsetBy: room)] != " ",
                   let space = cut.lastIndex(of: " ") {
                    cut = String(cut[..<space])
                }
                cut = cut.trimmingCharacters(in: .whitespaces)
                if cut.count >= 3 { purpose += " " + cut }
            }
            if !taken.contains(purpose.lowercased()) { return purpose }
            number += 1
        }
    }

    /// The title in lowercase without accents, or empty for a note named `Untitled` or `Untitled 2`.
    static func plainTitle(_ title: String) -> String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.range(of: #"^Untitled( [0-9]+)?$"#, options: [.regularExpression, .caseInsensitive]) != nil { return "" }
        return TransferQRPayload.plainText(trimmed, limit: Int.max).lowercased()
    }

    private static func wholeDong(_ value: Value) -> Decimal? {
        switch value {
        case .number(var amount), .money(var amount, currencyCode: "VND"):
            var rounded = Decimal()
            NSDecimalRound(&rounded, &amount, 0, .plain)
            return rounded > 0 ? rounded : nil
        default:
            return nil
        }
    }

    /// The number without spaces, since they are often printed and copied in groups. A line break between digits
    /// stays, and makes it invalid: it may separate two numbers.
    public static func cleanedNumber(_ typed: String) -> String {
        String(typed.trimmingCharacters(in: .whitespacesAndNewlines).filter { $0.isNewline || !$0.isWhitespace })
    }

    public static func cleanedTag(_ typed: String) -> String {
        typed.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// The key of a tag typed with or without `#`, or nil when a note wouldn't read it as one tag.
    private static func tagKey(_ typed: String) -> String? {
        let name = cleanedTag(typed)
        let tag = name.hasPrefix("#") ? name : "#" + name
        var lexer = ParserLexer(tag, readsTagTotals: true)
        let lexemes = lexer.scan().0
        guard lexemes.count == 1, case .tag(let key) = lexemes[0].kind, lexemes[0].spelling == tag else { return nil }
        return key
    }
}

/// What the image shows for one payer.
public struct TransferCode: Equatable, Sendable {
    /// As the settle-up line writes the tag, without `#`.
    public let payer: String
    /// The amount the code asks for, in whole dong.
    public let amount: String
    /// The text in the QR code.
    public let payload: String
}
