import Foundation
import TallyEngine

/// A fictional everyday Vietnamese note, one physical line per entry, with the expected display.
enum VietnameseNotesSample {
    struct Line {
        let text: String
        let expected: String
    }

    static let lines: [Line] = [
        Line(text: "1usd in vnd", expected: "≈ 26.119,89 ₫ (live rate)"),
        Line(text: "M jpy in vnd", expected: "none"),
        Line(text: "1euro in vnd", expected: "≈ 27.893,08 ₫ (live rate)"),
        Line(text: "", expected: "none"),
        Line(text: "cafe = 40 x 25500 vnd", expected: "1.020.000 ₫"),
        Line(text: "cafe x 12", expected: "12.240.000 ₫"),
        Line(text: "", expected: "none"),
        Line(text: "chi = 3,2(sieuthi) + 5(xangxe) + 12(tiendien) + 8,4(tiennuoc) + 2,5(internet)", expected: "31,1"),
        Line(text: "", expected: "none"),
        Line(text: "45 x 4 + 60 − (12,5x2) − 8 − 15 − 8,9 − chi", expected: "152"),
        Line(text: "", expected: "none"),
        Line(text: "160M x 5,5% / 12", expected: "733.333,33"),
        Line(text: "", expected: "none"),
        Line(text: "// 123456789000 - Bank", expected: "none (comment line)"),
        Line(text: "45120750", expected: "45.120.750"),
        Line(text: "", expected: "none"),
        Line(text: "Mình gửi bạn bảng tổng hợp chi phí sửa nhà và kế hoạch thanh toán như này nhé:", expected: "none"),
        Line(text: "", expected: "none"),
        Line(text: "1. Các khoản đã thanh toán / tạm ứng (TU):", expected: "none"),
        Line(text: "Tạm ứng: 150tr", expected: "none (shorthand, no error)"),
        Line(text: "Tiền điện: 1tr850 + 2tr400 + 350K + 150K = 4tr750", expected: "none (a + b = c note, no error)"),
        Line(text: "Anh Nam ứng (đợt 1, chưa hoàn lại): 1tr200", expected: "none (shorthand, no error)"),
        Line(text: "Bàn ghế + kệ sách: 3tr650", expected: "none (shorthand, no error)"),
        Line(text: "→ Tổng đã thanh toán: 161tr350 (ngàn đồng)", expected: "none (shorthand, no error)"),
        Line(text: "", expected: "none"),
        Line(text: "2. Khoản giữ lại bảo hành:", expected: "none"),
        Line(text: "9tr000 (tương đương 5% / tổng 180.000)", expected: "none (shorthand, no error)"),
    ]

    static var document: String { lines.map(\.text).joined(separator: "\n") }

    static func describe(_ kind: LineResult.Kind, formatter: any ValueFormatting, locale: Locale) -> String {
        switch kind {
        case let .value(value): return formatter.format(value, locale: locale)
        case .blank: return "none"
        case .comment: return "none"
        case .header: return "none (header)"
        case let .error(diagnostic): return "ERROR: \(diagnostic.message)"
        }
    }

    static func markdownTable(results: [LineResult], formatter: any ValueFormatting, locale: Locale) -> String {
        var rows = ["| # | Line | Expected | Actual |", "|---|---|---|---|"]
        for (line, result) in zip(lines, results) where !line.text.isEmpty {
            let actual = describe(result.kind, formatter: formatter, locale: locale)
            let text = line.text.replacingOccurrences(of: "|", with: "\\|")
            rows.append("| \(result.line.number + 1) | `\(text)` | \(line.expected) | \(actual) |")
        }
        return rows.joined(separator: "\n")
    }
}
