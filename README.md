# <img src="docs/media/app-icon.png" width="36" height="36" alt="" align="top"> Tally

Tally is a native macOS calculation notepad. Type one calculation per line on the left. The results on the right update as you edit. Click a result to reuse it on a line below, or Command-click to copy it.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/media/tally-dark.png">
  <img src="docs/media/tally-light.png" width="820" alt="A Tally window with a note about a weekend trip, its lines numbered on the left. Hotel, dinner, and coffee are tagged by who paid, followed by split #an #lan #minh showing minh→an 86.17 USD · lan→an 14.17 USD, a tip with a line reference, half a bitcoin, 100 FPT shares, and 2 chỉ vàng in dong, and kilometers in miles.">
</picture>

<sub>Fictional rates and prices, shown to illustrate the interface.</sub>

## Install

Requires **macOS 14 Sonoma or later** on Apple silicon or Intel.

Paste this line into Terminal:

```sh
curl -fsSL https://raw.githubusercontent.com/minhtu2501/tally/main/install.sh | bash
```

It downloads the latest release, checks its SHA-256, puts Tally in your Applications folder, and opens it. You can [read the script](install.sh) first. Once installed, Tally can check for and install later releases from inside the app.

## Features

- **Notepad-style math**: variables (`rent = 1200`), `prev`, `sum` / `total` / `avg` per section, percentages (`20% of 50`, `5 as a % of 20`), and comments.
- **Reuse results**: click a result to insert a live reference such as `line3`, the line numbered 3 on the left. It updates with its source and follows it when lines move.
- **Sum of a selection**: select a few lines and the footer shows how many have results, their sum, and their average, added up the way `total` and `avg` add up a section. Click either to copy it.
- **Totals by tag and settling up**: add `#an` to any line, then `#an total` adds up those lines and `chia đều #an #minh #lan` shows who pays whom.
- **Units and currencies**: `3 GB to MB`, `0 °C to K`, `100 USD to EUR`, with exchange rates cached for offline use.
- **Cryptocurrency prices**: `0.5 BTC to VND`, `BTC to USD`, `1000000 VND to ETH` for about 50 coins.
- **Stock prices**: `$FPT`, `100 $FPT`, `10 $AAPL to VND` for Vietnamese and US tickers.
- **Vietnamese gold prices**: `2 chỉ vàng`, `1 lượng SJC sang USD`, `2 chỉ vàng nhẫn mua vào`, `50tr sang chỉ vàng`.
- **Vietnamese salary, gross and net**: `lương gross 30tr 1 phụ thuộc` shows the take-home pay and `lương net 25tr` the gross for it, with insurance, deductions and tax on hover, under the rules in force on the day (from 1 July 2026, or from 1 January 2027).
- **Amounts in Vietnamese words**: `1250000 bằng chữ` shows `một triệu hai trăm năm mươi nghìn đồng`, for receipts and contracts.
- **Dates and time zones**: `time in Tokyo`, `PST to ICT`, `today + 3 weeks`, and the Vietnamese lunar calendar: `hôm nay âm lịch`, `15/7 âm sang dương`, `còn bao nhiêu ngày đến Tết`.
- **Notes in your own language**: decimal commas, `x` for multiply, `K`/`M` and Vietnamese amount shorthand (`1tr2`, `2 triệu rưỡi`, `1 tỷ 2`, `18 củ`, `500 cành`), labels, Vietnamese loans, savings, and compound interest (`vay 500tr lãi 9% 20 năm`, `tổng lãi vay`, `gửi 200tr 6% 3 năm`, `lãi kép`, `góp 5tr/tháng 8% 10 năm`, `lãi đơn`). Mix calculations with prose in the same note. See [Vietnamese note conventions](docs/vietnamese-notes.md).
- **Light, dark, or system appearance** with five color themes, and a draggable divider between calculations and results.
- **Menu bar quick notepad** and an optional global shortcut for the full window.
- **Ready-made notes**: start from a Vietnamese template for splitting a trip, a monthly budget, comparing loans, savings and interest, or buying gold (**File → New from Template**).
- **Several notepads**: autosaved locally as JSON, with search across all notepad titles and lines (**⇧⌘F**), plus optional daily backups to a folder you choose (such as iCloud Drive or Dropbox) and safe copy-restore.
- **Copy and export with results**: copy or save the whole notepad as plain text (**⇧⌘C** / **⇧⌘E**) or Markdown (**⌥⇧⌘C** / **⌥⇧⌘E**), or render the notepad or selected lines as a 2× PNG image.
- **Transfer QR codes**: optionally add a Vietnamese bank-transfer QR code to that image for each person who owes you, with the amount filled in.
- **In-app updates**: quiet checks against GitHub Releases with SHA-256 and code signature verification, one-click update and relaunch, or a link to the release page when Tally can't replace itself in place.

No account, no analytics, no API keys.

## Install from the DMG

