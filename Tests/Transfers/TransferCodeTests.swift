import Foundation
@testable import TallyEngine
import XCTest

/// The text in a transfer QR code, the account typed in Settings, and which transfers get a code.
/// Account numbers and names here are invented.
final class TransferCodeTests: XCTestCase {
    private let vietnamese = Locale(identifier: "vi_VN")
    private let account = TransferAccount(bankBIN: "970436", number: "0012345678999", holder: "NGUYEN VAN AN", tag: "#an")!

    // MARK: Payload

    func testChecksumMatchesPublishedExamples() {
        // NAPAS specification 1.5.2, sections 6.3.1, 6.3.2, 6.3.3 and 6.3.4, then the README of the npm package napas-qr 1.0.4.
        // The first one is as printed: its account number is one character longer than its length says.
        for example in [
            "00020101021138570010A00000072701270006970403011200110123456780208QRIBFTTA53037045802VN6304F4E5",
            "00020101021138600010A00000072701300006970403011697040311012345670208QRIBFTTC53037045802VN63044F52",
            "00020101021238570010A00000072701270006970403011300110123456780208QRIBFTTA530370454061800005802VN62340107NPS68690819thanh toan don hang63042E2E",
            "00020101021238600010A00000072701300006970403011697040311012345670208QRIBFTTC530370454061800005802VN62340107NPS68690819thanh toan don hang6304A203",
            "00020101021238530010A0000007270123000697041601092245284790208QRIBFTTA53037045405100005802VN62340107NPS68690819TRANSFER TO SOMEONE6304AC13",
        ] {
            XCTAssertEqual(TransferQRPayload.checksum(String(example.dropLast(4))), String(example.suffix(4)), example)
        }
    }

    func testFieldsMatchThePublishedAccountTransferExample() throws {
        // Section 6.3.3 without its bill number, which Tally doesn't use.
        let text = try XCTUnwrap(TransferQRPayload.text(bankBIN: "970403", accountNumber: "0011012345678", amount: 180_000,
                                                        purpose: "thanh toan don hang"))
        XCTAssertEqual(String(text.dropLast(4)), "00020101021238570010A00000072701270006970403011300110123456780208QRIBFTTA"
                       + "530370454061800005802VN62230819thanh toan don hang6304")
    }

    func testWholePayload() {
        // The checksum was worked out with Python's binascii.crc_hqx.
        XCTAssertEqual(TransferQRPayload.text(bankBIN: "970436", accountNumber: "0012345678999", amount: 166_667, purpose: "lan tra tien"),
                       "00020101021238570010A00000072701270006970436011300123456789990208QRIBFTTA530370454061666675802VN62160812lan tra tien630459EA")
    }

    func testAmountAndAccountLimits() {
        func text(_ account: String = "123", _ amount: Decimal = 1, bin: String = "970436") -> String? {
            TransferQRPayload.text(bankBIN: bin, accountNumber: account, amount: amount, purpose: "")
        }
        XCTAssertNotNil(text(String(repeating: "9", count: 19)))
        XCTAssertNotNil(text("VQR0012Ab"))
        for account in [String(repeating: "9", count: 20), "", "12 34", "12-34", "số1", "１２３", "12\n"] { XCTAssertNil(text(account), account) }
        XCTAssertNotNil(text("123", 9_999_999_999_999))
        for amount: Decimal in [0, -5, Decimal(string: "1.5")!, 10_000_000_000_000] { XCTAssertNil(text("123", amount), "\(amount)") }
        for bin in ["97043", "97043a", ""] { XCTAssertNil(text(bin: bin), bin) }
        XCTAssertEqual(text()?.contains("5802VN6304"), true, "Without a purpose the additional data is left out")
    }

    func testPurposeHasNoAccents() {
        func plain(_ text: String) -> String { TransferQRPayload.plainText(text, limit: 25) }
        XCTAssertEqual(plain("Đặng Thị Hường trả tiền"), "Dang Thi Huong tra tien")
        XCTAssertEqual(plain("đường".decomposedStringWithCanonicalMapping), "duong")
        XCTAssertEqual(plain("anh_tú-2 🍜 (nợ)"), "anh tu 2 no")
        XCTAssertEqual(plain("🍜"), "")
        XCTAssertEqual(plain("a b c d e f g h i j k l m n o").count, 25)
        XCTAssertEqual(TransferQRPayload.plainText("abc def", limit: 4), "abc", "No space is left at the cut")
    }

