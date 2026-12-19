# Tally

Tally is a native macOS calculation notepad. Type one calculation per line on the left. The results on the right update as you edit. Click a result to reuse it on a line below, or Command-click to copy it.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/media/tally-dark.png">
  <img src="docs/media/tally-light.png" width="820" alt="A Tally window with a note about a weekend trip, its lines numbered on the left. Hotel, dinner, and coffee are tagged by who paid, and results beside each line show a total per person, the cost split three ways, a tip, half a bitcoin and 100 FPT shares in dong, and kilometers in miles.">
</picture>

<sub>Sample prices</sub>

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
- **Totals by tag**: add `#an` to any line, then `#an total` adds up those lines.
- **Units and currencies**: `3 GB to MB`, `0 °C to K`, `100 USD to EUR`, with exchange rates cached for offline use.
- **Cryptocurrency prices**: `0.5 BTC to VND`, `BTC to USD`, `1000000 VND to ETH` for about 50 coins.
- **Stock prices**: `$FPT`, `100 $FPT`, `10 $AAPL to VND` for Vietnamese and US tickers.
- **Dates and time zones**: `time in Tokyo`, `PST to ICT`, `today + 3 weeks`.
- **Notes in your own language**: decimal commas, `x` for multiply, `K`/`M` and Vietnamese amount shorthand (`1tr2`, `2 triệu rưỡi`, `1 tỷ 2`, `18 củ`, `500 cành`), labels, Vietnamese loans, savings, and compound interest (`vay 500tr lãi 9% 20 năm`, `tổng lãi vay`, `gửi 200tr 6% 3 năm`, `lãi kép`, `góp 5tr/tháng 8% 10 năm`, `lãi đơn`). Mix calculations with prose in the same note. See [Vietnamese note conventions](docs/vietnamese-notes.md).
- **Light, dark, or system appearance** with five color themes, and a draggable divider between calculations and results.
- **Menu bar quick notepad** and an optional global shortcut for the full window.
- **Several notepads**: autosaved locally as JSON, with search across all notepad titles and lines (**⇧⌘F**), plus optional daily backups to a folder you choose (such as iCloud Drive or Dropbox) and safe copy-restore.
- **Copy and export with results**: copy or save the whole notepad as plain text (**⇧⌘C** / **⇧⌘E**) or Markdown (**⌥⇧⌘C** / **⌥⇧⌘E**), or render the notepad or selected lines as a 2× PNG image.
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

## Split costs with tags

<img src="docs/media/group-trip.gif" width="680" alt="Animation: typing a Vietnamese note about a trip to Đà Lạt. Bus, room, dinner, and coffee are tagged #an or #lan, and the lines #an total and #lan total show 1.160.000 and 1.035.000.">

```text
Ăn tối 300K #an
Taxi 120K #minh
Cafe: 80K #an
#an total          // 380.000
each = #an total / 2
```

A tag is `#` and a letter, then letters, digits, `_`, or `-`. Put one or more after a line's content; each counts the whole line and none changes the line's own result. Case doesn't matter, but accents do: `#an` and `#ăn` are different tags. A tagged line can have plain words before one amount, with no colon. When it isn't clear which number is the amount, as in `Phòng 2 300K #an`, the line stays empty.

`#an total`, `#an sum`, and `#an avg`, or `total #an` and so on, use every tagged line above them in the whole note, not just the section. They skip other totals and lines without a result, and a plain `total` doesn't count them again. Lines that start with `#` are still headings (`# Dinner`, `#Dinner`) unless they calculate a tag total.

