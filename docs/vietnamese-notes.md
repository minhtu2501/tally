# Writing notes in Vietnamese (and other comma-decimal locales)

Tally is meant for everyday notes, not just tidy calculations. This page describes how it reads a typical
Vietnamese note: decimal commas, `x` for multiply, `K`/`M` and Vietnamese amount shorthand (`1tr2`, `2 triệu rưỡi`,
`1 tỷ 2`, `18 củ`, `500 cành`), labels, Vietnamese finance phrases, and plain sentences. The sample below is fictional
and lives in `Tests/VietnameseNotes/VietnameseNotesSample.swift`.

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
| 20 | `Tạm ứng: 150tr` | 150.000.000 | 150.000.000 |
| 21 | `Tiền điện: 1tr850 + 2tr400 + 350K + 150K = 4tr750` | none (a + b = c note, no error) | none |
| 22 | `Anh Nam ứng (đợt 1, chưa hoàn lại): 1tr200` | 1.200.000 | 1.200.000 |
| 23 | `Bàn ghế + kệ sách: 3tr650` | 3.650.000 | 3.650.000 |
| 24 | `→ Tổng đã thanh toán: 161tr350 (ngàn đồng)` | 161.350.000 | 161.350.000 |
| 26 | `2. Khoản giữ lại bảo hành:` | none | none |
| 27 | `9tr000 (tương đương 5% / tổng 180.000)` | none (note text, no error) | none |

Labelled calculations such as `Tạm ứng: 150tr` now return a number and count in section totals.

## Conventions