    // MARK: Banks

    /// Copied by hand from the State Bank of Vietnam's list, so a mistyped digit in the app's list fails here.
    func testEveryBankNumberMatchesTheStateBankList() {
        let expected = [
            "Saigonbank": "970400", "Sacombank": "970403", "Agribank": "970405", "Vikki Bank (formerly DongA Bank)": "970406",
            "Techcombank": "970407", "GPBank": "970408", "Bac A Bank": "970409", "Standard Chartered": "970410",
            "PVcomBank": "970412", "MBV (formerly OceanBank)": "970414", "VietinBank": "970415", "ACB": "970416",
            "BIDV": "970418", "NCB": "970419", "VRB (Vietnam-Russia Bank)": "970421", "MB Bank": "970422",
            "TPBank": "970423", "Shinhan Bank": "970424", "ABBANK": "970425", "MSB": "970426", "VietABank": "970427",
            "Nam A Bank": "970428", "SCB": "970429", "PGBank": "970430", "Eximbank": "970431", "VPBank": "970432",
            "VietBank": "970433", "Indovina Bank": "970434", "Vietcombank": "970436", "HDBank": "970437",
            "BaoVietBank": "970438", "Public Bank": "970439", "SeABank": "970440", "VIB": "970441",
            "Hong Leong Bank": "970442", "SHB": "970443", "VCBNeo (formerly CB)": "970444", "Co-opBank": "970446",
            "OCB": "970448", "LPBank": "970449", "KienLongBank": "970452", "BVBank (Viet Capital Bank)": "970454",
            "Woori Bank": "970457", "UOB": "970458", "Kookmin Bank Hanoi": "970462", "Kookmin Bank Ho Chi Minh City": "970463",
        ]
        let banks = VietnameseBank.all
        XCTAssertEqual(banks.count, 46)
        XCTAssertEqual(Dictionary(banks.map { ($0.name, $0.bin) }, uniquingKeysWith: { first, _ in first }), expected)
        XCTAssertEqual(banks.map(\.name), banks.map(\.name).sorted { $0.lowercased() < $1.lowercased() })
        XCTAssertEqual(VietnameseBank.named(byBIN: "970415")?.name, "VietinBank")
    }

    // MARK: Account

    func testAccountNeedsBankNumberAndTag() {
        func make(_ bin: String? = "970436", _ number: String = "123", _ holder: String = "", _ tag: String = "an") -> TransferAccount? {
            TransferAccount(bankBIN: bin, number: number, holder: holder, tag: tag)
        }
        XCTAssertNotNil(make())
        XCTAssertNil(make()?.holder)
        XCTAssertNil(make(nil))
        XCTAssertNil(make("000000"))
        XCTAssertNil(make("970436", " "))
        XCTAssertNil(make("970436", "123", "", ""))
        XCTAssertNil(make("970436", "123", "", "#"))
        XCTAssertEqual(make("970436", " 0012 3456 78 ")?.number, "0012345678")
        XCTAssertEqual(make("970436", "1", "  Nguyễn  Văn An ")?.holder, "Nguyễn Văn An")
        XCTAssertNil(make("970436", "0012\n3456"), "Two lines may be two numbers")
        XCTAssertEqual(make("970436", "\n 0012 3456\r\n", "", "#an\n")?.number, "00123456")
        XCTAssertEqual(make("970436", "1", "", " #An "), make("970436", "1", "", "an"))
    }

    func testProblems() {
        for fine in ["", "  ", "0012 3456", "ABC123"] { XCTAssertNil(TransferAccount.numberProblem(fine), fine) }
        XCTAssertEqual(TransferAccount.numberProblem("0012.3456"), "Use only the digits 0–9 and letters without accents.")
        XCTAssertEqual(TransferAccount.numberProblem("12345678901234567890"), "An account number has at most 19 characters. This one has 20.")
        XCTAssertEqual(TransferAccount.numberProblem("0012\n3456"), "Type one account number, on one line.")
        XCTAssertNil(TransferAccount.numberProblem("0012 3456\n"))
        for fine in ["", " ", "#an\n", "an", "#an", "#Ân-2", "#a_b"] { XCTAssertNil(TransferAccount.tagProblem(fine), fine) }
        for wrong in ["#", "an minh", "#an #minh", "#2an", "an!", "##an", "an//", "#an\n#lan"] { XCTAssertNotNil(TransferAccount.tagProblem(wrong), wrong) }
    }