1. Download `Tally-<version>.dmg` from the [Releases](https://github.com/minhtu2501/tally/releases) page.
2. Open the DMG and drag **Tally** onto **Applications**.
3. Open Tally from Applications.

Tally is ad-hoc signed but **not notarized** by Apple, so the first launch shows a warning that Apple could not verify it. To open it the first time, do one of the following:

- Try to open Tally once and close the warning. Then go to **System Settings → Privacy & Security**, scroll to the message about Tally, click **Open Anyway**, and confirm. This works on every supported macOS version.
- On macOS 14 only, you can instead Control-click (or right-click) **Tally** in Applications, choose **Open**, then click **Open** in the dialog. macOS 15 and later no longer offer this shortcut.
- Or, in Terminal, remove the download quarantine flag:

  ```sh
  xattr -dr com.apple.quarantine /Applications/Tally.app
  ```

After the first launch, Tally opens normally. Each release lists the DMG's SHA-256 so you can check the download with `shasum -a 256 Tally-<version>.dmg`.

## Try a notepad

```text
# Dinner
meal = 80
20% of meal  // tip
total
prev / 4

5 as a % of 20
3 GB to MB
100 USD to EUR
0.5 BTC to USD
time in Tokyo
```

The first section adds the meal and tip to get 96. `prev` uses the last successful result, so the split is 24. A blank line starts a new section for `sum`, `total`, and `avg`. These commands include assignments and expressions and skip earlier aggregate results. Variables and `prev` carry across sections. Headers, comment-only lines, and invalid expressions leave the result cell empty.

To see more at once, choose **File → New from Template** and pick a ready-made note. See [Start from a template](#start-from-a-template).

## Reuse a result on another line

<img src="docs/media/reuse-result.gif" width="680" alt="Animation: clicking the result 114 USD inserts line2 in the note, which becomes line2 + 10%. Clicking that result inserts line5, divided by 3. Changing 12 to 18 in line 2 then updates all three results.">

<sub>The pointer is drawn into this animation.</sub>

Click a result to insert a reference to its line at the insertion point, replacing any selection. `line3` is the result of the third line, with its full precision, unit, and currency:

```text
45 usd
line1 + 10%
line2 / 4
line3 to VND
```

- When the source changes, every line that uses it updates, including chains. You can also type `line3` yourself. If you assign a variable with that name anywhere in the note, the variable wins, and Tally writes new references to that line as `line03`.
- References follow their lines. Adding or removing lines above a source renumbers them in the same edit, so one **⌘Z** undoes both. Pasted text keeps the numbers it was copied with.
- If you delete the source line, the reference becomes `line0` and shows no result. Undo brings the link back.
- References only point up. Clicking a result below the insertion point explains this. Clicking the result of the line you are on starts a new line below with the reference.
- Hover over a reference to see its value, or why it has none.
- **⌘-click** a result to copy its formatted value, or Control-click it for **Copy Result** and **Insert Reference**.

## Add up selected lines

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/media/selection-total-dark.png">
  <img src="docs/media/selection-total-light.png" width="760" alt="A Tally window with a Monthly expenses note where Groceries (280 USD), Utilities (145 USD), and Internet (75 USD) are selected, and the footer shows 3 lines · Sum 500 USD · Avg 166.67 USD.">
</picture>

Select text that touches two or more lines with results, and the footer of the window or the quick notepad shows them added up, for example `3 lines · Sum 500.000 ₫ · Avg 166.666,67 ₫`. A line counts as soon as any part of it is selected. It goes away when the selection is inside one line or you click to place the caret.

- The counted lines are added together as one group, the way `total` and `avg` add up a section, with the same unit conversions and formatting as the results column. A blank line inside the selection doesn't start a new group, so the readout can differ from a `total` typed below the selection, which only adds up the section it ends. When a `total` of the lines would be an error, such as dollars mixed with euros or kilograms with meters, the footer gives the count and the reason instead of a sum. When only the average is out of range, the sum still shows.
- Lines that add up other lines, such as `total`, `avg`, `#an total`, and `chia đều`, are left out, so selecting a section with its own total doesn't count it twice. Hover over the readout to see how many were left out. Headings, comments, errors, dates, and lines without a result are skipped.
- Click the sum or the average to copy it, as **⌘-click** copies a result, or Control-click the readout for **Copy Sum** and **Copy Average**. Your selection stays as it is.
- While you type, undo, or edit the same notepad in the other window, the readout disappears until the new results are ready, so it never shows amounts from the text before the change. A copy chosen from a menu opened before the change copies nothing until then.
- When the footer is too narrow for the whole readout, it drops the line count first and then the average. Hovering shows every value, and Control-click still copies both.

## Split costs with tags

<img src="docs/media/group-trip.gif" width="680" alt="Animation: typing a Vietnamese note about a trip to Đà Lạt. Bus, homestay, dinner, and coffee are tagged #an, #minh, or #lan; #an total shows 1.150.000, and chia đều #an #minh #lan settles on two rows as lan→minh 750.000 and an→minh 250.000.">

```text
Ăn tối 300K #an
Taxi 120K #minh
Cafe: 80K #an
#an total          // 380.000
each = #an total / 2
```

A tag is `#` and a letter, then letters, digits, `_`, or `-`. Put one or more after a line's content; each counts the whole line and none changes the line's own result. Case doesn't matter, but accents do: `#an` and `#ăn` are different tags. A tagged line can have plain words before one amount, with no colon. When it isn't clear which number is the amount, as in `Phòng 2 300K #an`, the line stays empty.

`#an total`, `#an sum`, and `#an avg`, or `total #an` and so on, use every tagged line above them in the whole note, not just the section. They skip other totals and lines without a result, and a plain `total` doesn't count them again. Lines that start with `#` are still headings (`# Dinner`, `#Dinner`) unless they calculate a tag total.

### Who pays whom

```text
Ăn tối 300K #an
Taxi 120K #minh
Cafe 80K #an
chia đều #an #minh #lan   // lan→an 166.666,67 · minh→an 46.666,67
```

Write `chia đều`, `chia deu`, `split evenly`, or `split`, then the people as two or more tags. Tally adds up every line above in the whole note tagged with one of them, by the same rules as `#an total`, and splits the sum equally. Someone who paid nothing, like `#lan`, is still listed and owes a full share. The result shows the fewest transfers that settle everyone's rounded balance (found exactly for up to 16 people who owe or are owed something; with more, at most one fewer than the people), largest shown amount first; equal amounts follow the order the line lists the payers, then the receivers. Names are written as the settle-up line writes them. Transfers that show as zero are left out, and when everyone is even the line shows `settled`. Hover over the result for the total, the share, and what each person paid and owes.

- The line's value is one person's share at full precision, so `each = line4`, `prev`, and `line4 * 2` work. It never counts toward `total` or a tag total.
- A line tagged with two of the listed people, as in `Taxi 120K #an #minh`, could have been paid by either, so the settle-up line stays empty and the hover names that line. A tag that isn't one of the people, as in `Taxi 120K #an #food`, is fine.
- Lines in different currencies don't add up, just as with `#an total`, so the line shows the same error.
- With fewer than two different people (`chia đều #an`), or with anything but a comment after the tags, the line is plain text. If the note has a variable named `split`, `split #an #minh` uses it as before.
- Tally rounds each person's balance, not each transfer, to one step for the whole line: the coarsest precision the ordinary results show any of the balances with (the cent for money; a whole unit at zero decimal places; more digits only when every balance is a small plain number). The balances still add up to zero, and the line settles those. Each person's transfers, as printed, add up exactly to the balance the hover prints, which is within one step of the exact balance, and the line shows `settled` only when the hover shows everyone even. A tiny balance next to larger ones can round away (`2.0001 #a`, `0.9999 #b`, `split #a #b #c` shows `c→a 1`, and the hover says b is even); a tiny balance can also round up to one step. Whenever any balance was rounded, the hover says so and to what step. When several balances are equally far from the step, those who are owed money are rounded up first, then whoever is listed first.
- Lines in other units of the same kind are converted line by line to the unit of the first one, as `total` does, so `°F` lines next to `°C` lines agree with the plain total.
- An amount too large or too small for Tally's numbers gives the usual "outside the supported range" error instead of a result, as does a sum that goes out of range while the lines are added in order, as it would in `total`, even if later lines bring it back, and amounts so large that the rounding step no longer fits in Tally's numbers (the number of people times the largest amount reaching about 10³⁴, or 10²⁸ for coins).
- A result with several transfers that doesn't fit the results column on one row, even shrunk to the smallest readable size, goes on several rows, right-aligned, with as many transfers on each row as fit and a `·` at the end of every row but the last. The line gets just enough room below it for the rows its own text doesn't cover, so the lines after it keep their results and line numbers level with them; widening the window or the column, a smaller font, or fewer transfers bring it back to one row. A single transfer too wide for its row stays on that row, keeps its amount, and has the names shortened in the middle (`extraor…ame→an 60 USD`). Copy as Image lays the rows out by the same rule. Hovering, ⌘-click, and text and Markdown export show the whole result on one line; an amount that is itself wider than the results column is cut off with `…`, like any other long result.

## Write notes in your own language

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/media/vietnamese-notes-dark.png">
  <img src="docs/media/vietnamese-notes-light.png" width="760" alt="A Vietnamese financial plan showing loan, installment, and savings formulas, gross and net salary lines (lương gross 30tr 1 phụ thuộc → 26.592.500 ₫, lương net 25tr vùng 2 → 28.491.620,11 ₫), Vietnamese amount shorthand, Tạm ứng: 150tr, 1250000 bằng chữ (một triệu hai trăm năm mươi nghìn đồng), 21/12/2026 âm lịch (13/11 năm Bính Ngọ), and a plain Vietnamese sentence with no error.">
</picture>

Tally reads numbers the way your Mac writes them. With **Number Format** set to **System** (in **Settings → Editor**), a Vietnamese or German Region reads `4,8` as 4.8 and `280.000` as 280000. An English Region keeps `1,234.5`. Results use the same separators. They show at most two decimals for money and other numbers, or three significant digits below one, within **Maximum Decimal Places**.

```text
cafe = 40 x 25500 vnd                // x multiplies; shows 1.020.000 ₫
250K + 640K                          // K, k and M scale a number: 890.000
1tr2 / 5 - 10%                       // Vietnamese shorthand scales: 216.000
2 triệu rưỡi + 300K                  // rưỡi adds half of the unit: 2.800.000
18 củ + 2 củ - 4 củ rưỡi             // củ = million, cành = thousand: 15.500.000
500 cành + 350 cành                  // 850.000
1 tỷ 2 * 30%                         // trailing digits and additive forms: 360.000.000
vay 1 tỷ 2 lãi 9% 20 năm             // fixed monthly payment: 10.796.711,47 ₫
trả góp 24tr 0% 12 tháng             // zero-interest installment: 2.000.000 ₫
tổng lãi vay 500tr 9% 20 năm         // total loan interest: 579.671.147,02 ₫
tổng trả vay 500tr 9% 20 năm         // total loan repaid: 1.079.671.147,02 ₫
lãi đơn 100tr 6% 6 tháng             // standalone simple interest: 3.000.000 ₫
gửi 2 triệu rưỡi 6% 1 năm            // savings final balance: 2.650.000 ₫
gửi 200tr 6% 3 năm kỳ hạn 6 tháng    // compounded every 6 months: 238.810.459,31 ₫
lãi kép 100tr 6% 3 năm               // standalone compound interest: 19.101.600 ₫
góp 5tr/tháng 8% 10 năm              // regular monthly saving: 914.730.175,91 ₫
Tiền điện: 350K + 150K = 500K        // a written-out "a + b = c" is note text
chi = 3,2(sieuthi) + 5(xangxe)       // words in parentheses after a value are labels
Tạm ứng: 150tr                       // text before the first ":" is a label: 150.000.000
1250000 bằng chữ                     // một triệu hai trăm năm mươi nghìn đồng
lương gross 30tr 1 phụ thuộc         // take-home pay: 26.592.500 ₫
lương net 25tr vùng 2                // gross for that net: 28.491.620,11 ₫
hôm nay âm lịch                      // today's lunar date in Vietnam
15/7 âm sang dương                   // next solar date for 15/7 lunar
còn bao nhiêu ngày đến Tết?          // days until the next Tết
Mình gửi bạn chi tiết bảng tổng hợp nhé:
```

In ordinary expressions, Vietnamese amount scales work glued or spaced, accented or unaccented: `nghìn`/`ngàn`/`cành` (×1.000), `tr`/`triệu`/`củ` (×1.000.000), and `tỷ`/`tỉ` (×1.000.000.000), along with trailing-digit shorthand (`1tr2`, `1tr25`, `1tr250`, `1 tỷ 2`, `2 tỷ 35`), `rưỡi` (`2 triệu rưỡi`, `1 tỷ rưỡi`), and decreasing additive forms (`1 tỷ 200 triệu`, `2tr 500K`). Like `K` and `M`, they are unitless scales in ordinary calculations and attach any explicit currency (`2tr vnd`, `1tr2 USD`). A labelled calculation such as `Tạm ứng: 150tr` now returns `150.000.000` and contributes to section totals. Ordinary Vietnamese phrases where a noun follows (`2 củ cà rốt 15K #an`, `3 cành hoa 50K`, `mua 2 củ khoai`, `1 triệu người`, `hơn 2 tỷ dân`), sentences, headings, and labelled lines that don't calculate stay plain text with no result and no error.

For explicit Vietnamese finance phrases (`vay`, `trả góp`, `tổng lãi vay`/`tổng trả vay`, `lãi đơn`, `lãi kép`, `gửi`/`gửi tiết kiệm`/`tiết kiệm`, and monthly saving `góp`/`tiết kiệm` with `/tháng` or `mỗi tháng`), those Vietnamese amount scales default to VND (while explicit currencies such as `USD` or `EUR` are preserved). Loans assume a fixed annual nominal rate, equal end-of-month payments over a whole number of months, zero remaining balance, and no fees (`P·i / (1 − (1 + i)⁻ⁿ)`, or `P / n` at `0%`), with `tổng lãi vay` and `tổng trả vay` derived from that payment at full precision. `lãi đơn` returns `P·r·n / 12`. Savings (`gửi`, `tiết kiệm`) and `lãi kép` compound annually with simple interest for remaining months (or every `N` months with `kỳ hạn N tháng` when `N` divides the term). Regular monthly saving compounds end-of-month deposits monthly (`PMT·((1 + i)ⁿ − 1) / i`, or `PMT·n` at `0%`). Results keep full unrounded precision for `lineN`, `prev`, totals, currency conversions, and export. See [docs/vietnamese-notes.md](docs/vietnamese-notes.md) for all supported variations and limits.

Dong amounts show with `₫` (`1.020.000 ₫`); type `vnd`, `VND`, or `₫` (`50.000₫`, `₫50.000`). Other currencies show their ISO code. `K`, `k`, and `M` after a number mean thousand and million, glued or spaced (`640K`, `640 K`, `2 M`); write Kelvin as `300 kelvin`, `300 °K`, or convert `to K`. A line with an `=` that isn't a `name = value` assignment, such as `3 + 4 = 7`, is note text: Tally doesn't check it and never marks it as an error.

End a line with `bằng chữ` (or `bang chu`) to write its amount out, as receipts and contracts need: `1tr2 bằng chữ`, `(300K + 80K) * 2 bằng chữ`, `total bằng chữ`, `#an total bằng chữ`, or `Tổng cộng: 1250000 bằng chữ`. Only a tag or a comment may follow.

- The line's value stays the number, so `prev`, `line3`, variables, and totals work as if the words weren't there, also when there are no words for it. Hover to see the exact amount the words say, in full whatever **Maximum Decimal Places** is; **⌘-click** copies the whole text on one line.
- Plain numbers and dong are read in whole `đồng`, US dollars as `đô la Mỹ` and euros as `euro`, both with `xu` for cents (`12,5 USD bằng chữ` is `mười hai đô la Mỹ năm mươi xu`), and other currencies with their code. When the amount had to be rounded for this, the hover also shows what it was rounded from, with enough digits to see which way.
- Text too long for the results column goes on several rows between words, in the editor and in **Copy as Image**, and the line makes room for them.
- Amounts up to 999 triệu tỷ (just under 10¹⁸) are read. Units, percentages, dates, larger amounts, and fractions of currencies read only whole (`0,5 BTC`, `5,25 KWD`) have no words; the line shows its usual result and the hover says why. In a sentence such as `Viết bằng chữ in hoa`, the words are ordinary text.

Write `lương gross` and a monthly salary to see what a resident employee in Vietnam takes home, or `lương net` (`lương thực nhận`) and the take-home pay to see the gross it needs: `lương gross 30tr`, `lương gross 30tr 2 người phụ thuộc`, `lương net 25tr 1 phụ thuộc vùng 2`. Dependants and a region (`vùng 1` to `vùng 4`, region I by default) are optional; the amount can be a variable, `prev` or `line3`, and the result counts like any other.

- Hover for the breakdown: social, health and unemployment insurance with their rates (and any cap that applies to that calculation), family deductions, taxable income, tax by bracket, net, the period the rules are for, and the laws they come from.
- The figures are an estimate, and the law changes. Tally uses the rules in force on the day in Vietnam: from 1 July 2026, the Personal Income Tax Law 109/2025/QH15 (five brackets, deductions of 15,5 million and 6,2 million per dependant), insurance of 8%, 1,5% and 1% capped at 20 times the base salary of 2.530.000 ₫ and 20 times the regional minimum wage; from 1 January 2027, the same with the higher minimum wages of Decree 399/2026/NĐ-CP. Tally assumes a resident employee with a labour contract of three months or more, insurance on the whole gross, no allowances or tax-exempt income, and a monthly salary. Below the regional minimum wage the hover says insurance may differ. See [the law and sources](docs/vietnamese-notes.md#salary-gross-and-net-the-law-and-assumptions).

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/media/salary-hover-dark.png">
  <img src="docs/media/salary-hover-light.png" width="760" alt="A Tally window showing lương gross 30tr 1 phụ thuộc (26.592.500 ₫) and lương net 25tr vùng 2 (28.491.620,11 ₫), with the pointer hovering over 26.592.500 ₫ and the breakdown tooltip showing gross, social, health and unemployment insurance, family deductions, taxable income, tax by bracket, net, effective period, legal basis, and estimate note.">
</picture>

<sub>Illustration of the app's hover text. The pointer and tooltip are drawn for this image.</sub>

Check dates on the Vietnamese lunar calendar (1900–2100, UTC+7): `hôm nay âm lịch`, `ngày mai âm lịch`, `21/12/2026 âm lịch`, `15/7 âm sang dương`, `Tết 2027 sang dương`, or `còn bao nhiêu ngày đến Tết?`. Phrases work only as whole lines (with optional `name =`, `?`, and comments), so headings and prose such as `Tiền Tết: 5tr` or `Tết này về quê` stay text. A lunar date's value is its solar date for arithmetic (`prev + 3 days`), and a day count is a quantity in days (`prev to weeks`). Hover for the matching solar or lunar date. See [Lunar calendar](docs/vietnamese-notes.md#lunar-calendar).

Long lines wrap in the editor, and each result stays beside the first line of its calculation. A thin scroll bar appears while you scroll and hides when idle, even if macOS always shows scroll bars.

## Convert cryptocurrencies

<img src="docs/media/coins-and-stocks.gif" width="680" alt="Animation: typing BTC to USD and $FPT shows the price of one coin and one share. Then 0.5 BTC to VND, 100 $FPT, 10 $AAPL to VND, and 2 chỉ vàng each show an amount in dong, and total adds them up to 1,337,000,000 ₫.">

<sub>Fictional rates and prices, shown to illustrate the interface.</sub>

```text
0.5 BTC to VND
BTC to USD                  // the price of one
1000000 vnd to BTC
savings = 0.25 BTC
savings + 10%
savings to VND
```

Coins work like currencies in arithmetic, percentages, variables, `total`, and conversions. Write the symbol in capitals, right after a number or beside `to` or `in`. Many symbols are ordinary words, so `0.5 btc` and `LINK in bio` are not coins. Your own variables win: after `SOL = 5`, `SOL` is your number. Currency codes and units win too.

Tally knows these coins: AAVE, ADA, ALGO, APT, ARB, ATOM, AVAX, BCH, BGB, BNB, BTC, CRO, DAI, DOGE, DOT, ENA, ETC, ETH, FIL, HBAR, HYPE, ICP, INJ, KAS, LEO, LINK, LTC, NEAR, OKB, ONDO, OP, PAXG, PEPE, POL, QNT, RENDER, SHIB, SOL, STX, SUI, TAO, TON, TRX, UNI, USDC, USDT, WLD, XAUT, XLM, XMR, XRP, and ZEC.

Coin amounts show up to eight decimals, whatever **Maximum Decimal Places** (in **Settings → Editor**) says, and more when a smaller amount would otherwise read as 0. An amount below one that was worked out from a coin price, such as `PEPE to USD`, keeps three significant digits.

## Look up stock prices

```text
$FPT                        // the price of one share, in ₫
100 $FPT
10 $AAPL to VND
capital = 100 $FPT + 200 $HPG
$MBS                        // MB Securities, on HNX
$VNM.VN                     // Vietnam
$VNM.US                     // United States
```

Type `$` directly followed by a ticker in capitals. The result is money in the currency the stock trades in, so arithmetic, percentages, `total`, and conversions work as usual. `$100`, `$ 100`, and `$fpt` are not tickers. Write a share class as `$BRK-B` or `$BRK.B`.

- **Markets.** Tally looks for a three-character ticker in Vietnam first and then in the US. It looks for other tickers in the US only. Add `.VN` or `.US` to choose: `$VNM` is Vinamilk, and `$VNM.US` is a US fund. A listing without a trade in the last 30 days counts as not listed. Tally remembers the market it found, so the answer doesn't switch later.
- **HNX and UPCoM.** Tally has a built-in list of the stocks on these two exchanges, made on December 18, 2026. Their prices come from VNDirect. `$MBS` is MB Securities, and `$MBS.US` is a US fund. A listed ticker never falls back to a US stock, so the result stays blank without a trade in the last 30 days.
- **S&P 500 exceptions.** These 34 tickers on that list are also in the S&P 500, so without a market they mean the US company: AIG, AME, AMP, APP, BAX, CAT, CLX, CMI, CMS, CNC, DLR, DOC, DRI, DVN, EME, GLW, GPC, HLT, MAS, MCO, MPC, MTB, NUE, PCG, PEG, RCL, SJM, STT, TFC, TRV, UPS, VMC, VST, and VTR. Add `.VN` for the Vietnamese one: `$CAT` is Caterpillar, and `$CAT.VN` is a Vietnamese company. `$FOX` is FPT Telecom, and `$FOX.US` is Fox Corporation.
- **Check the match.** Rest the pointer on a result to see the company, exchange, price, currency, time of the price, and who supplied it. If a result is blank, resting the pointer there says why.

HNX and UPCoM prices come from VNDirect, and all others, including HOSE, from Yahoo Finance. Both services are unofficial and can change or stop at any time. Prices may be delayed, and they are not investment advice. **Tally sends the tickers you type with `$` in the open note to the service that covers them.**

## Look up gold prices

```text
2 chỉ vàng                  // SJC bars at the selling price, in ₫
1 lượng vàng
5 phân vàng
vàng                        // one lượng
2 chỉ vàng nhẫn             // 999.9 rings
2 chỉ vàng mua vào          // what a shop pays you
1 lượng SJC sang USD
50tr sang chỉ vàng          // how much gold 50 million dong buys
```

Write a weight, then `vàng` or `SJC`: `chỉ` (3.75 g), `lượng` or `cây` (37.5 g, ten chỉ), `phân` (a tenth of a chỉ). Accents and capitals are optional (`2 chi vang`). The result is money in dong, so arithmetic, percentages, `total`, tags, references, and conversions work as with a stock price. These words only mean gold together: `3 cây bút 15K`, `chỉ 200K`, `số lượng 3`, and `Áo vàng 350K #an` read as before.

- **Which gold.** Plain phrases and `SJC` price SJC bars. Add `nhẫn` after `vàng` for plain 999.9 rings.
- **Which price.** Tally uses the price a shop sells at, which is what you pay. Add `mua vào` (or `mua`) for what a shop pays you, or `bán ra` (or `bán`) to say the default.
- **`vàng` alone.** It is one lượng when it is the whole line or part of a calculation, as in `vàng * 2` or `vàng to USD`. After a label it is a color or a description, so `Màu: vàng` and `Loại: vàng SJC` stay text; write a weight there, as in `Của hồi môn: 2 chỉ vàng`. In a note with a variable named `vàng`, the word is that variable.
- **Conversions.** `to`, `in`, and `sang` convert a gold phrase to a currency, or an amount of money to a weight of gold. `sang` only converts when the line itself names the gold; a variable, `prev`, or `line3` that holds gold needs `to`, as in `a to USD`. The weight converts on to grams: `prev to g`.
- **World gold.** `1 oz gold` is world gold, the same as `1 XAU`: its price per troy ounce comes from the daily currency table, not from a Vietnamese shop, and it converts with `to`.
- **Check the price.** Rest the pointer on a result to see both prices per lượng, the kind of gold, who listed it, and the time the price board was updated. When the price comes from PNJ's second board, the time is when that price last changed.

Prices come from PNJ's public price board, the one behind [its gold price page](https://giavang.pnj.com.vn). It is unofficial and can change or stop at any time. Prices may be delayed, PNJ's are one shop's listed prices, and they are not investment advice.

## Calculate from the menu bar

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/media/quick-notepad-dark.png">
  <img src="docs/media/quick-notepad-light.png" width="600" alt="The quick notepad, a small panel with a lunch order, its total, and the total plus 10%. Buttons at the top switch notes and open the full window, and a clock button sits at the bottom right of the footer.">
</picture>

Click Tally’s circled **=** icon once in the macOS menu bar. The quick notepad opens beneath it with the editor focused, so you can type immediately. Press **Escape**, click outside the panel, or click the icon again to dismiss it.

The panel and full window share the selected notepad, autosave, and settings. Each notepad has its own undo history. You can type in the panel and undo that edit in the full window with **⌘Z**.

- Click the notepad title to switch notes, or choose **New Notepad** or **New from Template**. The list uses the same most-recent-first order as the full window and **⌘1**–**⌘9**.
- Click the diagonal arrows (**Open Full Window**) to continue in the full window.
- Click **…** (**More Actions**) to search all notepads, copy or export the current notepad with results, insert the default currency, start a note from a template (**New from Template**, right after **Insert Default Currency**), check for updates, open **Settings…**, or quit Tally.
- Click the clock button at the bottom right to inspect currency rates and any prices the note uses or choose **Refresh Rates**; pressing **Escape** once closes that popover, and pressing it again dismisses the panel.

## Manage notepads and settings

- The full window's toolbar shows the current notepad's title, followed by **Search All Notepads**, **Copy or Export**, an update indicator when a newer release is available, and **Settings**. Click the notepad title to open the notes list as a dropdown, most recently edited first, with a checkmark on the current notepad. Choose a title to switch notes, **New Notepad** (or press **⌘N**) or **New from Template** to create one, or **Rename…** (also on Control-click of a title) to change its name. With eight or more notepads, a search field at the top filters the list; press **Return** to open the first match.
- To delete a notepad, hover over its row in the dropdown and click the trash button, Control-click the title and choose **Delete…**, choose **Delete “<title>”…** at the bottom of the dropdown, or choose **Notepads → Delete “<title>”…** in the menu bar. Tally asks before deleting and then moves the note's file to the macOS Trash, so you can recover it from there. Deleting the current notepad opens the next most recently edited one. Deleting the last notepad leaves a fresh empty **Untitled** notepad. The quick notepad stops listing a deleted note right away. Delete has no keyboard shortcut because **⌘⌫** deletes to the start of the line while you type.
- Press **⌘1** through **⌘9** to open the first nine notepads in the dropdown's order, most recently edited first. The **Notepads** menu in the menu bar lists them with their shortcuts and checks the current one, and the dropdown shows each row's shortcut on hover. In the quick notepad these shortcuts switch notes in place; elsewhere they bring up the full window. They don't fire while **Settings → General** records a shortcut, and they don't affect typing.
- Tally saves each edit and rename atomically to a JSON file in `~/Library/Application Support/Tally/Notes/`. It restores your last selection on launch. If a write fails, choose **Retry Save**. **Quit Tally** retries pending saves and keeps the app open if changes remain unsaved.
- Drag the divider between your calculations and their results to resize both sides, and double-click it to restore the default width. Tally remembers one width for the full window and another for the quick notepad, across all notes. Results too long for a narrow column are shortened, but **⌘-click** still copies the full value.

### Start from a template

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/media/template-dark.png">
  <img src="docs/media/template-light.png" width="760" alt="A Tally window showing the Mua vàng template opened via New from Template, with the caret at số_chỉ = 2 and sample PNJ gold prices for SJC bars, buying back, 999.9 rings, one lượng in dong and USD, and how many chỉ 50 million dong buys.">
</picture>

<sub>Fictional rates and prices, shown to illustrate the interface.</sub>

**New from Template** follows **New Notepad** in the full window's notes dropdown, in the **File** menu, and in the quick notepad's notes menu (the notepad title). The quick notepad's **…** (**More Actions**) menu has it too, after **Insert Default Currency**. Each template is a Vietnamese note that shows a few things Tally can do, with invented names and round amounts:

| Template | What it shows |
|---|---|
| **Chia tiền chuyến đi** | Tagged expenses for An, Minh and Lan, a `total`, each person's share, and `chia đều #an #minh #lan` |
| **Ngân sách tháng** | Income and spending with `18tr`, `1tr2`, `850K`, `line2 + line3`, variables, what is left, and the share left over |
| **So sánh khoản vay** | One amount and three offers, each with its rate and years: the monthly payment (`vay …`), the total interest (`tổng lãi vay …`), and the signed differences |
| **Tiết kiệm và lãi** | One deposit, rate and term used by `gửi`, `lãi kép`, renewal every six months (`kỳ hạn 6 tháng`) and a monthly `góp`, and the difference from a goal |
| **Mua vàng** | The price of a few chỉ and what a shop pays when you sell the same weight back, rings, one lượng in ₫ and in USD, and about how much gold a budget buys |

Each input a template uses more than once is written once, near the top (`tiền_vay = 1 tỷ 2 vnd`, `lãi_A = 9`, `năm_A = 20`, `số_chỉ = 2`), and the lines that use it refer to it, so changing one number updates every line that depends on it. Inside a loan, savings or gold phrase, a rate, term or weight from a variable goes in parentheses: `vay tiền_vay lãi (lãi_A)% trong (năm_A) năm`, `(số_chỉ) chỉ vàng`. A line can also build on another, as the USD price converts the lượng line above it with `line9 to USD`.

Choosing one makes an ordinary notepad named after the template, opens it, and puts the cursor at the end of its first amount, ready to change. It is saved, searched and backed up like any other note, and nothing is downloaded. Choosing the same template again makes another copy (`Mua vàng 2`). The gold prices need the network; without them, the gold lines stay empty until Tally fetches a price. The templates use whole numbers only, so they read the same with either Number Format. Their text is in `Tally/App/NoteTemplates.swift`.

### Search all notepads

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/media/search-notepads-dark.png">
  <img src="docs/media/search-notepads-light.png" width="760" alt="A Tally window with the cross-notepad search popover open beneath the magnifying glass button, showing three matches for 'trip' across Weekend trip (Line 1), Trip checklist (Title), and Monthly budget (Line 5).">
</picture>

Click the magnifying glass in the toolbar, choose **Notepads → Search All Notepads…**, or press **⇧⌘F** to search titles and content across all notepads (including committed edits from the quick notepad). Search is literal and case-insensitive, treats Vietnamese diacritics as distinct, and matches canonically equivalent Unicode spellings. Body matches show the notepad title, 1-based line number, and a short preview; use **↑**/**↓** and **Return** (or click) to open that notepad in the full window and jump straight to the matched line, or press **Escape** to close. Title-only matches open the notepad at the start. If a note changed or was deleted before you open a result, Tally refreshes the results instead of jumping to stale text.

### Copy and export with results

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/media/copy-as-image-dark.png">
  <img src="docs/media/copy-as-image-light.png" width="600" alt="A 2× PNG card rendered by Tally's Copy as Image for the Đi Đà Lạt note, showing the title header, line numbers, tagged expenses, total, a two-row chia đều #an #minh #lan result, and two Vietcombank transfer QR codes below for lan (1.150.000 ₫) and minh (750.000 ₫) to an invented account.">
</picture>

<sub>Example QR codes with a fictional account.</sub>

Click the share button in the toolbar, open **… → Copy or Export** in the quick notepad, or use the menu bar:

- **Edit → Copy with Results (Plain Text)** (**⇧⌘C**) or **File → Export as Plain Text…** (**⇧⌘E**)
- **Edit → Copy with Results (Markdown)** (**⌥⇧⌘C**) or **File → Export as Markdown…** (**⌥⇧⌘E**)
- **Edit → Copy as Image** or **File → Export as PNG…** (becomes **Copy Selection as Image** / **Export Selection as PNG…** when your selection spans at least one full line)

Ordinary **⌘C** still copies only your selected text, and copying or exporting never changes your notepad, selection, focus, or undo history. Text formats preserve blank lines, comments, non-calculating lines, and logical line order, omit the line-number gutter, match the results column's precision, locale, currencies, units, totals, tags, and `lineN` values from one consistent snapshot, and save UTF-8 `.txt` or `.md` files with a sanitized suggested name without making any extra network requests.

**Copy as Image** and **Export as PNG…** render a clean 2× card of your notepad (or selected lines, keeping their real line numbers) with its title, two-column layout, fonts, syntax colors, current theme, and light or dark appearance, trimming trailing blank lines and copying PNG and TIFF to the clipboard so you can paste straight into chat apps like Zalo, Messenger, Telegram, or Slack without losing the layout.

Plain text appends each calculated result with `  →  `, while Markdown writes a heading and a two-column table with escaped cells:

```text
meal = 80 USD  →  80 USD
20% of meal  →  16 USD
total  →  96 USD
```

```markdown
# Dinner

| Line | Result |
| --- | ---: |
| `meal = 80 USD` | 80 USD |
| `20% of meal` | 16 USD |
| `total` | 96 USD |
```

#### Transfer QR codes

The image can carry a QR code for each person who owes you after a settle-up line, so they scan it in a Vietnamese banking app and pay. Open **Settings → Transfers**, choose your bank, enter your account number and your tag (such as `#an`), and turn on **Add transfer QR codes to note images**. The account holder's name is optional.

- The codes come from the last settle-up line in the image, one for each transfer to your tag, below the note's text. If that line has an error or no transfer to you, the image has no codes. Each shows the payer, the amount to pay, your bank, your account number, and your name if you entered it.
- Codes are for dong. An amount with no currency counts as dong, and other currencies and units get no code. Banks take whole dong, so the code and its caption round `166.666,67 ₫` to 166.667 ₫. An amount that rounds to zero, or has more than 13 digits, gets no code.
- The transfer message is the payer's tag, `tra tien` ("pays back") and the note's title, without accents and in at most 25 characters, as in `lan tra tien di da lat`. A long title is shortened at a word boundary when possible, and left out when too little room is left or the note is still called Untitled (including numbered copies such as Untitled 2). Two payers who would get the same message get a number (`tuan tra tien 2 di da lat`).
- Changing the bank, or leaving the account number or tag empty or invalid, turns the switch off until you turn it on again.
- If a large group makes the image too tall, turn the codes off or split the group.
- **Anyone who gets the image can read your account details**, and turning the switch off affects new images only. The message after copying or exporting says how many codes were included.
- Check the name and amount your banking app shows before paying. Tally can't tell whether an account exists or a transfer arrived.

Codes appear only in images, never in the editor or in plain text and Markdown.

### Settings and backups

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/media/settings-dark.png">
  <img src="docs/media/settings-light.png" width="820" alt="All five tabs of Tally's Settings window: General (Appearance, Color Theme, and Shortcut), Editor (Editor font and size, and Results number format, decimal places, and default currency), Transfers (Vietcombank, an invented account number and holder name, #an tag, and the transfer QR codes toggle), Backups (daily backup toggle, folder, Backup Now, Restore, and last backup status), and Updates (automatic check toggle, Version 1.5.2, Check Now, and up-to-date status).">
</picture>

- **Settings → General** controls **Appearance** (**System**, **Light**, or **Dark**, applied immediately across all windows), **Color Theme** (**Default**, **Ocean**, **Forest**, **Amber**, and **Violet**, each with light and dark variants), and the **Shortcut** group: click **Record…** beside **Show or Hide Full Window** and press a letter, number, symbol, Space, or arrow with at least two of Control, Option, Shift, and Command to toggle the full window. Escape cancels recording, **Clear** disables the shortcut, and macOS reports conflicts.<br>
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/media/themes-dark.png">
    <img src="docs/media/themes-light.png" width="820" alt="The same note in five windows, one for each color theme: Default, Ocean, Forest, Amber, and Violet.">
  </picture>
- **Settings → Editor** controls the **Editor** font and size and **Results** number format, maximum decimal places, and default currency (**Edit → Insert Default Currency** inserts the literal currency code at the caret or replaces the selection without changing existing calculations).
- **Settings → Transfers** holds the bank, account number, account holder, and tag for [transfer QR codes](#transfer-qr-codes) in note images, and the switch that adds them, which is off until you turn it on.
- **Settings → Backups** offers opt-in snapshots of all notepads to any folder you choose outside Tally's Notes folder, such as a folder in iCloud Drive or Dropbox. When enabled, Tally creates one completed JSON snapshot per day while running (including on launch after a missed day and after wake), keeps the 10 most recent Tally-owned snapshots, and never deletes other files in that folder. Click **Backup Now** to create a snapshot immediately; Settings shows the last successful backup or the latest error while preserving earlier good backups. To recover notes, open **Settings → Backups → Restore…** or **Notepads → Restore from Backup…**, pick a snapshot from the backup folder (or choose any snapshot file, legacy Tally note JSON file, or legacy `Notes` folder), and confirm **Restore Copies**. Tally validates the backup first and restores every notepad as a new copy (`<title> (Restored)`) without overwriting current notepads.
- **Settings → Updates** controls automatic update checks, shows the current version and last check time, and lets you check for or install updates (see [Updates](#updates) below).

### Updates

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/media/update-available-dark.png">
  <img src="docs/media/update-available-light.png" width="760" alt="A Tally window with the accented outline arrow update indicator in the toolbar and its popover open beneath it, showing a sample newer version (Tally 1.6.0 is available, You have 1.5.2, What's New) with Skip This Version and Update Now buttons.">
</picture>

<sub>Sample update</sub>

Tally checks GitHub Releases for a newer stable version at launch and at most once every 24 hours while running. You can turn this off in **Settings → Updates** (**Automatically check for updates**, on by default), see the current version and last check time, or check on demand with **Check Now**, **Tally → Check for Updates…**, or **… → Check for Updates…** in the quick notepad. Installing is never automatic.

- When a newer release is out, Tally shows it quietly in **Settings → Updates**, in the quick notepad's **…** menu, and with an accented outline arrow button in the window toolbar (never a modal on launch). Choose **Update Now**, open **What’s New** for the release page, or choose **Skip This Version** (a skipped version stays hidden on automatic checks until a newer release ships, and still appears if you check manually).
- **Update Now** downloads `Tally-<version>.dmg` and its `.sha256` file from GitHub, checks the SHA-256 hash, mounts the DMG read-only, verifies the bundle identifier (`io.github.minhtu2501.tally`), version, and `codesign --verify --deep --strict`, swaps Tally in place while keeping your old copy until the replacement succeeds, unmounts and cleans up temporary files, and relaunches. Your notepads and settings are untouched.
- If Tally can't replace itself in place (for example, if its folder isn't writable, macOS translocated the app, or you opened it directly from a DMG), Tally explains why and offers **Open Download Page** instead. It never asks for an administrator password.
- Checks send a plain `GET` to `github.com/minhtu2501/tally/releases/latest` and read the redirect to identify the latest release. Tally sends a generic `User-Agent` without cookies or identifiers. Failed automatic checks stay silent. A manual check shows the result, including when Tally is up to date or the check failed.

## Currency rates offline

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/media/rates-status-dark.png">
  <img src="docs/media/rates-status-light.png" width="820" alt="A Tally window with a Savings note converting 500 USD and 0.5 BTC to dong, pricing 100 FPT shares and 2 chỉ vàng, and totaling them to 1,299,500,000 ₫. The footer shows Powered by CoinGecko next to the clock button, with its popover open above it listing current currency rates, CoinGecko coin prices, Yahoo Finance stock prices, PNJ gold prices, Data sources and privacy, and Refresh Rates.">
</picture>

<sub>Fictional rates and prices, shown to illustrate the interface. Illustration of the popover; the popover is drawn for this image.</sub>

Tally loads a local snapshot before requesting the latest USD table from the public currency-api feed at startup. While it runs, automatic checks run every hour, after the Mac wakes, and when activated, downloading again when the table is not dated today (UTC) or is more than 12 hours old (subject to backoff after an error). Choosing **Refresh Rates** manually requests the currency table regardless of that automatic schedule, and asks Tally to check the open note's market prices subject to their own schedules. If the first currency source fails or returns a table older than today (UTC), Tally also asks the second and keeps the newer table.

The small clock button at the right of the footer, in both the window and the quick notepad, always reports the health of the currency table and adds rows for coins, stocks, and gold when the open note uses them, including prices it is still waiting for. Click it to open a popover showing whether each source is current, stale, missing, or using a fallback, along with dates, source notes, refresh errors, a hint when no coin row is shown, a **Data sources and privacy** link, and **Refresh Rates**. The button shows a warning badge when the currency table or a relevant market source is stale, missing, loading for the first time, using a bundled fallback rate, or using a gold price board updated more than a day ago; the badge also appears on time if rates or prices grow stale while the note sits idle. Resting the pointer on the button shows that one reason—naming the pair when a single bundled fallback pair is the only warning on a current or cached table—or a count when several sources need attention; the full details are always in the popover. A failed refresh shows in the popover's details for that source, a currency retry in progress can temporarily replace the currency error with "Checking for updated rates…", and an error by itself does not raise the badge while the data on hand is still current.

A failed refresh leaves the last available table in use. Tally stores downloaded rates in `~/Library/Application Support/Tally/exchange-rates.json` and marks a table stale after more than two UTC calendar days. The date describes the table as a whole. Individual pairs missing from a recent table can use rounded bundled rates dated **January 1, 2025**; while a result uses such a pair, the button shows its badge, the popover lists the fallback pairs, and the tooltip names the pair when it is the only warning.

### Coin prices

Coin prices come from two places. The daily currency-api table above includes most of the listed coins and is stored for offline use. While the open note uses a coin, Tally also asks [CoinGecko](https://www.coingecko.com) for fresher prices. The newer price wins for each coin. HYPE, TON, TAO, ENA, ONDO, WLD, BGB, and RENDER have prices from CoinGecko only.

Tally checks for new coin prices when you edit or open a note, switch to Tally, or choose **Refresh Rates**. It sends at most one request every five minutes, only while Tally is in use, and waits longer after an error or when CoinGecko limits requests. Only the time of the next allowed request is stored, in `~/Library/Application Support/Tally/coin-requests.json`, so reopening Tally doesn't send extra requests.

CoinGecko prices are kept in memory only, for at most 24 hours. Offline, and until the next request after you reopen Tally, coins use the daily table. The eight coins that only CoinGecko has stay blank then, and resting the pointer on the empty result says why.

The coin line behind the footer's clock button appears while a displayed result uses a coin (including a plain amount such as `0.5 BTC`) or a line waits for a coin's price. It shows the oldest price in use—a UTC date when it comes from the daily table, or a date and time from CoinGecko—and marks it stale after an hour. While a result in the note comes from a CoinGecko price, **Powered by CoinGecko** stays in the footer next to the button and under the coin line in the popover. No coin prices are bundled with the app, so a coin without a known price leaves its result blank.

### Stock prices

Tally looks up the tickers in the open note about a second after you stop typing, and again when you edit or open a note, switch to Tally, or choose **Refresh Rates**. It asks for each ticker at most once every five minutes, only while Tally is in use. It checks an unknown ticker again after a day. After an error or a refusal by Yahoo or VNDirect, it stops asking that service for at least ten minutes and keeps using the other. Prices are stored in `~/Library/Application Support/Tally/stock-prices.json` for offline use. The stock line behind the footer's clock button shows when the oldest one was fetched and from where, and marks it stale after an hour.

### Gold prices

Tally asks for gold prices when the open note uses a gold phrase, on the same occasions as stock prices: about a second after you stop typing, when you edit or open a note, switch to Tally, or choose **Refresh Rates**. Each request returns the whole price board. Tally asks PNJ's main board first, and asks its second board in the same round only for an SJC price that the main one could not supply, so a round is one request or two. Each board gets at most one request every five minutes, only while Tally is in use, and waits on its own after an error, or for as long as it asks, up to a day.

The boards are unofficial, so when fetching Tally rejects a price that looks wrong: a buying price above the selling price, a gap of more than 10% between them, the same product listed twice with different prices, a newly fetched board last updated more than 30 days ago, or a price less than half or more than twice that of world gold. World gold comes from the daily currency table, and only counts while the table is at most a week old and not dated in the future. Without it, a price must be between 40 and 500 million dong per lượng. A newly fetched price that fails is never shown or stored. A usable one replaces the stored price, unless the same board gave Tally a newer one.

Prices already cached in `~/Library/Application Support/Tally/gold-prices.json` stay available offline. The gold line behind the footer's clock button shows when they were fetched and marks them stale after an hour. If a price board was last updated more than a day ago, the line labels it with its age and raises the warning badge, however recently Tally fetched it. No gold prices are bundled with the app, so without a stored price a gold line has no result, and resting the pointer there says why.

### Bundled currency rates

The bundled table covers USD, VND, EUR, GBP, JPY, CAD, and AUD. Both currencies must appear together in a single table. A pair missing from both tables leaves its result blank. The currency picker lists ISO codes beyond this offline set.

## Data sources and privacy

Your notes stay on this Mac. Tally contacts these services:

| Address | When | What it receives |
| --- | --- | --- |
| `cdn.jsdelivr.net`, and `latest.currency-api.pages.dev` if the first fails or returns a table older than today (UTC) | At launch, on automatic checks when due (hourly until today's UTC table is fetched, every 12 hours after, subject to backoff), or when you choose **Refresh Rates** | A request for the whole USD table |
| `api.coingecko.com` | While the open note uses a coin | The full list of coins above, whichever one you use |
| `query1.finance.yahoo.com` | While the open note uses a HOSE or US ticker, or one Tally doesn't know, typed with `$` | Those tickers, one request per lookup |
| `api-finfo.vndirect.com.vn` | While the open note uses a ticker on the HNX and UPCoM list, typed with `$` | Those tickers, one request per lookup |
| `edge-api.pnj.io`, and `edge-cf-api.pnj.io` if that has no usable SJC price | While the open note uses a gold phrase, at most once every five minutes each | A request for the whole price board, whichever gold you use |
| `github.com` (and GitHub release downloads when you click **Update Now**) | At launch and at most once every 24 hours while running when **Automatically check for updates** is on, or when you check manually | A plain `GET` to `/minhtu2501/tally/releases/latest` to read its redirect. **Update Now** requests the release DMG and `.sha256`. |

No request contains amounts, an identifier, or any note text other than those tickers. Tally sends no cookies and replaces the default User-Agent, which would name your macOS version, with a generic one. It accepts prices and rates only from the address it asked, over HTTPS, and does not follow a redirect to another one. As with any request, the server sees your IP address.

Your bank details in **Settings → Transfers** stay in Tally's preferences on this Mac. They aren't written into notes or backups, and no request contains them. Tally makes the QR codes itself, without a network request. They leave your Mac only in images made with the switch on.

- **CoinGecko.** Coin prices are powered by [CoinGecko](https://www.coingecko.com). The CoinGecko API and its data are the property of CoinGecko, and its [API terms](https://www.coingecko.com/en/api_terms) apply to them.
- **Yahoo Finance and VNDirect.** Stock prices come from unofficial services that neither company supports for this use.
- **PNJ.** Gold prices come from the public price board of PNJ (Phú Nhuận Jewelry), an unofficial use that PNJ doesn't support. They are one shop's listed prices, not an official or market rate.
- **No warranty.** Prices and rates are provided as they are, without warranty of any kind. They can be wrong, late, or missing, and they are not investment advice. CoinGecko, Yahoo, VNDirect, and PNJ don't endorse Tally, and none of them is liable for it or for anything you do with these prices.

## Building from source

Tally runs on macOS 14 or later. Use Xcode 16 or later for the app’s synchronized source folder. The local TallyEngine package requires Swift tools 5.10 or later. There are no external package dependencies or API keys.

Clone the repository, open `Tally.xcodeproj`, select the shared **Tally** scheme and **My Mac**, then choose **Product → Run** (⌘R). Tally opens an untitled notepad on first launch.

For CI, select a full Xcode installation with `xcode-select` or `DEVELOPER_DIR` and run `./ci.sh` from the repository root. It prints the toolchain versions and runs these checks in order.

```sh
swift build
swift test
xcodebuild -project Tally.xcodeproj -scheme Tally -destination "platform=macOS" CODE_SIGNING_ALLOWED=NO build
xcodebuild -project Tally.xcodeproj -scheme Tally -destination "platform=macOS" CODE_SIGNING_ALLOWED=NO test
```

The `TallyEditorTests` bundle compiles the editor sources, `NoteLibrary`, `NoteTemplates`, cross-notepad search, plain-text/Markdown/PNG export, transfer QR codes, selection totals, notepad rename, backup storage/scheduling, in-app update logic, Settings, and `TallyWorkspace` directly. It checks wrapping, result alignment, multi-row settle-up and amount-in-words results, selection totals, note templates, gold/lunar/salary display, references and undo across both windows, autosave, note deletion and renaming, the ⌘1–⌘9 order, cross-notepad Unicode/Vietnamese search and navigation, plain-text, Markdown, and PNG image export, backup scheduling, retention, failure preservation, and recovery, and update checking, DMG verification, and rollback without launching Tally or touching its data. Deletion, backup, and update tests use temporary folders instead of the real Trash, user backup folders, or `/Applications/Tally.app`.

To build a release DMG like the one on the Releases page (universal arm64 + x86_64, ad-hoc signed), run:

```sh
scripts/package-release.sh /path/to/output
```

It builds with `xcodebuild` into a temporary folder, signs with `codesign -s -`, creates `Tally-<version>.dmg` with `hdiutil`, and prints its SHA-256. The version comes from `MARKETING_VERSION` in the Xcode project.

To redraw the pictures in this README after changing the interface, run `scripts/render-readme-media.sh`. It draws the app's own views offscreen, with invented notes and offline sample rates and prices, into `docs/media/`.

## Architecture

- `Tally/TallyApp.swift` launches `TallyScenes`, which provides the full window, Settings, and app commands. `TallyWorkspace` installs the menu bar item through `TallyQuickPanelController`, which anchors an AppKit `NSPanel` beneath the item and manages focus and dismissal.
- The panel and full window use separate editor hosts backed by the same `NoteLibrary`. Both route edits through `TallyWorkspace` and share each note’s undo manager. `NoteBackupStore` and `NoteBackupController` handle coordinated atomic snapshot writes, retention pruning, daily scheduling, and validated copy-restore (including legacy v1 note files and `Notes` folders). `AppVersion`, `AppUpdateInstaller`, and `AppUpdateController` handle GitHub release checks, SHA-256 and codesign verification, read-only DMG inspection, restorable in-place app replacement, and relaunch. `Tally/Settings/` stores preferences in UserDefaults, defines every theme palette in `ColorTheme.swift`, registers the global shortcut for the full window, and presents Settings tabs and `BackupRestoreSheet`.
- `Tally/Editor/` embeds an AppKit `NSTextView` in SwiftUI. Edits start a 40 ms debounce. Evaluation runs off the main actor, checks cancellation between lines, and publishes the latest revision. Line-local UTF-16 spans map highlighting and results to document positions. `SelectionTotal.swift` and `Tally/App/SelectionTotalReadout.swift` compute and show the footer readout for selected lines, `Tally/App/MarketStatusSummary.swift` and `MarketStatusControl.swift` drive the footer's clock button and popover, and `Tally/App/NoteTemplates.swift` defines the built-in Vietnamese templates and menus.
- References are plain text in the note. When an edit adds or removes lines, `LineReferenceTracker` works out where each referenced line went, and `TallyEditorView` writes the new numbers before the edit reaches the note, or once an input method finishes composing. `DocumentDifference` lets undo and the other window replace only the numbers that changed.
- `TallyEngine/Sources/Core/` defines the UI-free, Sendable contracts. `TallyParser` produces a typed syntax tree and tokens per line. `TallyEvaluator` tracks variables and aggregates for one document pass and returns a `LineResult` for every physical line, including trailing blanks, with the exchange rates that line looked up. `TallyFormatter` converts typed values to localized text. `TallyEngine/Sources/Eval/` also implements settle-up (`Settlement.swift`), amounts in Vietnamese words (`AmountInWords.swift`), and gross/net salary (`SalaryCalculator.swift`).
- The evaluation context injects `TallyUnits`, a currency snapshot, `CalendarDateEvaluator`, a clock, and a zone provider. The evaluator samples the clock once per pass. `TallyEngine/Sources/DateTime/LunarCalendar.swift` and `LunarMonths.swift` implement the 1900–2100 Vietnamese lunar calendar. `CurrencyRateService` and `CoinPriceService` handle networking and cache writes outside the evaluation path. `CoinCatalog` holds the reviewed coin list and each coin's fixed CoinGecko ID. `StockPriceService` does the same for stocks through the `StockQuoteSource` protocol, which `YahooFinance.swift` and `VNDirect.swift` implement. `VietnameseListings.swift` lists the HNX and UPCoM tickers that go to VNDirect. `GoldPriceService` does the same for gold through the `GoldPriceSource` protocol, which `PNJGold.swift` implements. `GoldPriceChecks.swift` decides which prices are usable, and `GoldPhraseParser.swift` reads gold phrases.
- `TallyEngine/Sources/Transfers/` picks the transfers that get a QR code and writes each code's text. `VietnameseBanks.swift` is the bank list, with its date and sources. `Tally/App/TransferCodeSection.swift` draws the codes with Core Image.
- SwiftPM discovers Swift files under `TallyEngine/Sources/` and `Tests/`. Xcode tracks the synchronized `Tally/` folder. Keep filenames unique within each target.

### Parser and evaluator examples

- **Percent ratios.** Parse `5 as a % of 20` as `.percentRatio(part: five, whole: twenty)`. The evaluator divides the part by the whole and returns `Value.percentage(0.25)`, displayed as 25%. A zero denominator produces a line diagnostic pointing to the whole expression.
- **Percent operands.** In `20% of 50` and `50 plus 20%`, both `.percentOf` and `.percentChange` receive a `.percentage` node wrapping the number 20 as their `percent` argument. That node evaluates to `Value.percentage(0.20)`. Use the fraction directly, without dividing by 100 again. The results are 10 and 60 respectively.
- **Current time.** For `time in Tokyo`, start with `.date(.now)` and wrap it in a conversion to `.timeZone("Tokyo")`. For `PST to ICT`, wrap `.date(.now)` in a conversion to `.timeZone("PST")`, then wrap that result in a conversion to `.timeZone("ICT")`. Both conversions preserve the sampled instant.
- **Data units and scales.** In `3 GB to MB`, parse 3 as an unscaled number with unit `GB` and convert the quantity to `.unit("MB")`. Keep the unit symbol intact. In `2M`, the attached `M` scales the number to two million via `.number(2, scale: .million)`.

## License

Tally is released under the [MIT License](LICENSE).
