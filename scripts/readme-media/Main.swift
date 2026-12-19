import AppKit

/// Draws the pictures in the README. Run `scripts/render-readme-media.sh`, which builds this with the
/// app's own sources. Every note here is invented.
@main
@MainActor
enum Main {
    static let scenes: [String: () -> Void] = [
        "hero": hero, "vietnamese": vietnamese, "search": search, "settings": settings,
        "themes": themes, "quick-notepad": quickNotepad, "trip": trip, "reference": reference, "prices": prices,
    ]
    static let output = URL(fileURLWithPath: CommandLine.arguments[2])

    static func main() {
        NSApplication.shared.setActivationPolicy(.prohibited)
        guard let scene = scenes[CommandLine.arguments[1]] else { fatalError("Unknown scene \(CommandLine.arguments[1])") }
        scene()
    }

    // MARK: Stills

    static func hero() {
        let note = """
            # Two nights for three
            nights = 2
            room = 84 USD
            room x nights #an
            Dinner: 72 USD #lan
            Coffee 18.50 USD #an

            #an total
            #lan total
            line8 + line9
            line10 / 3

            15% of 72 USD  // tip
            0.5 BTC to VND
            100 $FPT
            26 km to miles
            """
        for dark in [false, true] {
            let stage = Stage(title: "Weekend trip", text: note, size: NSSize(width: 820, height: 506), dark: dark, samplePrices: true)
            write(shadowed(stage.image()), to: "tally-\(dark ? "dark" : "light").png")
        }
    }

    static func vietnamese() {
        let note = """
            # Kế hoạch tài chính
            vay 500tr lãi 9% 20 năm
            trả góp 24tr 0% 12 tháng
            lãi đơn 100tr 6% 6 tháng

            cafe = 40 x 25500 vnd
            250K + 640K
            chi = 3,2(sieuthi) + 5(xangxe)
            Tạm ứng: 2500000
            Mình gửi bảng tính dự kiến nhé:
            """
        for dark in [false, true] {
            let stage = Stage(title: "Kế hoạch tài chính", text: note, size: NSSize(width: 760, height: 422), dark: dark, resultsWidth: 210)
            write(shadowed(stage.image()), to: "vietnamese-notes-\(dark ? "dark" : "light").png")
        }
    }

    static func search() {
        let budget = """
            # Monthly budget
            Rent: 1200 USD
            Groceries: 360 USD
            Utilities: 115 USD
            Trip fund: 150 USD
            total
            """
        let tripNote = """
            # Trip split
            room = 84 USD
            room x 2 #an
            Dinner: 72 USD #lan
            #an total
            """
        let checklist = """
            # Packing & airport
            Airport taxi: 35 USD
            Coffee: 12 USD
            total
            """
        let extras: [(title: String, text: String)] = [
            ("Trip checklist", checklist),
            ("Weekend trip", tripNote),
        ]
        for dark in [false, true] {
            let stage = Stage(
                title: "Monthly budget", text: budget, size: NSSize(width: 760, height: 440),
                dark: dark, extraNotes: extras
            )
            write(shadowed(stage.imageWithSearchPopover(query: "trip")), to: "search-notepads-\(dark ? "dark" : "light").png")
        }
    }

