import Foundation

/// Note-taking conveniences that behave the same in every number locale.
extension AcceptanceFixtures {
    static let notes: [AcceptanceFixture] = {
        let paragraph = Array(repeating: "Mình gửi bạn bảng tổng hợp chi phí 5% và 2 khoản nhé.", count: 40)
            .joined(separator: " ")
        let tooLong = String(repeating: "word ", count: 4_000)
        return [
            // `x` multiplies between operands and stays a name elsewhere.
            .init("x-multiplies-numbers", "50 x 4", .number(200)),
            .init("x-glued-between-numbers", "2x3", .number(6)),
            .init("x-uppercase-glued", "4X5", .number(20)),
            .init("x-multiplies-variable", "rate = 7\nrate x 3", [.number(7), .number(21)]),
            .init("x-binds-like-multiply", "1 + 2 x 3", .number(7)),
            .init("x-multiplies-money", "50 x 3 USD", .money(150, currency: "USD")),
            .init("x-is-still-a-variable", "x = 4\nx * 2\nx x 3", [.number(4), .number(8), .number(12)]),
            .init("x-without-right-operand", "2 x", .diagnostic),
            .init("unicode-minus-chain", "10 − 2 − 3", .number(5)),
            // Lowercase codes for common currencies, plus `euro`.
            .init("lowercase-currency", "12 usd", .money(12, currency: "USD")),
            .init("glued-lowercase-currency", "1usd in vnd", .money(25_000, currency: "VND")),
            .init("euro-word", "3 euros", .money(3, currency: "EUR")),
            .init("lowercase-target-currency", "100 USD to vnd", .money(2_500_000, currency: "VND")),
            .init("rare-lowercase-code-stays-a-unit", "2 cup to mL", .quantity(fixtureDecimal("473.176473"),
                destination: "mL", dimension: .volume, accuracy: fixtureDecimal("0.000001"))),
            // Words in parentheses right after a value annotate it.
            .init("inline-label", "6(xangxe) + 4(tiendien)", .number(10)),
            .init("inline-label-with-space", "161 (ngàn đồng)", .number(161)),
            .init("inline-label-several-words", "5 (paid in cash) * 2", .number(10)),
            .init("parenthesized-math-is-not-a-label", "2 * (3)", .number(6)),
            // `Label: value` ignores the label.
            .init("label-before-value", "Rent: 1200 + 300", .number(1_500)),
            .init("label-with-parentheses", "Anh Nam ứng (đợt 2): 1200", .number(1_200)),
            .init("label-assignment", "Rent: rent = 900\nrent * 2", [.number(900), .number(1_800)]),
            .init("label-aggregate", "4\n6\nTổng: sum", [.number(4), .number(6), .number(10)]),
            .init("label-only-heading", "2. Khoản giữ lại bảo hành:", .comment),
            .init("label-with-vietnamese-scale", "Tạm ứng: 150tr", .number(150_000_000)),
            .init("label-with-equation-is-text", "Tiền điện: 1tr850 + 2tr400 + 350K + 150K = 4tr750", .comment),
            .init("label-failure-is-text", "Rent: 5 / 0", .comment),
            .init("label-text-keeps-prev", "8\nGhi chú: 150xyz\nprev * 2", [.number(8), .comment, .number(16)]),
            // Unknown glued shorthand such as `50000đ` or `150xyz` is note text, never an error;
            // Vietnamese amount shorthand (`150tr`, `1tr850`) calculates as a unitless scale.
            .init("glued-unknown-shorthand-is-text", "50000đ", .comment),
            .init("vietnamese-shorthand-calculates", "150tr", .number(150_000_000)),
            .init("vietnamese-shorthand-sum-calculates", "1tr850 + 2tr400", .number(4_250_000)),
            .init("spaced-unknown-unit-is-an-error", "5 marbles", .diagnostic),
            // Prose never shows a result or an error marker.
            .init("prose-sentence", "Buy milk and eggs", .comment),
            .init("prose-vietnamese", "Mình gửi bạn bảng tổng hợp chi phí như này nhé:", .comment),
            .init("prose-numbered-heading", "1. Các khoản đã thanh toán / tạm ứng (TU):", .comment),
            .init("prose-incidental-numbers", "Tháng 3 tăng 5% so với 2 tháng trước", .comment),
            .init("prose-single-vietnamese-word-and-number", "tăng 5%", .comment),
            .init("prose-unknown-currency-words", "M jpy in vnd", .comment),
            .init("label-with-arrow-and-inline-note", "→ Tổng đã thanh toán: 161tr350 (ngàn đồng)", .number(161_350_000)),
            .init("prose-trailing-parenthetical", "9tr000 (tương đương 5% / tổng 180.000)", .comment),
            .init("prose-keeps-comment", "Buy milk // later", .comment),
            .init("prose-long-paragraph", paragraph, .comment),
            .init("prose-over-token-limit", tooLong, .comment),
            .init("prose-over-length-limit", String(repeating: tooLong, count: 5), .comment),
            .init("prose-between-calculations", "2 + 2\nShopping list for the weekend\nprev * 10\nsum", [
                .number(4), .comment, .number(40), .number(44),
            ]),
            .init("arithmetic-over-token-limit-is-an-error",
                  Array(repeating: "1", count: 200).joined(separator: " + "), .diagnostic),
        ]
    }()
}
