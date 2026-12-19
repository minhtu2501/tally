# Writing notes in Vietnamese (and other comma-decimal locales)

Tally is meant for everyday notes, not just tidy calculations. This page describes how it reads a typical
Vietnamese note: decimal commas, `x` for multiply, `K`/`M` scales, labels, shorthand such as `150tr`, and
plain sentences. The sample below is fictional and lives in `Tests/VietnameseNotes/VietnameseNotesSample.swift`.

Reproduce the table with the production parser, evaluator and formatter (`vi_VN`, Maximum Decimal Places = 6):

```sh
TALLY_PRINT_VI_REPORT=1 swift test --filter VietnameseNotesReportTests
```

The tests use fixed exchange rates (USD→VND 26,119.89; EUR→VND 27,893.08). In the app, conversions use the
latest downloaded rates. Blank lines are omitted.

| # | Line | Expected | Actual |
|---|---|---|---|
| 1 | `1usd in vnd` | ≈ 26.119,89 ₫ (live rate) | 26.119,89 ₫ |
| 2 | `M jpy in vnd` | none | none |
| 3 | `1euro in vnd` | ≈ 27.893,08 ₫ (live rate) | 27.893,08 ₫ |
| 5 | `cafe = 40 x 25500 vnd` | 1.020.000 ₫ | 1.020.000 ₫ |
| 6 | `cafe x 12` | 12.240.000 ₫ | 12.240.000 ₫ |
| 8 | `chi = 3,2(sieuthi) + 5(xangxe) + 12(tiendien) + 8,4(tiennuoc) + 2,5(internet)` | 31,1 | 31,1 |
| 10 | `45 x 4 + 60 − (12,5x2) − 8 − 15 − 8,9 − chi` | 152 | 152 |
| 12 | `160M x 5,5% / 12` | 733.333,33 | 733.333,33 |
| 14 | `// 123456789000 - Bank` | none (comment line) | none |
| 15 | `45120750` | 45.120.750 | 45.120.750 |
| 17 | `Mình gửi bạn bảng tổng hợp chi phí sửa nhà và kế hoạch thanh toán như này nhé:` | none | none |
| 19 | `1. Các khoản đã thanh toán / tạm ứng (TU):` | none | none |
| 20 | `Tạm ứng: 150tr` | none (shorthand, no error) | none |
| 21 | `Tiền điện: 1tr850 + 2tr400 + 350K + 150K = 4tr750` | none (a + b = c note, no error) | none |
| 22 | `Anh Nam ứng (đợt 1, chưa hoàn lại): 1tr200` | none (shorthand, no error) | none |
| 23 | `Bàn ghế + kệ sách: 3tr650` | none (shorthand, no error) | none |
| 24 | `→ Tổng đã thanh toán: 161tr350 (ngàn đồng)` | none (shorthand, no error) | none |
| 26 | `2. Khoản giữ lại bảo hành:` | none | none |
| 27 | `9tr000 (tương đương 5% / tổng 180.000)` | none (shorthand, no error) | none |

## Conventions