    static func settings() {
        let backupDate = ISO8601DateFormatter().date(from: "2025-01-01T09:00:00Z")!
        let gap = 18.0
        for dark in [false, true] {
            let general = Stage.settingsImage(tab: .general, dark: dark)
            let backups = Stage.settingsImage(tab: .backups, dark: dark) { workspace in
                workspace.preferences.backupEnabled = true
                workspace.preferences.backupFolderPath = "~/Dropbox/Tally Backups"
                workspace.preferences.backupLastSuccessDate = backupDate
                workspace.preferences.backupLastSuccessCount = 4
            }
            let generalSize = NSSize(width: general.width / 2, height: general.height / 2)
            let backupsSize = NSSize(width: backups.width / 2, height: backups.height / 2)
            let pad = 24.0
            let scale = (820 - 2 * pad - gap) / (generalSize.width + backupsSize.width)
            let leftSize = NSSize(width: generalSize.width * scale, height: generalSize.height * scale)
            let rightSize = NSSize(width: backupsSize.width * scale, height: backupsSize.height * scale)
            let maxHeight = max(leftSize.height, rightSize.height)
            let canvas = NSSize(width: 820, height: maxHeight + 2 * pad)
            write(.draw(canvas) {
                NSGraphicsContext.current!.imageInterpolation = .high
                let shadow = NSShadow()
                shadow.shadowColor = NSColor.black.withAlphaComponent(dark ? 0.45 : 0.25)
                shadow.shadowBlurRadius = 16
                shadow.shadowOffset = NSSize(width: 0, height: -5)
                shadow.set()
                NSImage(cgImage: general, size: generalSize).draw(in: NSRect(
                    x: pad, y: pad + (maxHeight - leftSize.height) + 4, width: leftSize.width, height: leftSize.height
                ))
                NSImage(cgImage: backups, size: backupsSize).draw(in: NSRect(
                    x: pad + leftSize.width + gap, y: pad + (maxHeight - rightSize.height) + 4, width: rightSize.width, height: rightSize.height
                ))
            }, to: "settings-\(dark ? "dark" : "light").png")
        }
    }

    static func themes() {
        let note = "# Dinner\nmeal = 80 USD\n20% of meal\ntotal\nline4 / 4\n20 USD to EUR"
        let size = NSSize(width: 520, height: 422), gap = 14.0
        // 820 points wide, as the README shows it.
        let scale = (820 - 2 * gap) / 3 / size.width
        for dark in [false, true] {
            let windows = ColorTheme.allCases.map {
                Stage(title: $0.title, text: note, size: size, dark: dark, theme: $0, fontSize: 20, resultsWidth: 170).image()
            }
            let tile = NSSize(width: size.width * scale, height: size.height * scale)
            let canvas = NSSize(width: 3 * tile.width + 2 * gap, height: 2 * tile.height + gap)
            write(.draw(canvas) {
                NSGraphicsContext.current!.imageInterpolation = .high
                for (index, window) in windows.enumerated() {
                    let (row, column) = (index / 3, index % 3)
                    let inset = row == 0 ? 0 : (tile.width + gap) / 2
                    NSImage(cgImage: window, size: size).draw(in: NSRect(
                        x: inset + Double(column) * (tile.width + gap), y: row == 0 ? tile.height + gap : 0, width: tile.width, height: tile.height
                    ))
                }
            }, to: "themes-\(dark ? "dark" : "light").png")
        }
    }

    static func quickNotepad() {
        let note = "# Lunch run\n3 x 4.50 USD\n2 x 3.25 USD\ntotal\nline4 + 10%\n\n1920 / 16 * 9  // 16:9"
        for dark in [false, true] {
            let stage = Stage(.quick, title: "Lunch run", text: note, size: NSSize(width: 552, height: 300), dark: dark)
            write(shadowed(stage.image()), to: "quick-notepad-\(dark ? "dark" : "light").png")
        }
    }

    // MARK: Animations

    static let animationSize = NSSize(width: 680, height: 422)

    static func trip() {
        let stage = Stage(title: "Đà Lạt", text: "", size: animationSize, fontSize: 18)
        var film = Film()
        film.add(stage.image(), seconds: 0.4)
        for line in ["# Đi Đà Lạt\n", "Xe khách 640K #an\n", "Phòng: 2 x 450K #lan\n", "Ăn tối 520K #an\n", "Cafe: 135K #lan\n", "\n", "#an total\n", "#lan total"] {
            type(line, on: stage, &film, pause: 0.25)
        }
        film.add(stage.image(), seconds: 2.4)
        write(film, to: "group-trip.gif")
    }

