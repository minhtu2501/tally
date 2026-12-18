# Tally

Tally is a native macOS calculation notepad. Type one calculation per line on the left. The results on the right update as you edit. Click a result to copy its formatted value.

<!-- Screenshot placeholder: add docs/screenshot.png (taken with a fictional note, no personal data) and show it here with ![Tally](docs/screenshot.png). -->

## Features

- **Notepad-style math**: variables (`rent = 1200`), `prev`, `sum` / `total` / `avg` per section, percentages (`20% of 50`, `5 as a % of 20`), and comments.
- **Units and currencies**: `3 GB to MB`, `0 °C to K`, `100 USD to EUR`, with exchange rates cached for offline use.
- **Dates and time zones**: `time in Tokyo`, `PST to ICT`, `today + 3 weeks`.
- **Notes in your own language**: decimal commas, `x` for multiply, `K`/`M` scales, labels, and plain sentences never show errors. See [docs/vietnamese-notes.md](docs/vietnamese-notes.md).
- **Light, dark, or system appearance** with five color themes, and a draggable divider between calculations and results.
- **Menu bar quick notepad** and an optional global shortcut for the full window.
- **Several notepads**, autosaved locally as JSON. No account, no analytics, no API keys.

## Install

Requires **macOS 14 Sonoma or later** on Apple silicon or Intel.

Paste this line into Terminal:

```sh
curl -fsSL https://raw.githubusercontent.com/minhtu2501/tally/main/install.sh | bash
```

It downloads the latest release, checks its SHA-256, puts Tally in your Applications folder, and opens it. You can [read the script](install.sh) first.

