import AppKit
import CoreImage
import CoreImage.CIFilterBuiltins
import TallyEngine

/// The transfer QR codes in a note image, one per payer, and the account they pay into.
struct NoteImageTransfers: Equatable, Sendable {
    let account: TransferAccount
    let codes: [TransferCode]

    /// `Copied image` + this, so the user knows the image has their account number in it.
    var statusSuffix: String { codes.count == 1 ? " with 1 transfer QR code" : " with \(codes.count) transfer QR codes" }
}

/// Lays out and draws the codes below the note's text: rows of equal tiles, centered as a group.
@MainActor
struct TransferCodeSection {
    private static let horizontalPadding: CGFloat = 14
    private static let verticalPadding: CGFloat = 18
    private static let columnGap: CGFloat = 12
    private static let rowGap: CGFloat = 18
    private static let captionGap: CGFloat = 8
    /// Points per module. At the image's 2× scale this is 6 pixels, and still 3 after a chat app halves it.
    private static let moduleSize: CGFloat = 3
    /// White modules around a code, as the QR standard asks.
    private static let quietZone = 4

    private static let context = CIContext(options: [.useSoftwareRenderer: true])

    private struct Tile {
        /// Nil when Core Image made no code; `codeImages()` then fails the export.
        let code: CIImage?
        let caption: NSAttributedString
    }

    let height: CGFloat
    private let tiles: [Tile]
    private let tileWidth: CGFloat
    private let captionHeight: CGFloat
    private let columns: Int
    private let border: NSColor

    /// Works out the layout only, so an image that would be too tall is refused before any code is drawn.
    init(_ transfers: NoteImageTransfers, width: CGFloat, palette: ThemePalette) {
        let tiles = transfers.codes.map { code in
            Tile(code: Self.modules(for: code.payload), caption: Self.caption(for: code, account: transfers.account, palette: palette))
        }
        // Every code has whole modules of one size, and the tiles are as wide as the largest code.
        let tileWidth = tiles.map { (($0.code?.extent.width ?? 0) + 2 * CGFloat(Self.quietZone)) * Self.moduleSize }.max() ?? 0
        let captionHeight = tiles.map {
            ceil($0.caption.boundingRect(with: NSSize(width: tileWidth, height: .greatestFiniteMagnitude),
                                         options: [.usesLineFragmentOrigin, .usesFontLeading]).height)
        }.max() ?? 0
        let fitting = Int((width - 2 * Self.horizontalPadding + Self.columnGap) / (tileWidth + Self.columnGap))
        let columns = max(1, min(tiles.count, fitting))
        let rows = CGFloat((tiles.count + columns - 1) / columns)
        self.tiles = tiles
        self.tileWidth = tileWidth
        self.captionHeight = captionHeight
        self.columns = columns
        border = palette.divider
        height = 2 * Self.verticalPadding + rows * (tileWidth + Self.captionGap + captionHeight) + (rows - 1) * Self.rowGap
    }

    func codeImages() throws -> [CGImage] {
        try tiles.map { tile in
            guard let code = tile.code, let image = Self.context.createCGImage(code, from: code.extent) else { throw NoteExportError.imageEncodingFailed }
            return image
        }
    }

    /// Draws `codes`, from `codeImages()`, in a flipped context. The section's top left corner is `rect`'s origin.
    func draw(_ codes: [CGImage], in rect: NSRect, context: CGContext, scale: CGFloat) {
        let groupWidth = CGFloat(columns) * tileWidth + CGFloat(columns - 1) * Self.columnGap
        let left = floor(rect.minX + (rect.width - groupWidth) / 2)
        for (index, (tile, code)) in zip(tiles, codes).enumerated() {
            let x = left + CGFloat(index % columns) * (tileWidth + Self.columnGap)
            let y = rect.minY + Self.verticalPadding
                + CGFloat(index / columns) * (tileWidth + Self.captionGap + captionHeight + Self.rowGap)
            let square = NSRect(x: x, y: y, width: tileWidth, height: tileWidth)

            // Always dark on white, whatever the theme, so the code scans in dark mode too.
            let background = NSBezierPath(roundedRect: square, xRadius: 8, yRadius: 8)
            NSColor.white.setFill()
            background.fill()
            let hairline = 1 / scale
            let outline = NSBezierPath(roundedRect: square.insetBy(dx: hairline / 2, dy: hairline / 2), xRadius: 8, yRadius: 8)
            outline.lineWidth = hairline
            border.setStroke()
            outline.stroke()

            let size = CGFloat(code.width) * Self.moduleSize
            context.saveGState()
            context.interpolationQuality = .none
            context.translateBy(x: x + (tileWidth - size) / 2, y: y + (tileWidth + size) / 2)
            context.scaleBy(x: 1, y: -1)
            context.draw(code, in: CGRect(x: 0, y: 0, width: size, height: size))
            context.restoreGState()

            tile.caption.draw(with: NSRect(x: x, y: square.maxY + Self.captionGap, width: tileWidth, height: captionHeight),
                              options: [.usesLineFragmentOrigin, .usesFontLeading])
        }
    }

    /// Who pays how much, then where. Long names wrap, so nothing is cut off.
    private static func caption(for code: TransferCode, account: TransferAccount, palette: ThemePalette) -> NSAttributedString {
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        paragraph.lineBreakMode = .byWordWrapping
        func text(_ string: String, size: CGFloat, weight: NSFont.Weight, color: NSColor) -> NSAttributedString {
            NSAttributedString(string: string, attributes: [
                .font: NSFont.systemFont(ofSize: size, weight: weight), .foregroundColor: color, .paragraphStyle: paragraph,
            ])
        }
        let caption = NSMutableAttributedString()
        caption.append(text(code.payer + "\n", size: 14, weight: .semibold, color: palette.text))
        caption.append(text(code.amount + "\n", size: 14, weight: .semibold, color: palette.result ?? palette.text))
        caption.append(text(account.bank.name + "\n", size: 12, weight: .regular, color: palette.text))
        caption.append(text(account.number, size: 12, weight: .medium, color: palette.text))
        if let holder = account.holder {
            caption.append(text("\n" + holder, size: 12, weight: .regular, color: palette.text))
        }
        return caption
    }

    /// One pixel per module, without a margin. Core Image draws it only when asked for a bitmap.
    private static func modules(for payload: String) -> CIImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(payload.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage else { return nil }
        // Core Image adds a white margin. A code has 17 modules and 4 more for each version.
        let margin = CGFloat((Int(output.extent.width) - 17) % 4) / 2
        return output.cropped(to: output.extent.insetBy(dx: margin, dy: margin))
    }
}