    static func reference() {
        let stage = Stage(title: "Team lunch", text: "# Team lunch\n12 x 9.50 USD\nDelivery: 15 USD\n\n", size: animationSize, fontSize: 18)
        var film = Film()
        var pointer = Pointer(position: NSPoint(x: 330, y: 110))
        film.add(stage.image(pointer: pointer), seconds: 0.5)

        func move(to target: NSPoint, overText: Bool = false) {
            let start = pointer.position
            for step in 1...9 {
                let progress = Double(step) / 9, eased = progress * progress * (3 - 2 * progress)
                pointer.position = NSPoint(x: start.x + (target.x - start.x) * eased, y: start.y + (target.y - start.y) * eased)
                pointer.isOverText = overText && step == 9
                film.add(stage.image(pointer: pointer), seconds: 0.05)
            }
        }
        func click(_ action: () -> Void) {
            film.add(stage.image(pointer: pointer), seconds: 0.2)
            action()
            stage.wait()
            pointer.isClicking = true
            film.add(stage.image(pointer: pointer), seconds: 0.25)
            pointer.isClicking = false
            film.add(stage.image(pointer: pointer), seconds: 0.5)
        }

        move(to: stage.result("114 USD"))
        click { stage.clickResult(at: pointer.position) }
        type(" + 10%\n", on: stage, &film, pause: 0.3, pointer: pointer)
        move(to: stage.result("125.4 USD"))
        click { stage.clickResult(at: pointer.position) }
        type(" / 3", on: stage, &film, pause: 0.6, pointer: pointer)
        move(to: stage.point(after: "12"), overText: true)
        click { stage.caret(after: "12") }
        stage.textView.deleteBackward(nil)
        stage.wait()
        film.add(stage.image(pointer: pointer), seconds: 0.3)
        type("8", on: stage, &film, pause: 0, pointer: pointer)
        film.add(stage.image(pointer: pointer), seconds: 2.4)
        write(film, to: "reuse-result.gif")
    }

    static func prices() {
        let stage = Stage(title: "Savings", text: "", size: animationSize, fontSize: 18, samplePrices: true)
        var film = Film()
        film.add(stage.image(), seconds: 0.4)
        for line in ["BTC to USD", "$FPT", "", "0.5 BTC to VND", "100 $FPT", "10 $AAPL to VND", "total"] {
            type(line, on: stage, &film, pause: 0)
            stage.waitForPriceStatus()
            film.add(stage.image(), seconds: line.isEmpty ? 0.1 : line == "total" ? 2.6 : 0.5)
            if line != "total" { type("\n", on: stage, &film, pause: 0) }
        }
        write(film, to: "coins-and-stocks.gif")
    }

    /// Types one character at a time, and waits for each one's results as a typist would see them.
    private static func type(_ text: String, on stage: Stage, _ film: inout Film, pause: Double, pointer: Pointer? = nil) {
        for character in text {
            if character == "\n" { film.add(stage.image(pointer: pointer), seconds: pause) }
            stage.type(String(character))
            stage.wait(0.08)
            film.add(stage.image(pointer: pointer), seconds: 0.05)
        }
    }

    // MARK: Output

    /// The window server draws a window's shadow, so an offscreen window needs one added.
    private static func shadowed(_ window: CGImage) -> CGImage {
        let size = NSSize(width: window.width / 2, height: window.height / 2)
        return .draw(NSSize(width: size.width + 48, height: size.height + 48)) {
            let shadow = NSShadow()
            shadow.shadowColor = NSColor.black.withAlphaComponent(0.3)
            shadow.shadowBlurRadius = 18
            shadow.shadowOffset = NSSize(width: 0, height: -6)
            shadow.set()
            NSImage(cgImage: window, size: size).draw(in: NSRect(origin: NSPoint(x: 24, y: 28), size: size))
        }
    }

    private static func write(_ image: CGImage, to name: String) {
        save(NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])!, as: name, "\(image.width) × \(image.height)")
    }

    private static func write(_ film: Film, to name: String) {
        save(film.gif(), as: name, String(format: "%.1f s", film.seconds))
    }

    private static func save(_ data: Data, as name: String, _ note: String) {
        do { try data.write(to: output.appending(path: name)) } catch { fatalError("\(error)") }
        print("\(name): \(note), \(data.count / 1000) KB")
    }
}