## Write notes in your own language

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/media/vietnamese-notes-dark.png">
  <img src="docs/media/vietnamese-notes-light.png" width="760" alt="A Vietnamese financial plan with seven loan, interest, and savings examples, followed by 1tr2 / 5 - 10% (216.000), 2 triệu rưỡi + 300K (2.800.000), 18 củ + 2 củ - 4 củ rưỡi (15.500.000), 1 tỷ 2 * 30% (360.000.000), and Tạm ứng: 150tr (150.000.000).">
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
Mình gửi bạn chi tiết bảng tổng hợp nhé:
```

In ordinary expressions, Vietnamese amount scales work glued or spaced, accented or unaccented: `nghìn`/`ngàn`/`cành` (×1.000), `tr`/`triệu`/`củ` (×1.000.000), and `tỷ`/`tỉ` (×1.000.000.000), along with trailing-digit shorthand (`1tr2`, `1tr25`, `1tr250`, `1 tỷ 2`, `2 tỷ 35`), `rưỡi` (`2 triệu rưỡi`, `1 tỷ rưỡi`), and decreasing additive forms (`1 tỷ 200 triệu`, `2tr 500K`). Like `K` and `M`, they are unitless scales in ordinary calculations and attach any explicit currency (`2tr vnd`, `1tr2 USD`). A labelled calculation such as `Tạm ứng: 150tr` now returns `150.000.000` and contributes to section totals. Ordinary Vietnamese phrases where a noun follows (`2 củ cà rốt 15K #an`, `3 cành hoa 50K`, `mua 2 củ khoai`, `1 triệu người`, `hơn 2 tỷ dân`), sentences, headings, and labelled lines that don't calculate stay plain text with no result and no error.

For explicit Vietnamese finance phrases (`vay`, `trả góp`, `tổng lãi vay`/`tổng trả vay`, `lãi đơn`, `lãi kép`, `gửi`/`gửi tiết kiệm`/`tiết kiệm`, and monthly saving `góp`/`tiết kiệm` with `/tháng` or `mỗi tháng`), those Vietnamese amount scales default to VND (while explicit currencies such as `USD` or `EUR` are preserved). Loans assume a fixed annual nominal rate, equal end-of-month payments over a whole number of months, zero remaining balance, and no fees (`P·i / (1 − (1 + i)⁻ⁿ)`, or `P / n` at `0%`), with `tổng lãi vay` and `tổng trả vay` derived from that payment at full precision. `lãi đơn` returns `P·r·n / 12`. Savings (`gửi`, `tiết kiệm`) and `lãi kép` compound annually with simple interest for remaining months (or every `N` months with `kỳ hạn N tháng` when `N` divides the term). Regular monthly saving compounds end-of-month deposits monthly (`PMT·((1 + i)ⁿ − 1) / i`, or `PMT·n` at `0%`). Results keep full unrounded precision for `lineN`, `prev`, totals, currency conversions, and export. See [docs/vietnamese-notes.md](docs/vietnamese-notes.md) for all supported variations and limits.

Dong amounts show with `₫` (`1.020.000 ₫`); type `vnd`, `VND`, or `₫` (`50.000₫`, `₫50.000`). Other currencies show their ISO code. `K`, `k`, and `M` after a number mean thousand and million, glued or spaced (`640K`, `640 K`, `2 M`); write Kelvin as `300 kelvin`, `300 °K`, or convert `to K`. A line with an `=` that isn't a `name = value` assignment, such as `3 + 4 = 7`, is note text: Tally doesn't check it and never marks it as an error.

Long lines wrap in the editor, and each result stays beside the first line of its calculation. A thin scroll bar appears while you scroll and hides when idle, even if macOS always shows scroll bars.

## Convert cryptocurrencies

<img src="docs/media/coins-and-stocks.gif" width="680" alt="Animation: typing BTC to USD and $FPT shows the price of one coin and one share. Then 0.5 BTC to VND, 100 $FPT, and 10 $AAPL to VND each show an amount in dong, and total adds them up.">

<sub>Sample prices</sub>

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

## Calculate from the menu bar

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/media/quick-notepad-dark.png">
  <img src="docs/media/quick-notepad-light.png" width="600" alt="The quick notepad, a small panel with a lunch order, its total, and the total plus 10%. Buttons at the top switch notes and open the full window.">
</picture>

Click Tally’s circled **=** icon once in the macOS menu bar. The quick notepad opens beneath it with the editor focused, so you can type immediately. Press **Escape**, click outside the panel, or click the icon again to dismiss it.

The panel and full window share the selected notepad, autosave, and settings. Each notepad has its own undo history. You can type in the panel and undo that edit in the full window with **⌘Z**.

- Click the notepad title to switch notes or choose **New Notepad**. The list uses the same most-recent-first order as the full window and **⌘1**–**⌘9**.
- Click the diagonal arrows (**Open Full Window**) to continue in the full window.
- Click **…** (**More Actions**) to search all notepads, copy or export the current notepad with results, insert the default currency, check for updates, open **Settings…**, or quit Tally.

## Manage notepads and settings