| Topic | Behaviour |
|---|---|
| **Numbers follow the locale** | A comma-decimal locale (vi, de, fr, …) reads `4,8` as 4.8 and `280.000` / `1.234.567,25` as grouped numbers; `1.5` is an error there, as `1,5` is in English. A period not followed by a digit stays a full stop (`1. Các khoản`). English keeps `1,234.5`. The app uses the Number Format setting, or the macOS Region when it is "System". |
| **`x` multiplies** | `x`/`X` between two operands multiplies (`50 x 4`, `12,5x2`, `cafe x 12`). Elsewhere `x` is an ordinary name (`x = 4`). |
| **Dong shows as `₫`** | VND amounts display as `1.020.000 ₫` (vi) / `1,020,000 ₫` (en). Input accepts `vnd`, `VND` and `₫` before or after the amount and as a conversion target (`2 usd in ₫`). Other currencies keep their ISO code. Lowercase codes for common currencies plus `euro`/`euros` read as money. |
| **`K` means thousand** | `K`/`k` scale by 1,000 and `M` by 1,000,000, glued or spaced (`640K`, `640 K`, `2 M`). Lowercase `m` stays meters and `KB` stays a data unit. Write Kelvin as `640 kelvin`, `640 °K`, or a `to K` target. |
| **Vietnamese amount shorthand** | In any calculation, glued or spaced, accented or unaccented, case-insensitive (NFC or NFD): `nghìn`/`ngàn`/`cành` = ×1,000, `tr`/`triệu`/`củ` = ×1,000,000, `tỷ`/`tỉ` = ×1,000,000,000 (`2tr`, `1,5tr`, `3 tỷ`, `500 cành`). Trailing digits after an integer + unit give the next decimal places (`1tr2` = 1.200.000, `1tr25` = 1.250.000, `1tr250` = 1.250.000, `1 tỷ 2` = 1.200.000.000, `2 tỷ 35` = 2.350.000.000). `rưỡi` (`ruoi`) adds half of that unit (`2 triệu rưỡi` = 2.500.000, `1 tỷ rưỡi` = 1.500.000.000, `4 củ rưỡi` = 4.500.000). Strictly decreasing additive forms also work (`1 tỷ 200 triệu` = 1.200.000.000, `2tr 500K` = 2.500.000). In ordinary expressions these are unitless scales like `K`/`M`, so `1tr2 / 5 - 10%`, `18 củ + 2 củ - 4 củ rưỡi`, and `2 triệu rưỡi + 300K` work directly and explicit currencies attach (`2tr vnd`, `1tr2 USD`, `₫1tr2`). User variables with the same name still win (`tr = 10`). A unit word counts as a scale only when followed by an operator, trailing digits, `rưỡi`, a smaller scale unit, an explicit currency/ticker, an inline `(label)`, `)`, `as`, `to`/`in` before a currency, a `#tag`, a comment, or the end of the line — so ordinary Vietnamese phrases such as `2 củ cà rốt 15K #an`, `3 cành hoa 50K`, `mua 2 củ khoai`, `tr.`, `2 tr em`, `1 triệu người`, and `hơn 2 tỷ dân` stay plain text. |
| **Labels** | Text before the first `:` is a label (`Tạm ứng: 2500000`, `Tạm ứng: 150tr`); a label with nothing after it is a heading. Words in parentheses right after a value annotate it (`3,2(sieuthi)`, `161tr350 (ngàn đồng)`). Labels are dimmed like comments. |
| **`a + b = c` is note text** | A line with an `=` that is not a `name = expression` assignment shows no result and never an error (`3 + 4 = 7`, `250K + 640K = 890K`). Tally does not check it. Real assignments keep their errors (`price = 3 +`). |
| **Shorthand and prose** | A number with an unknown glued suffix (`50.000đ`, `5kgs`), a `Label:` line that fails to calculate, or a line with two plain words in a row or non-ASCII words is plain text: no result, no error. Long paragraphs past the parser's token and length limits are text too. A spaced unknown unit (`5 marbles`) still errors. |
| **Tags** | `#an` after a line's content tags it, and `#an total` / `sum` / `avg` (or `total #an`) adds up the tagged lines above in the whole note. Tags ignore case and Unicode form but keep diacritics (`#an` is not `#ăn`). A tagged line may put words before one trailing amount (`Ăn tối 300K #an` → 300.000, `Ăn tối 1tr2 #an` → 1.200.000); if several amounts are possible (`Phòng 2 300K #an`, `2 củ cà rốt 15K #an`) it shows nothing. Untagged prose is unchanged. A line that starts with `#` is a heading unless it calculates a tag total. |
| **References** | `line3` is the result of the note's third line (`Nửa: line3 / 2`), unless the note assigns a variable named `line3`. Tally renumbers references when lines move. In a sentence (`xem line3 nhé`) it is ordinary text and is never changed. A tagged line may end with one (`Ăn tối line3 #an`). |
| **Loans, savings & interest** | Explicit Vietnamese finance phrases support: monthly loan payment (`vay 500tr lãi 9% 20 năm` → `4.498.629,78 ₫`, `vay 1 tỷ 2 lãi 9% 20 năm` → `10.796.711,47 ₫`, `trả góp 24tr 0% 12 tháng` → `2.000.000 ₫`), total loan interest and total repaid (`tổng lãi vay 500tr 9% 20 năm` → `579.671.147,02 ₫`, `tổng trả vay 500tr 9% 20 năm` → `1.079.671.147,02 ₫`; also `tổng lãi trả góp`, `tổng trả góp`, `tổng trả trả góp`), simple interest (`lãi đơn 100tr 6% 6 tháng` → `3.000.000 ₫`), savings final balance (`gửi 200tr 6% 3 năm` / `gửi tiết kiệm 200tr lãi 6% 3 năm` / `tiết kiệm 200tr 6% 3 năm` → `238.203.200 ₫`; `gửi 2 triệu rưỡi 6% 1 năm` → `2.650.000 ₫`; `gửi 100tr 6% 18 tháng` → `109.180.000 ₫`; `gửi 200tr 6% 3 năm kỳ hạn 6 tháng` → `238.810.459,31 ₫`), standalone compound interest (`lãi kép 100tr 6% 3 năm` → `19.101.600 ₫`, with the same `kỳ hạn` option), and regular monthly saving (`góp 5tr/tháng 8% 10 năm`, `góp 5tr mỗi tháng lãi 8% 10 năm`, `tiết kiệm 5tr/tháng 8% 10 năm` → `914.730.175,91 ₫`). Inside these phrases, Vietnamese amount scales (`tr`/`triệu`/`củ`, `tỷ`/`tỉ`, `nghìn`/`ngàn`/`cành`, trailing digits, `rưỡi`, and additive forms) default to `VND` unless another explicit currency is given (`gửi 10000 USD 4.5% 5 years` → `12,461.82 USD`, `vay 1tr2 USD lãi 6% 3 năm`); unitless principals (`500M`) stay unitless. Accepts months (`tháng`/`months`) and years (`năm`/`years`), optional `lãi`/`lãi suất`/`trong`/`kỳ hạn`/`/năm`, rate-then-term or term-then-rate order, unaccented Vietnamese (`gui`, `lai kep`, `gop`, `tong lai vay`, …), and locale decimal separators (`9,5%` in `vi_VN`, `9.5%` in `en_US`). Partial typing (`gửi 200tr`, `vay 1 tỷ 2`), non-divisible compounding periods (`gửi 200tr 6% 10 tháng kỳ hạn 6 tháng`), and ordinary notes (`gửi mẹ 2tr`, `góp quỹ lớp 200K #an`, `tiết kiệm được 50K`, `lãi đơn giản 6% 1 năm`) keep their normal note behaviour. Full unrounded precision is kept for `lineN`, `prev`, variables, `total`, `#tag total`, currency conversion, and export, and rounded only for display. |
| **Precision** | Money shows at most 2 decimals; other numbers 2 decimals, or 3 significant digits below 1, all capped by **Maximum Decimal Places**. |