### Install from the DMG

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
time in Tokyo
```

The first section adds the meal and tip to get 96. `prev` uses the last successful result, so the split is 24. A blank line starts a new section for `sum`, `total`, and `avg`. These commands include assignments and expressions and skip earlier aggregate results. Variables and `prev` carry across sections. Headers, comment-only lines, and invalid expressions leave the result cell empty.

## Write notes in your own language

Tally reads numbers the way your Mac writes them. With the Number Format setting on **System**, a Vietnamese or German Region reads `4,8` as 4.8 and `280.000` as 280000. An English Region keeps `1,234.5`. Results use the same separators. They show at most two decimals for money and other numbers, or three significant digits below one, within **Maximum Decimal Places**.

```text
cafe = 40 x 25500 vnd                // x multiplies; shows 1.020.000 ₫
250K + 640K                          // K, k and M scale a number: 890.000
Tiền điện: 350K + 150K = 500K        // a written-out "a + b = c" is note text
chi = 3,2(sieuthi) + 5(xangxe)       // words in parentheses after a value are labels
Tạm ứng: 2500000                     // text before the first ":" is a label
Mình gửi bạn chi tiết bảng tổng hợp nhé:
```

Sentences, headings, and labelled lines that don't calculate, such as `Tạm ứng: 150tr`, show no result and no error. Dong amounts show with `₫` (`1.020.000 ₫`); type `vnd`, `VND`, or `₫` (`50.000₫`, `₫50.000`). Other currencies show their ISO code. `K`, `k`, and `M` after a number mean thousand and million, glued or spaced (`640K`, `640 K`, `2 M`); write Kelvin as `300 kelvin`, `300 °K`, or convert `to K`. A line with an `=` that isn't a `name = value` assignment, such as `3 + 4 = 7`, is note text: Tally doesn't check it and never marks it as an error. Long lines wrap in the editor, and each result stays beside the first line of its calculation. A thin scroll bar appears while you scroll and hides when idle, even if macOS always shows scroll bars.

## Calculate from the menu bar

Click Tally’s circled **=** icon once in the macOS menu bar. The quick notepad opens beneath it with the editor focused, so you can type immediately. Press **Escape**, click outside the panel, or click the icon again to dismiss it.

The panel and full window share the selected notepad, autosave, and settings. Each notepad has its own undo history. You can type in the panel and undo that edit in the full window with **⌘Z**.

- Click the notepad title to switch notes or choose **New Notepad**. The list uses the same most-recent-first order as the full window and **⌘1**–**⌘9**.
- Click the diagonal arrows (**Open Full Window**) to continue in the full window.
- Click **…** (**More Actions**) to insert the default currency, open **Settings…**, or quit Tally.

## Manage notepads and settings

- The full window's toolbar shows the current notepad's title next to **Settings**. Click it to open the notes list as a dropdown, most recently edited first, with a checkmark on the current notepad. Choose a title to switch notes, **New Notepad** (or press **⌘N**) to create one, or **Rename…** (also on Control-click of a title, and the pencil beside the heading) to change its name. With eight or more notepads, a search field at the top filters the list; press **Return** to open the first match.
- To delete a notepad, hover over its row in the dropdown and click the trash button, Control-click the title and choose **Delete…**, choose **Delete “<title>”…** at the bottom of the dropdown, or choose **Notepads → Delete “<title>”…** in the menu bar. Tally asks before deleting and then moves the note's file to the macOS Trash, so you can recover it from there. Deleting the current notepad opens the next most recently edited one. Deleting the last notepad leaves a fresh empty **Untitled** notepad. The quick notepad stops listing a deleted note right away. Delete has no keyboard shortcut because **⌘⌫** deletes to the start of the line while you type.
- Press **⌘1** through **⌘9** to open the first nine notepads in the dropdown's order, most recently edited first. The **Notepads** menu in the menu bar lists them with their shortcuts and checks the current one, and the dropdown shows each row's shortcut on hover. In the quick notepad these shortcuts switch notes in place; elsewhere they bring up the full window. They don't fire while **Settings** records a shortcut, and they don't affect typing.
- Tally saves each edit and rename atomically to a JSON file in `~/Library/Application Support/Tally/Notes/`. It restores your last selection on launch. If a write fails, choose **Retry Save**. **Quit Tally** retries pending saves and keeps the app open if changes remain unsaved.
- In **Settings → Shortcut → Show or Hide Full Window**, click **Record…** and press a letter, number, symbol, Space, or arrow with at least two of Control, Option, Shift, and Command. This global shortcut toggles the full window. Escape cancels recording. **Clear** disables the shortcut. Choose another combination if macOS reports a conflict.
- Drag the divider between your calculations and their results to resize both sides, and double-click it to restore the default width. Tally remembers one width for the full window and another for the quick notepad, across all notes. Results too long for a narrow column are shortened, but clicking one still copies the full value.
- **Settings → General → Appearance** switches every Tally window between **System** (the default, which follows macOS as it changes), **Light**, and **Dark**. The change applies immediately and stays after you quit.
- **Settings → General → Color Theme** offers **Default** (the macOS colors), **Ocean**, **Forest**, **Amber**, and **Violet**. Every theme has a light and a dark variant, so it works with any Appearance.
- **Settings** also controls the editor font and size, number format, maximum decimal places, and default currency. **Edit → Insert Default Currency** inserts the literal currency code (initially `USD`) at the caret or replaces the selection. Include spaces and a destination yourself, as in `100 USD to EUR`. Changing the default leaves existing calculations intact.

## Currency rates offline

Tally loads a local snapshot before requesting the latest USD table from the public currency-api feed. It tries a refresh at startup and again when activated more than 12 hours after the last attempt. Click the rate status at the bottom of the window to inspect the date or choose **Refresh Rates**.

A failed refresh leaves the last available table in use. Tally stores downloaded rates in `~/Library/Application Support/Tally/exchange-rates.json` and marks a table stale after more than two UTC calendar days. The status describes the table as a whole. Individual pairs missing from it can use rounded bundled rates dated **January 1, 2025**, even when the status shows a recent refresh.

The bundled table covers USD, VND, EUR, GBP, JPY, CAD, and AUD. Both currencies must appear together in a single table. A pair missing from both tables leaves its result blank. The currency picker lists ISO codes beyond this offline set.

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

The `TallyEditorTests` bundle compiles the editor sources and `NoteLibrary` directly. It checks wrapping, result alignment, autosave, note deletion, and the ⌘1–⌘9 order without launching Tally or touching its data. Deletion tests move files to a temporary folder instead of the real Trash.

To build a release DMG like the one on the Releases page (universal arm64 + x86_64, ad-hoc signed), run:

```sh
scripts/package-release.sh /path/to/output
```

It builds with `xcodebuild` into a temporary folder, signs with `codesign -s -`, creates `Tally-<version>.dmg` with `hdiutil`, and prints its SHA-256. The version comes from `MARKETING_VERSION` in the Xcode project.

## Architecture

- `Tally/TallyApp.swift` launches `TallyScenes`, which provides the full window, Settings, and app commands. `TallyWorkspace` installs the menu bar item through `TallyQuickPanelController`, which anchors an AppKit `NSPanel` beneath the item and manages focus and dismissal.
- The panel and full window use separate editor hosts backed by the same `NoteLibrary`. Both route edits through `TallyWorkspace` and share each note’s undo manager. `Tally/Settings/` stores preferences in UserDefaults, defines every theme palette in `ColorTheme.swift`, and registers the global shortcut for the full window.
- `Tally/Editor/` embeds an AppKit `NSTextView` in SwiftUI. Edits start a 40 ms debounce. Evaluation runs off the main actor, checks cancellation between lines, and publishes the latest revision. Line-local UTF-16 spans map highlighting and results to document positions.
- `TallyEngine/Sources/Core/` defines the UI-free, Sendable contracts. `TallyParser` produces a typed syntax tree and tokens per line. `TallyEvaluator` tracks variables and aggregates for one document pass and returns a `LineResult` for every physical line, including trailing blanks. `TallyFormatter` converts typed values to localized text.
- The evaluation context injects `TallyUnits`, a currency snapshot, `CalendarDateEvaluator`, a clock, and a zone provider. The evaluator samples the clock once per pass. `CurrencyRateService` handles networking and cache writes outside the evaluation path.
- SwiftPM discovers Swift files under `TallyEngine/Sources/` and `Tests/`. Xcode tracks the synchronized `Tally/` folder. Keep filenames unique within each target.

### Parser and evaluator examples

- **Percent ratios.** Parse `5 as a % of 20` as `.percentRatio(part: five, whole: twenty)`. The evaluator divides the part by the whole and returns `Value.percentage(0.25)`, displayed as 25%. A zero denominator produces a line diagnostic pointing to the whole expression.
- **Percent operands.** In `20% of 50` and `50 plus 20%`, both `.percentOf` and `.percentChange` receive a `.percentage` node wrapping the number 20 as their `percent` argument. That node evaluates to `Value.percentage(0.20)`. Use the fraction directly, without dividing by 100 again. The results are 10 and 60 respectively.
- **Current time.** For `time in Tokyo`, start with `.date(.now)` and wrap it in a conversion to `.timeZone("Tokyo")`. For `PST to ICT`, wrap `.date(.now)` in a conversion to `.timeZone("PST")`, then wrap that result in a conversion to `.timeZone("ICT")`. Both conversions preserve the sampled instant.
- **Data units and scales.** In `3 GB to MB`, parse 3 as an unscaled number with unit `GB` and convert the quantity to `.unit("MB")`. Keep the unit symbol intact. In `2M`, the attached `M` scales the number to two million via `.number(2, scale: .million)`.

## License

Tally is released under the [MIT License](LICENSE).