| Topic | Behaviour |
|---|---|
| **Numbers follow the locale** | A comma-decimal locale (vi, de, fr, …) reads `4,8` as 4.8 and `280.000` / `1.234.567,25` as grouped numbers; `1.5` is an error there, as `1,5` is in English. A period not followed by a digit stays a full stop (`1. Các khoản`). English keeps `1,234.5`. The app uses the Number Format setting, or the macOS Region when it is "System". |
| **`x` multiplies** | `x`/`X` between two operands multiplies (`50 x 4`, `12,5x2`, `cafe x 12`). Elsewhere `x` is an ordinary name (`x = 4`). |
| **Dong shows as `₫`** | VND amounts display as `1.020.000 ₫` (vi) / `1,020,000 ₫` (en). Input accepts `vnd`, `VND` and `₫` before or after the amount and as a conversion target (`2 usd in ₫`). Other currencies keep their ISO code. Lowercase codes for common currencies plus `euro`/`euros` read as money. |
| **`K` means thousand** | `K`/`k` scale by 1,000 and `M` by 1,000,000, glued or spaced (`640K`, `640 K`, `2 M`). Lowercase `m` stays meters and `KB` stays a data unit. Write Kelvin as `640 kelvin`, `640 °K`, or a `to K` target. |
| **Labels** | Text before the first `:` is a label (`Tạm ứng: 2500000`); a label with nothing after it is a heading. Words in parentheses right after a value annotate it (`3,2(sieuthi)`, `161 (ngàn đồng)`). Labels are dimmed like comments. |
| **`a + b = c` is note text** | A line with an `=` that is not a `name = expression` assignment shows no result and never an error (`3 + 4 = 7`, `250K + 640K = 890K`). Tally does not check it. Real assignments keep their errors (`price = 3 +`). |
| **Shorthand and prose** | A number with a glued unknown suffix (`150tr`), a `Label:` line that fails to calculate, or a line with two plain words in a row or non-ASCII words is plain text: no result, no error. Long paragraphs past the parser's token and length limits are text too. A spaced unknown unit (`5 marbles`) still errors. |
| **Tags** | `#an` after a line's content tags it, and `#an total` / `sum` / `avg` (or `total #an`) adds up the tagged lines above in the whole note. Tags ignore case and Unicode form but keep diacritics (`#an` is not `#ăn`). A tagged line may put words before one trailing amount (`Ăn tối 300K #an` → 300.000); if several amounts are possible (`Phòng 2 300K #an`) it shows nothing. Untagged prose is unchanged. A line that starts with `#` is a heading unless it calculates a tag total. |
| **References** | `line3` is the result of the note's third line (`Nửa: line3 / 2`), unless the note assigns a variable named `line3`. Tally renumbers references when lines move. In a sentence (`xem line3 nhé`) it is ordinary text and is never changed. A tagged line may end with one (`Ăn tối line3 #an`). |
| **Loan payments & simple interest** | `vay` or `trả góp` calculates a fixed equal monthly installment (`vay 500tr lãi 9% 20 năm` → `4.498.629,78 ₫`; `trả góp 24tr 0% 12 tháng` → `2.000.000 ₫`), and `lãi đơn` calculates standalone simple interest (`lãi đơn 100tr 6% 6 tháng` → `3.000.000 ₫`). Inside these phrases, `tr`/`triệu` (10⁶) and `tỷ`/`tỉ` (10⁹) default to `VND` unless another explicit currency is given (`vay 10000 USD lãi 6% 3 năm` → `304,22 USD`); unitless principals stay unitless. Accepts months (`tháng`/`months`) and years (`năm`/`years`), optional `lãi`/`lãi suất`/`trong`/`kỳ hạn`/`/năm`, either rate-then-term or term-then-rate order, and locale decimal separators (`9,5%` in `vi_VN`, `9.5%` in `en_US`). Partial typing (`vay 500tr`) and ordinary notes (`lãi đơn giản 6% 1 năm`) stay plain text. Full unrounded precision is kept for `lineN`, `prev`, variables, `total`, `#tag total`, currency conversion, and export, and rounded only for display. |
| **Precision** | Money shows at most 2 decimals; other numbers 2 decimals, or 3 significant digits below 1, all capped by **Maximum Decimal Places**. |

### Loan & simple interest assumptions

- **Monthly loan payment (`vay`, `trả góp`)**: fixed annual nominal rate `r`, equal end-of-month payments covering principal and interest over a positive whole number of months `n` (up to 120,000 months / 10,000 years) with zero remaining balance and no added fees. With monthly rate `i = r / 12`, payment is `P · i / (1 − (1 + i)⁻ⁿ)`, or `P / n` at `0%`.
- **Simple interest (`lãi đơn`)**: standalone interest amount `P · r · n / 12` (not including principal).
- Fractional years that convert to whole months (`0,5 năm` = 6 months, `1,5 năm` = 18 months) are accepted; fractional months (`1,5 tháng`), non-positive terms or principals, negative rates, and non-annual rate qualifiers (`1%/tháng`) produce a diagnostic. Outside these explicit finance phrases, `150tr` remains plain note text.

Fixtures for these rules: `Tests/VietnameseNotes/NoteConventionTests.swift` (run in both `vi_VN` and `en_US`),
`Tests/VietnameseNotes/VietnameseNotesTests.swift`, `Tests/Finance/InterestAndLoanPaymentTests.swift`, `Tests/Tags/TagTests.swift`, `Tests/References/LineReferenceTests.swift`, and `Tests/Acceptance/NoteFixtures.swift`.

## Known limitations

- `total #an #minh` is a plain section total with two tags; add `#an total + #minh total` instead.
- A tagged amount must come last: `Taxi 120K đã trả #an` shows nothing; write `Taxi 120K (đã trả) #an`.
- Cutting lines and pasting them elsewhere breaks references to them (`line0`), and references inside the pasted text keep their old numbers.
- Converted amounts carry no `≈` marker.
- Only VND displays with its currency sign. `50.000đ` (with `đ`) is read as shorthand text, not money.
- `5 K to °C` reads as 5,000 and shows a conversion error; write `5 kelvin to °C`.
- A single unknown word on its own line (`Phòng`) is an "Unknown variable" error, because that is also how a mistyped variable shows.
- A glued unknown unit (`5kgs`) shows nothing instead of an error; this is the price of reading `150tr` as text.
- Loan and simple interest calculations assume a fixed annual nominal rate, whole-month terms (up to 10,000 years), zero balloon balance, and no fees or compounding beyond monthly amortization; monthly-quoted rates (`%/tháng`) and fractional-month terms (`1,5 tháng`) are not converted automatically.
