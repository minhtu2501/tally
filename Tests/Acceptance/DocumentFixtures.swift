extension AcceptanceFixtures {
    static let documents: [AcceptanceFixture] = [
        .init("empty-document", "", .blank),
        .init("whitespace-only-line", "  \t ", .blank),
        .init("trailing-line", "42\n", [.number(42), .blank]),
        .init("leading-line", "\n42", [.blank, .number(42)]),
        .init("consecutive-blank-lines", "1\n\n\n2", [.number(1), .blank, .blank, .number(2)]),
        .init("slash-comment", "// ignore 3 + 4", .comment),
        .init("hash-comment", "#note", .comment),
        .init("header", "# Header", .header),
        .init("unicode-header", "# Café 💡\n2 + 2", [.header, .number(4)]),
        .init("inline-slash-comment", "6 * 7 // estimate", .number(42)),
        .init("inline-hash-comment", "6 * 8 # estimate", .number(48)),
        .init("variable-assignment", "price = 20", .number(20)),
        .init("variable-read", "price = 20\nprice * 3", [.number(20), .number(60)]),
        .init("assignment-no-spaces", "price=21\nprice", [.number(21), .number(21)]),
        .init("assignment-expression", "price = (3 + 5) * 4\nprice / 2", [.number(32), .number(16)]),
        .init("variable-reassignment", "price = 20\nprice = 7\nprice * 3", [
            .number(20), .number(7), .number(21),
        ]),
        .init("reassignment-reads-prior-value", "price = 3\nprice = price + 2\nprice", [
            .number(3), .number(5), .number(5),
        ]),
        .init("variables-are-independent", "price = 20\nfee = 4\nprice - fee", [
            .number(20), .number(4), .number(16),
        ]),
        .init("variable-persists-across-section", "price = 20\n\nprice * 2", [
            .number(20), .blank, .number(40),
        ]),
        .init("variable-resets-next-document", "price * 3", .diagnostic),
        .init("assignment-uses-prev", "10\nprice = prev + 2\nprice", [.number(10), .number(12), .number(12)]),
        .init("failed-assignment-preserves-variable", "price = 10\nprice = 1 / 0\nprice", [
            .number(10), .diagnostic, .number(10),
        ]),
        .init("prev", "5 + 2\nprev", [.number(7), .number(7)]),
        .init("prev-participates-in-arithmetic", "3 + 1\nprev * 2\nprev - 1", [.number(4), .number(8), .number(7)]),
        .init("prev-sees-assignment", "price = 20\nprev - 5", [.number(20), .number(15)]),
        .init("prev-survives-blank", "3\n\nprev + 1", [.number(3), .blank, .number(4)]),
        .init("prev-survives-comment", "4\n// Break\nprev + 1", [.number(4), .comment, .number(5)]),
        .init("prev-survives-header", "6\n# Header\nprev * 2", [.number(6), .header, .number(12)]),
        .init("prev-survives-diagnostic", "8\n2 / 0\nprev * 3", [.number(8), .diagnostic, .number(24)]),
        .init("prev-resets-next-document", "prev + 1", .diagnostic),
        .init("sum", "5\n7\nsum", [.number(5), .number(7), .number(12)]),
        .init("total", "8\n5\ntotal", [.number(8), .number(5), .number(13)]),
        .init("average", "2\n3\navg", [.number(2), .number(3), .number("2.5")]),
        .init("sum-includes-assignments", "price = 20\n7\nsum", [.number(20), .number(7), .number(27)]),
        .init("average-includes-assignment-and-zero", "price = 9\n0\navg", [.number(9), .number(0), .number("4.5")]),
        .init("sum-after-blank-boundary", "99\n\n3\n4\nsum", [
            .number(99), .blank, .number(3), .number(4), .number(7),
        ]),
        .init("total-after-whitespace-boundary", "99\n  \t\n6\ntotal", [
            .number(99), .blank, .number(6), .number(6),
        ]),
        .init("average-after-latest-boundary", "99\n\n10\n\n2\n4\navg", [
            .number(99), .blank, .number(10), .blank, .number(2), .number(4), .number(3),
        ]),
        .init("aggregates-exclude-prior-directives", "4\n6\nsum\ntotal\navg", [
            .number(4), .number(6), .number(10), .number(10), .number(5),
        ]),
        .init("aggregates-ignore-errors", "5\n2 / 0\n7\navg", [
            .number(5), .diagnostic, .number(7), .number(6),
        ]),
        .init("aggregates-ignore-comments", "2\n// ignore 100\n3\nsum", [
            .number(2), .comment, .number(3), .number(5),
        ]),
        .init("headers-do-not-reset-aggregates", "5\n# Header\n6\ntotal", [
            .number(5), .header, .number(6), .number(11),
        ]),
        .init("negative-values-in-total", "4\n-6\ntotal", [.number(4), .number(-6), .number(-2)]),
        .init("errors-stay-on-their-lines", "4 +\n3 + 2\n)\n2 ^ 3", [
            .diagnostic, .number(5), .diagnostic, .number(8),
        ]),
        .init("mixed-line-endings", "1 + 2\r\n\r\n4 * 5\r", [.number(3), .blank, .number(20), .blank]),
        .init("unicode-line-separator", "1 + 3\u{2028}5 * 2", [.number(4), .number(10)]),
        .init("invalid-expression", "1 + @", .diagnostic),
        .init("unknown-variable", "unbound + 3", .diagnostic),
    ]
}