    // MARK: Which transfers

    func testOneCodePerPayerForWholeDong() throws {
        let codes = try codes("Ăn tối 300K vnd #an\nTaxi 120K vnd #minh\nCafe 80K vnd #an\nchia đều #an #minh #lan")
        XCTAssertEqual(codes.map(\.payer), ["lan", "minh"])
        XCTAssertEqual(codes.map(\.amount), ["166.667 ₫", "46.667 ₫"])
        XCTAssertEqual(codes.map { amount(in: $0.payload) }, ["166667", "46667"])
        XCTAssertTrue(codes[0].payload.contains("0812lan tra tien"))
    }

    func testPlainNumbersAreDong() throws {
        XCTAssertEqual(try codes("300K #an\nsplit #an #lan").map(\.amount), ["150.000 ₫"])
        XCTAssertEqual(try codes("300K #an\nsplit #an #lan").map { amount(in: $0.payload) }, ["150000"])
    }

    func testOtherReceiversUnitsAndTagSpellings() throws {
        XCTAssertEqual(try codes("300K #minh\nsplit #an #minh"), [], "The owner pays")
        XCTAssertEqual(try codes("300K #ăn\nsplit #ăn #minh"), [], "Accents make another tag")
        XCTAssertEqual(try codes("300K #AN\nsplit #AN #minh").count, 1)
        XCTAssertEqual(try codes("300 USD #an\nsplit #an #minh"), [])
        XCTAssertEqual(try codes("3 kg #an\nsplit #an #minh"), [])
        XCTAssertEqual(try codes("50% #an\nsplit #an #minh"), [])
        XCTAssertEqual(try codes("300K #an\n300K #minh\nsplit #an #minh"), [], "Settled")
        XCTAssertEqual(try codes("300K #an\n#an total"), [], "Not a settle-up line")
        // Two receivers: only the owner's transfer counts.
        XCTAssertEqual(try codes("300K #an\n300K #minh\nsplit #an #minh #lan").count, 1)
    }

    func testAmountsAroundZeroAndTooLarge() throws {
        XCTAssertEqual(try codes("0.8 vnd #an\nsplit #an #lan", locale: Locale(identifier: "en_US")), [], "0.4 ₫ rounds to nothing")
        XCTAssertEqual(try codes("1 vnd #an\nsplit #an #lan").map { amount(in: $0.payload) }, ["1"], "0.5 ₫ rounds up")
        XCTAssertEqual(try codes("1 vnd #an\nsplit #an #lan").map(\.amount), ["1 ₫"], "The caption says what the code asks for")
        XCTAssertEqual(try codes("90000000000000 vnd #an\nsplit #an #lan"), [], "The format has no room for the amount")
    }

    func testOnlyTheLastSettleUpLineCounts() throws {
        let first = "300K vnd #an\nsplit #an #lan"
        XCTAssertEqual(try codes(first + "\nCafe").count, 1, "Other lines may follow")
        XCTAssertEqual(try codes(first + "\n20 USD #lan\nsplit #an #lan"), [], "Mixed currencies are an error")
        XCTAssertEqual(try codes(first + "\n100K vnd #an #lan\nsplit #an #lan"), [], "Unclear who paid")
        XCTAssertEqual(try codes(first + "\nsplit #x #y"), [], "No lines to split")
        XCTAssertEqual(try codes(first + "\n300K vnd #lan\nsplit #an #lan"), [], "Settled")
        XCTAssertEqual(try codes(first + "\nsplit #an #lan nhé").count, 1, "Plain text, not a settle-up line")
    }

    func testPayersWithTheSamePurposeGetNumbers() throws {
        func purposes(_ note: String) throws -> [String] { try codes(note).map(purposeText) }
        XCTAssertEqual(try purposes("900K #an\nsplit #an #tuan #tuấn #TUÂN #lan"),
                       ["tuan tra tien", "tuan tra tien 2", "TUAN tra tien 3", "lan tra tien"])
        let long = try purposes("900K #an\nsplit #an #nguyen_thi_hoang_anh #nguyen_thi_hoang_phuong")
        XCTAssertEqual(long, ["nguyen thi hoang tra tien", "nguyen thi hoa tra tien 2"])
        XCTAssertTrue(long.allSatisfy { $0.count <= 25 })
    }