### Loan, savings & interest assumptions

- **Monthly loan payment (`vay`, `trả góp`)**: fixed annual nominal rate `r`, equal end-of-month payments covering principal and interest over a positive whole number of months `n` (up to 120,000 months / 10,000 years) with zero remaining balance and no added fees. With monthly rate `i = r / 12`, payment is `P · i / (1 − (1 + i)⁻ⁿ)`, or `P / n` at `0%`.
- **Total loan interest & total repaid (`tổng lãi vay` / `tổng lãi trả góp`, `tổng trả vay` / `tổng trả góp` / `tổng trả trả góp`)**: computed directly from the unrounded full-precision monthly loan payment: total repaid is `payment · n` (`P` at `0%`) and total interest is `payment · n − P` (`0` at `0%`).
- **Simple interest (`lãi đơn`)**: standalone interest amount `P · r · n / 12` (not including principal).
- **Savings deposit final balance (`gửi`, `gửi tiết kiệm`, `tiết kiệm`) and compound interest (`lãi kép`)**:
  - Default (no compounding `kỳ hạn`): interest compounds once a year at annual rate `r` for whole years `y = floor(n / 12)`, with simple interest for remaining months `m = n mod 12`. Final balance is `P · (1 + r)ʸ · (1 + r · m / 12)` and standalone compound interest is `balance − P`.
  - With `kỳ hạn N tháng` (or `N năm` converted to whole months): interest compounds every `N` months at `i_p = r · N / 12` for `k = n / N` periods (`P · (1 + i_p)ᵏ` for balance, `P · ((1 + i_p)ᵏ − 1)` for `lãi kép`). The total term `n` must be an exact multiple of `N`; otherwise the line stays plain text with no error.
- **Regular monthly saving (`góp`, `tiết kiệm`, `gửi`, `gửi tiết kiệm` with `/tháng`, `/month`, or `mỗi tháng`)**: same deposit `PMT` added at the end of every month with monthly compounding at `i = r / 12`. Final balance is `PMT · ((1 + i)ⁿ − 1) / i`, or `PMT · n` at `0%` (or `n = 1`). `góp` requires `/tháng` or `mỗi tháng`; without a monthly qualifier it stays plain text.
- Fractional years that convert to whole months (`0,5 năm` = 6 months, `1,5 năm` = 18 months) are accepted; fractional months (`1,5 tháng`), non-positive terms, compounding periods, or principals, negative rates, arithmetic overflow, and non-annual rate qualifiers (`1%/tháng`) produce a diagnostic. Outside these explicit finance phrases, Vietnamese amount shorthand (`150tr`, `1tr2`, `2 triệu rưỡi`, `18 củ`, `500 cành`) evaluates as a unitless scale unless an explicit currency (`vnd`, `USD`, `₫`) is attached.

Fixtures for these rules: `Tests/VietnameseNotes/NoteConventionTests.swift` (run in both `vi_VN` and `en_US`),
`Tests/VietnameseNotes/VietnameseNotesTests.swift`, `Tests/VietnameseNotes/VietnameseAmountShorthandTests.swift`,
`Tests/Finance/InterestAndLoanPaymentTests.swift`, `Tests/Finance/SavingsAndTotalLoanTests.swift`, `Tests/Tags/TagTests.swift`,
`Tests/References/LineReferenceTests.swift`, and `Tests/Acceptance/NoteFixtures.swift`.

## Known limitations

- `total #an #minh` is a plain section total with two tags; add `#an total + #minh total` instead.
- A tagged amount must come last: `Taxi 120K đã trả #an` shows nothing; write `Taxi 120K (đã trả) #an`.
- Cutting lines and pasting them elsewhere breaks references to them (`line0`), and references inside the pasted text keep their old numbers.
- Converted amounts carry no `≈` marker.
- Only VND displays with its currency sign. `50.000đ` (with `đ`) is read as shorthand text, not money.
- `5 K to °C` reads as 5,000 and shows a conversion error; write `5 kelvin to °C`.
- A single unknown word on its own line (`Phòng`) is an "Unknown variable" error, because that is also how a mistyped variable shows.
- A glued unknown unit (`5kgs`, `50.000đ`) shows nothing instead of an error; this is the price of keeping unknown shorthand as text.
- `đồng` is not a currency keyword (`1 triệu đồng` stays plain text); write `1 triệu vnd` or `1tr₫` for VND money.
- Loan, savings, and interest calculations assume a fixed annual nominal rate, whole-month terms (up to 10,000 years), zero balloon balance, end-of-month loan payments and monthly savings deposits, and no taxes or fees; monthly-quoted rates (`%/tháng`) and fractional-month terms (`1,5 tháng`) are not converted automatically, and savings lines whose total term is not divisible by their `kỳ hạn` compounding period stay plain text.