- The full window's toolbar shows the current notepad's title, followed by **Search All Notepads**, **Copy or Export**, an update indicator when a newer release is available, and **Settings**. Click the notepad title to open the notes list as a dropdown, most recently edited first, with a checkmark on the current notepad. Choose a title to switch notes, **New Notepad** (or press **⌘N**) to create one, or **Rename…** (also on Control-click of a title) to change its name. With eight or more notepads, a search field at the top filters the list; press **Return** to open the first match.
- To delete a notepad, hover over its row in the dropdown and click the trash button, Control-click the title and choose **Delete…**, choose **Delete “<title>”…** at the bottom of the dropdown, or choose **Notepads → Delete “<title>”…** in the menu bar. Tally asks before deleting and then moves the note's file to the macOS Trash, so you can recover it from there. Deleting the current notepad opens the next most recently edited one. Deleting the last notepad leaves a fresh empty **Untitled** notepad. The quick notepad stops listing a deleted note right away. Delete has no keyboard shortcut because **⌘⌫** deletes to the start of the line while you type.
- Press **⌘1** through **⌘9** to open the first nine notepads in the dropdown's order, most recently edited first. The **Notepads** menu in the menu bar lists them with their shortcuts and checks the current one, and the dropdown shows each row's shortcut on hover. In the quick notepad these shortcuts switch notes in place; elsewhere they bring up the full window. They don't fire while **Settings → General** records a shortcut, and they don't affect typing.
- Tally saves each edit and rename atomically to a JSON file in `~/Library/Application Support/Tally/Notes/`. It restores your last selection on launch. If a write fails, choose **Retry Save**. **Quit Tally** retries pending saves and keeps the app open if changes remain unsaved.
- Drag the divider between your calculations and their results to resize both sides, and double-click it to restore the default width. Tally remembers one width for the full window and another for the quick notepad, across all notes. Results too long for a narrow column are shortened, but **⌘-click** still copies the full value.

### Search all notepads

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/media/search-notepads-dark.png">
  <img src="docs/media/search-notepads-light.png" width="760" alt="A Tally window with the cross-notepad search popover open beneath the magnifying glass button, showing three matches for 'trip' across Weekend trip (Line 1), Trip checklist (Title), and Monthly budget (Line 5).">
</picture>

