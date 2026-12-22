import Foundation

/// The text in a Vietnamese interbank transfer QR code: the NAPAS profile of EMVCo merchant-presented codes, for
/// a transfer to an account (service `QRIBFTTA`).
///
/// "Technical Specifications on NAPAS QR Switching", version 1.5.2, October 2022, sections 5 and 6.3.3:
/// https://vietqr.net/portal-service/download/documents/QR_Format_T&C_v1.5.2_EN_102022.pdf
public enum TransferQRPayload {
    /// Consumer ID, section 5.2.3.2.2.
    public static let maximumAccountLength = 19
    /// Transaction amount, section 5.2.6.
    static let maximumAmountLength = 13
    /// Purpose of transaction, section 5.2.14.
    static let maximumPurposeLength = 25

    /// Nil when a value doesn't fit the format. `amount` is in whole dong and more than zero.
    public static func text(bankBIN: String, accountNumber: String, amount: Decimal, purpose: String) -> String? {
        let amount = NSDecimalNumber(decimal: amount).stringValue
        guard bankBIN.count == 6, isDigits(bankBIN), isAccountNumber(accountNumber),
              isDigits(amount), !amount.hasPrefix("0"), amount.count <= maximumAmountLength
        else { return nil }
        let purpose = plainText(purpose, limit: maximumPurposeLength)
        let beneficiary = field("00", bankBIN) + field("01", accountNumber)
        let body = field("00", "01")
            + field("01", "12") // for one payment, since it names an amount
            + field("38", field("00", "A000000727") + field("01", beneficiary) + field("02", "QRIBFTTA"))
            + field("53", "704")
            + field("54", amount)
            + field("58", "VN")
            + (purpose.isEmpty ? "" : field("62", field("08", purpose)))
            + "6304"
        return body + checksum(body)
    }

    /// Letters and digits. The format allows punctuation too, but Tally refuses it as a likely typing mistake.
    static func isAccountNumber(_ text: String) -> Bool {
        (1...maximumAccountLength).contains(text.count)
            && text.unicodeScalars.allSatisfy { $0.isASCII && $0.properties.isAlphabetic || ("0"..."9").contains($0) }
    }

    /// Letters without accents, digits and single spaces, which every bank accepts, cut to `limit` characters.
    static func plainText(_ text: String, limit: Int) -> String {
        let latin = text.precomposedStringWithCanonicalMapping
            .applyingTransform(StringTransform("Any-Latin; NFD; [:Nonspacing Mark:] Remove; Latin-ASCII"), reverse: false) ?? text
        let words = latin.split { !($0.isASCII && ($0.isLetter || $0.isNumber)) }
        return words.joined(separator: " ").prefix(limit).trimmingCharacters(in: .whitespaces)
    }

    /// CRC-16 with polynomial 1021 and initial value FFFF, over everything up to and including `6304`.
    static func checksum(_ text: String) -> String {
        var crc: UInt16 = 0xFFFF
        for byte in text.utf8 {
            crc ^= UInt16(byte) << 8
            for _ in 0..<8 { crc = crc & 0x8000 == 0 ? crc << 1 : crc << 1 ^ 0x1021 }
        }
        return String(format: "%04X", crc)
    }

    /// Every value is ASCII and shorter than 100 characters.
    private static func field(_ id: String, _ value: String) -> String {
        id + String(format: "%02d", value.count) + value
    }

    private static func isDigits(_ text: String) -> Bool {
        !text.isEmpty && text.unicodeScalars.allSatisfy { ("0"..."9").contains($0) }
    }
}