    func testPurposeEndsWithTheNoteTitle() throws {
        func purpose(_ payers: String, _ title: String) throws -> [String] {
            try codes("900K #an\nsplit #an \(payers)", title: title).map(purposeText)
        }
        XCTAssertEqual(try purpose("#lan", "Đi Đà Lạt"), ["lan tra tien di da lat"])
        XCTAssertEqual(try purpose("#lan", "  Chuyến đi Đà Lạt cuối năm 2026 🎄"), ["lan tra tien chuyen di da"], "Cut at a word")
        XCTAssertEqual(try purpose("#minh", "Đà Lạt mùa đông"), ["minh tra tien da lat mua"], "Back to the last whole word")
        XCTAssertEqual(try purpose("#lan", "Supercalifragilistic"), ["lan tra tien supercalifra"], "One long word is cut inside")
        XCTAssertEqual(try purpose("#hoang_phuong", "Đi Đà Lạt"), ["hoang phuong tra tien"], "Fewer than three characters left")
        XCTAssertEqual(try purpose("#nguyen_thi_hoang_anh", "Đi Đà Lạt"), ["nguyen thi hoang tra tien"], "The payer is cut as before")
        for untitled in ["", "  ", "Untitled", "Untitled 3", "🎄"] {
            XCTAssertEqual(try purpose("#lan", untitled), ["lan tra tien"], untitled)
        }
        XCTAssertEqual(try purpose("#tuan #tuấn #TUÂN #lan", "Đi Đà Lạt"),
                       ["tuan tra tien di da lat", "tuan tra tien 2 di da lat", "TUAN tra tien 3 di da lat", "lan tra tien di da lat"],
                       "The number wins over the title")
        XCTAssertEqual(try purpose("#tuan #tuấn", "Đà Lạt mùa đông"), ["tuan tra tien da lat mua", "tuan tra tien 2 da lat"])
        let all = try purpose("#a #b #c #nguyen_van_teo #lan", "Một chuyến đi rất là xa xôi")
        XCTAssertTrue(all.allSatisfy { $0.count <= 25 && $0.contains("tra tien") }, "\(all)")
    }

    func testLongPayerNameIsCutInThePurposeOnly() throws {
        let code = try XCTUnwrap(codes("300K #an\nsplit #an #nguyễn_thị_hoàng_phương_anh").first)
        XCTAssertEqual(code.payer, "nguyễn_thị_hoàng_phương_anh")
        XCTAssertTrue(code.payload.contains("62290825nguyen thi hoang tra tien6304"), code.payload)
    }

    /// A line that ends in `bằng chữ`, before or after the settle-up line, never changes which line decides the codes.
    func testAmountsInWordsDoNotDecideTheCodes() throws {
        let note = "Ăn tối 300K #an\nTaxi 120K #minh\nchia đều #an #minh #lan"
        let expected = try codes(note)
        XCTAssertFalse(expected.isEmpty)
        for worded in [note + "\nprev bằng chữ", note + "\n420K bằng chữ #an", "50K bằng chữ\n" + note,
                       note.replacingOccurrences(of: "Taxi 120K #minh", with: "Taxi: 120K bằng chữ #minh") + "\n#an total bằng chữ"] {
            XCTAssertEqual(try codes(worded), try codes(worded.replacingOccurrences(of: " bằng chữ", with: "")), worded)
        }
        XCTAssertEqual(try codes(note + "\nprev bằng chữ"), expected)
    }

    // MARK: Helpers

    private func codes(_ note: String, title: String = "", locale: Locale? = nil) throws -> [TransferCode] {
        let locale = locale ?? vietnamese
        let results = try TallyEvaluator(parser: TallyParser(locale: locale)).evaluate(note, context: EvaluationContext(
            units: TallyUnits(), exchangeRates: ExchangeRateSnapshot(table: nil, source: .fallback), dates: CalendarDateEvaluator(),
            clock: SystemEvaluationClock(), timeZones: SystemTimeZoneProvider()
        ))
        return account.codes(for: results, title: title, formatter: TallyFormatter(precision: 6), locale: locale)
    }

    private func purposeText(_ code: TransferCode) -> String {
        guard let field = code.payload.range(of: "5802VN62")?.upperBound else { return "" }
        return String(code.payload[field...].dropFirst(6).dropLast(8))
    }

    private func amount(in payload: String) -> String? {
        guard let start = payload.range(of: "530370454")?.upperBound, let length = Int(payload[start...].prefix(2)) else { return nil }
        return String(payload[start...].dropFirst(2).prefix(length))
    }
}