Click the magnifying glass in the toolbar, choose **Notepads → Search All Notepads…**, or press **⇧⌘F** to search titles and content across all notepads (including committed edits from the quick notepad). Search is literal and case-insensitive, treats Vietnamese diacritics as distinct, and matches canonically equivalent Unicode spellings. Body matches show the notepad title, 1-based line number, and a short preview; use **↑**/**↓** and **Return** (or click) to open that notepad in the full window and jump straight to the matched line, or press **Escape** to close. Title-only matches open the notepad at the start. If a note changed or was deleted before you open a result, Tally refreshes the results instead of jumping to stale text.

### Copy and export with results

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/media/copy-as-image-dark.png">
  <img src="docs/media/copy-as-image-light.png" width="600" alt="A 2× PNG card rendered by Tally's Copy as Image for the Weekend trip note, showing the title header, line numbers, syntax-highlighted cost-split lines with tags and line references, and aligned results on the right.">
</picture>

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

### Settings and backups

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/media/settings-dark.png">
  <img src="docs/media/settings-light.png" width="820" alt="All four tabs of Tally's Settings window in a 2×2 grid: General (Appearance, Color Theme, and Shortcut), Editor (Editor font and size, and Results number format, decimal places, and default currency), Backups (daily backup toggle, folder, Backup Now, Restore, and last backup status), and Updates (automatic check toggle, current version, Check Now, and up-to-date status).">
</picture>

- **Settings → General** controls **Appearance** (**System**, **Light**, or **Dark**, applied immediately across all windows), **Color Theme** (**Default**, **Ocean**, **Forest**, **Amber**, and **Violet**, each with light and dark variants), and the **Shortcut** group: click **Record…** beside **Show or Hide Full Window** and press a letter, number, symbol, Space, or arrow with at least two of Control, Option, Shift, and Command to toggle the full window. Escape cancels recording, **Clear** disables the shortcut, and macOS reports conflicts.<br>
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/media/themes-dark.png">
    <img src="docs/media/themes-light.png" width="820" alt="The same note in five windows, one for each color theme: Default, Ocean, Forest, Amber, and Violet.">
  </picture>
- **Settings → Editor** controls the **Editor** font and size and **Results** number format, maximum decimal places, and default currency (**Edit → Insert Default Currency** inserts the literal currency code at the caret or replaces the selection without changing existing calculations).
- **Settings → Backups** offers opt-in snapshots of all notepads to any folder you choose outside Tally's Notes folder, such as a folder in iCloud Drive or Dropbox. When enabled, Tally creates one completed JSON snapshot per day while running (including on launch after a missed day and after wake), keeps the 10 most recent Tally-owned snapshots, and never deletes other files in that folder. Click **Backup Now** to create a snapshot immediately; Settings shows the last successful backup or the latest error while preserving earlier good backups. To recover notes, open **Settings → Backups → Restore…** or **Notepads → Restore from Backup…**, pick a snapshot from the backup folder (or choose any snapshot file, legacy Tally note JSON file, or legacy `Notes` folder), and confirm **Restore Copies**. Tally validates the backup first and restores every notepad as a new copy (`<title> (Restored)`) without overwriting current notepads.
- **Settings → Updates** controls automatic update checks, shows the current version and last check time, and lets you check for or install updates (see [Updates](#updates) below).

### Updates

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/media/update-available-dark.png">
  <img src="docs/media/update-available-light.png" width="760" alt="A Tally window with the accented outline arrow update indicator in the toolbar and its popover open beneath it, showing a sample newer version (Tally 1.5.0 is available, You have 1.4.1, What's New) with Skip This Version and Update Now buttons.">
</picture>

Tally checks GitHub Releases for a newer stable version at launch and at most once every 24 hours while running. You can turn this off in **Settings → Updates** (**Automatically check for updates**, on by default), see the current version and last check time, or check on demand with **Check Now**, **Tally → Check for Updates…**, or **… → Check for Updates…** in the quick notepad. Installing is never automatic.

- When a newer release is out, Tally shows it quietly in **Settings → Updates**, in the quick notepad's **…** menu, and with an accented outline arrow button in the window toolbar (never a modal on launch). Choose **Update Now**, open **What’s New** for the release page, or choose **Skip This Version** (a skipped version stays hidden on automatic checks until a newer release ships, and still appears if you check manually).
- **Update Now** downloads `Tally-<version>.dmg` and its `.sha256` file from GitHub, checks the SHA-256 hash, mounts the DMG read-only, verifies the bundle identifier (`io.github.minhtu2501.tally`), version, and `codesign --verify --deep --strict`, swaps Tally in place while keeping your old copy until the replacement succeeds, unmounts and cleans up temporary files, and relaunches. Your notepads and settings are untouched.
- If Tally can't replace itself in place (for example, if its folder isn't writable, macOS translocated the app, or you opened it directly from a DMG), Tally explains why and offers **Open Download Page** instead. It never asks for an administrator password.
- Checks send a plain `GET` to `github.com/minhtu2501/tally/releases/latest` and read the redirect to identify the latest release. Tally sends a generic `User-Agent` without cookies or identifiers. Failed automatic checks stay silent. A manual check shows the result, including when Tally is up to date or the check failed.

## Currency rates offline

Tally loads a local snapshot before requesting the latest USD table from the public currency-api feed. It refreshes at startup. While it runs, it checks every hour, after the Mac wakes, and when activated, and downloads again when the table is not dated today (UTC) or is more than 12 hours old. If the first source still has an older day, Tally also asks the second and keeps the newer table. Click the rate status at the bottom of the window to inspect the date or choose **Refresh Rates**.

A failed refresh leaves the last available table in use. Tally stores downloaded rates in `~/Library/Application Support/Tally/exchange-rates.json` and marks a table stale after more than two UTC calendar days. The status describes the table as a whole. Individual pairs missing from it can use rounded bundled rates dated **January 1, 2025**, even when the status shows a recent refresh.

### Coin prices

Coin prices come from two places. The daily currency-api table above includes most of the listed coins and is stored for offline use. While the open note uses a coin, Tally also asks [CoinGecko](https://www.coingecko.com) for fresher prices. The newer price wins for each coin. HYPE, TON, TAO, ENA, ONDO, WLD, BGB, and RENDER have prices from CoinGecko only.

Tally checks for new coin prices when you edit or open a note, switch to Tally, or choose **Refresh Rates**. It sends at most one request every five minutes, only while Tally is in use, and waits longer after an error or when CoinGecko limits requests. Only the time of the next allowed request is stored, in `~/Library/Application Support/Tally/coin-requests.json`, so reopening Tally doesn't send extra requests.

CoinGecko prices are kept in memory only, for at most 24 hours. Offline, and until the next request after you reopen Tally, coins use the daily table. The eight coins that only CoinGecko has stay blank then, and resting the pointer on the empty result says why.

The status at the bottom of the window shows the time of the oldest coin price in the note and marks it stale after an hour. No coin prices are bundled with the app, so a coin without a known price leaves its result blank.

### Stock prices

Tally looks up the tickers in the open note about a second after you stop typing, and again when you edit or open a note, switch to Tally, or choose **Refresh Rates**. It asks for each ticker at most once every five minutes, only while Tally is in use. It checks an unknown ticker again after a day. After an error or a refusal by Yahoo or VNDirect, it stops asking that service for at least ten minutes and keeps using the other. Prices are stored in `~/Library/Application Support/Tally/stock-prices.json` for offline use. The status at the bottom of the window shows when the oldest one was fetched and from where, and marks it stale after an hour.

### Bundled currency rates

The bundled table covers USD, VND, EUR, GBP, JPY, CAD, and AUD. Both currencies must appear together in a single table. A pair missing from both tables leaves its result blank. The currency picker lists ISO codes beyond this offline set.

## Data sources and privacy

Your notes stay on this Mac. Tally contacts these services:

| Address | When | What it receives |
| --- | --- | --- |
| `cdn.jsdelivr.net`, and `latest.currency-api.pages.dev` if that fails or is a day behind | At launch, then at most once an hour until today's table is out, and every 12 hours after that | A request for the whole USD table |
| `api.coingecko.com` | While the open note uses a coin | The full list of coins above, whichever one you use |
| `query1.finance.yahoo.com` | While the open note uses a HOSE or US ticker, or one Tally doesn't know, typed with `$` | Those tickers, one request each |
| `api-finfo.vndirect.com.vn` | While the open note uses a ticker on the HNX and UPCoM list, typed with `$` | Those tickers, one request each |
| `github.com` (and GitHub release downloads when you click **Update Now**) | At launch and at most once every 24 hours while running when **Automatically check for updates** is on, or when you check manually | A plain `GET` to `/minhtu2501/tally/releases/latest` to read its redirect. **Update Now** requests the release DMG and `.sha256`. |

No request contains amounts, an identifier, or any note text other than those tickers. Tally sends no cookies and replaces the default User-Agent, which would name your macOS version, with a generic one. As with any request, the server sees your IP address.

- **CoinGecko.** Coin prices are powered by [CoinGecko](https://www.coingecko.com). The CoinGecko API and its data are the property of CoinGecko, and its [API terms](https://www.coingecko.com/en/api_terms) apply to them.
- **Yahoo Finance and VNDirect.** Stock prices come from unofficial services that neither company supports for this use.
- **No warranty.** Prices and rates are provided as they are, without warranty of any kind. They can be wrong, late, or missing, and they are not investment advice. CoinGecko, Yahoo, and VNDirect don't endorse Tally, and none of them is liable for it or for anything you do with these prices.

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

The `TallyEditorTests` bundle compiles the editor sources, `NoteLibrary`, cross-notepad search, plain-text/Markdown/PNG export, notepad rename, backup storage/scheduling, in-app update logic, Settings, and `TallyWorkspace` directly. It checks wrapping, result alignment, references and undo across both windows, autosave, note deletion and renaming, the ⌘1–⌘9 order, cross-notepad Unicode/Vietnamese search and navigation, plain-text, Markdown, and PNG image export, backup scheduling, retention, failure preservation, and recovery, and update checking, DMG verification, and rollback without launching Tally or touching its data. Deletion, backup, and update tests use temporary folders instead of the real Trash, user backup folders, or `/Applications/Tally.app`.

To build a release DMG like the one on the Releases page (universal arm64 + x86_64, ad-hoc signed), run:

```sh
scripts/package-release.sh /path/to/output
```

It builds with `xcodebuild` into a temporary folder, signs with `codesign -s -`, creates `Tally-<version>.dmg` with `hdiutil`, and prints its SHA-256. The version comes from `MARKETING_VERSION` in the Xcode project.

To redraw the pictures in this README after changing the interface, run `scripts/render-readme-media.sh`. It draws the app's own views offscreen, with invented notes and either the bundled currency rates or fixed sample prices, into `docs/media/`.

## Architecture

- `Tally/TallyApp.swift` launches `TallyScenes`, which provides the full window, Settings, and app commands. `TallyWorkspace` installs the menu bar item through `TallyQuickPanelController`, which anchors an AppKit `NSPanel` beneath the item and manages focus and dismissal.
- The panel and full window use separate editor hosts backed by the same `NoteLibrary`. Both route edits through `TallyWorkspace` and share each note’s undo manager. `NoteBackupStore` and `NoteBackupController` handle coordinated atomic snapshot writes, retention pruning, daily scheduling, and validated copy-restore (including legacy v1 note files and `Notes` folders). `AppVersion`, `AppUpdateInstaller`, and `AppUpdateController` handle GitHub release checks, SHA-256 and codesign verification, read-only DMG inspection, restorable in-place app replacement, and relaunch. `Tally/Settings/` stores preferences in UserDefaults, defines every theme palette in `ColorTheme.swift`, registers the global shortcut for the full window, and presents Settings tabs and `BackupRestoreSheet`.
- `Tally/Editor/` embeds an AppKit `NSTextView` in SwiftUI. Edits start a 40 ms debounce. Evaluation runs off the main actor, checks cancellation between lines, and publishes the latest revision. Line-local UTF-16 spans map highlighting and results to document positions.
- References are plain text in the note. When an edit adds or removes lines, `LineReferenceTracker` works out where each referenced line went, and `TallyEditorView` writes the new numbers before the edit reaches the note, or once an input method finishes composing. `DocumentDifference` lets undo and the other window replace only the numbers that changed.
- `TallyEngine/Sources/Core/` defines the UI-free, Sendable contracts. `TallyParser` produces a typed syntax tree and tokens per line. `TallyEvaluator` tracks variables and aggregates for one document pass and returns a `LineResult` for every physical line, including trailing blanks. `TallyFormatter` converts typed values to localized text.
- The evaluation context injects `TallyUnits`, a currency snapshot, `CalendarDateEvaluator`, a clock, and a zone provider. The evaluator samples the clock once per pass. `CurrencyRateService` and `CoinPriceService` handle networking and cache writes outside the evaluation path. `CoinCatalog` holds the reviewed coin list and each coin's fixed CoinGecko ID. `StockPriceService` does the same for stocks through the `StockQuoteSource` protocol, which `YahooFinance.swift` and `VNDirect.swift` implement. `VietnameseListings.swift` lists the HNX and UPCoM tickers that go to VNDirect.
- SwiftPM discovers Swift files under `TallyEngine/Sources/` and `Tests/`. Xcode tracks the synchronized `Tally/` folder. Keep filenames unique within each target.

### Parser and evaluator examples

- **Percent ratios.** Parse `5 as a % of 20` as `.percentRatio(part: five, whole: twenty)`. The evaluator divides the part by the whole and returns `Value.percentage(0.25)`, displayed as 25%. A zero denominator produces a line diagnostic pointing to the whole expression.
- **Percent operands.** In `20% of 50` and `50 plus 20%`, both `.percentOf` and `.percentChange` receive a `.percentage` node wrapping the number 20 as their `percent` argument. That node evaluates to `Value.percentage(0.20)`. Use the fraction directly, without dividing by 100 again. The results are 10 and 60 respectively.
- **Current time.** For `time in Tokyo`, start with `.date(.now)` and wrap it in a conversion to `.timeZone("Tokyo")`. For `PST to ICT`, wrap `.date(.now)` in a conversion to `.timeZone("PST")`, then wrap that result in a conversion to `.timeZone("ICT")`. Both conversions preserve the sampled instant.
- **Data units and scales.** In `3 GB to MB`, parse 3 as an unscaled number with unit `GB` and convert the quantity to `.unit("MB")`. Keep the unit symbol intact. In `2M`, the attached `M` scales the number to two million via `.number(2, scale: .million)`.

## License

Tally is released under the [MIT License](LICENSE).
