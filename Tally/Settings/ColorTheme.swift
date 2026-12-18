import AppKit
import SwiftUI

/// Every color a theme controls. Each one resolves to a light or dark variant by itself, so themes
/// work with any Appearance setting.
struct ThemePalette {
    let editorBackground: NSColor
    let resultsBackground: NSColor
    let windowBackground: NSColor
    let text: NSColor
    /// Headings and variable names.
    let emphasis: NSColor
    /// Comments, operators and labels.
    let dimmed: NSColor
    let number: NSColor
    let keyword: NSColor
    let unit: NSColor
    let error: NSColor
    /// nil keeps the system button color.
    let result: NSColor?
    let divider: NSColor
    /// nil keeps the macOS selection and insertion point.
    let selection: NSColor?
    let insertionPoint: NSColor?
    /// Fills behind white text as well as controls; nil follows the macOS accent color.
    let accent: NSColor?
}

/// The built-in color themes. All palettes live here; views only read `palette`.
enum ColorTheme: String, CaseIterable, Identifiable {
    case standard, ocean, forest, amber, violet

    var id: Self { self }

    var title: String {
        switch self {
        case .standard: "Default"
        case .ocean: "Ocean"
        case .forest: "Forest"
        case .amber: "Amber"
        case .violet: "Violet"
        }
    }

    var palette: ThemePalette {
        switch self {
        case .standard: Self.standardPalette
        case .ocean: Self.oceanPalette
        case .forest: Self.forestPalette
        case .amber: Self.amberPalette
        case .violet: Self.violetPalette
        }
    }

    /// System colors, exactly as Tally looked before themes.
    private static let standardPalette = ThemePalette(
        editorBackground: .textBackgroundColor, resultsBackground: .controlBackgroundColor,
        windowBackground: .windowBackgroundColor, text: .textColor, emphasis: .labelColor,
        dimmed: .secondaryLabelColor, number: .systemBlue, keyword: .systemPurple, unit: .systemTeal,
        error: .systemRed, result: nil, divider: .separatorColor, selection: nil, insertionPoint: nil, accent: nil
    )

    // Each pair is (light, dark).
    private static let oceanPalette = themed(
        editor: (0xF3F8FC, 0x101B26), window: (0xE8F0F7, 0x15222F), text: (0x14273A, 0xE3EDF6),
        dimmed: (0x5A6F84, 0x8CA0B3), number: (0x0B62B5, 0x6DB8F5), keyword: (0x6A3FB5, 0xC3A6F2),
        unit: (0x0A6E78, 0x62CFCB), error: (0xB3261E, 0xFF8A80), result: (0x1D4E7A, 0xB5D3EC),
        divider: (0xC3D3E1, 0x2C4052), selection: (0xBFDDF5, 0x27496B), accent: (0x1F6FB8, 0x2F78BE)
    )
    private static let forestPalette = themed(
        editor: (0xF4F9F3, 0x121C15), window: (0xE9F1E7, 0x18251B), text: (0x1B2D1E, 0xE4EFE4),
        dimmed: (0x5E7261, 0x8FA592), number: (0x1E6B3A, 0x7FD39A), keyword: (0x8A4B08, 0xE5B36E),
        unit: (0x1B6570, 0x72C9D0), error: (0xB3261E, 0xFF8A80), result: (0x2F5D3A, 0xB4DBBC),
        divider: (0xC6D6C4, 0x2F4435), selection: (0xC6E5C8, 0x2A5236), accent: (0x2E7D46, 0x2F7F49)
    )
    private static let amberPalette = themed(
        editor: (0xFDF8EE, 0x1F1810), window: (0xF7EFDF, 0x281F15), text: (0x33260F, 0xF4EADB),
        dimmed: (0x7A6A4C, 0xAD9B7E), number: (0x9A4A00, 0xF2B45C), keyword: (0x7C3A78, 0xDFA3D6),
        unit: (0x4F6410, 0xBCCB74), error: (0xB0201C, 0xFF8C82), result: (0x6B4A12, 0xEBCF9E),
        divider: (0xE2D3B5, 0x4A3C28), selection: (0xF6DDA6, 0x5C4319), accent: (0xA65A00, 0xAD5F08)
    )
    private static let violetPalette = themed(
        editor: (0xF8F5FD, 0x191425), window: (0xEFEAF8, 0x211A30), text: (0x261B3B, 0xEDE7F7),
        dimmed: (0x6D6283, 0xA196B8), number: (0x6B35C4, 0xB99BF8), keyword: (0x8A2B8F, 0xF29AC7),
        unit: (0x1F6480, 0x7CC8E0), error: (0xB3261E, 0xFF8A80), result: (0x4C3A78, 0xD2C2F2),
        divider: (0xD6CCE8, 0x3D3354), selection: (0xDCCBF8, 0x4A3878), accent: (0x7446C8, 0x7F54CF)
    )

    private typealias Pair = (light: UInt32, dark: UInt32)

    private static func themed(
        editor: Pair, window: Pair, text: Pair, dimmed: Pair, number: Pair, keyword: Pair, unit: Pair,
        error: Pair, result: Pair, divider: Pair, selection: Pair, accent: Pair
    ) -> ThemePalette {
        let background = color(editor), foreground = color(text)
        return ThemePalette(
            editorBackground: background, resultsBackground: background, windowBackground: color(window),
            text: foreground, emphasis: foreground, dimmed: color(dimmed), number: color(number),
            keyword: color(keyword), unit: color(unit), error: color(error), result: color(result),
            divider: color(divider), selection: color(selection), insertionPoint: color(number), accent: color(accent)
        )
    }

    private static func color(_ pair: Pair) -> NSColor {
        func rgb(_ hex: UInt32) -> NSColor {
            NSColor(
                srgbRed: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255, alpha: 1
            )
        }
        let light = rgb(pair.light), dark = rgb(pair.dark)
        return NSColor(name: nil) { $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light }
    }

    /// A small dot for the Settings picker: the accent color on the theme's editor background.
    var swatch: NSImage {
        let palette = palette
        return NSImage(size: NSSize(width: 14, height: 14), flipped: false) { rect in
            let ring = NSBezierPath(ovalIn: rect.insetBy(dx: 0.5, dy: 0.5))
            palette.editorBackground.setFill()
            ring.fill()
            palette.dimmed.setStroke()
            ring.stroke()
            (palette.accent ?? .controlAccentColor).setFill()
            NSBezierPath(ovalIn: rect.insetBy(dx: 3, dy: 3)).fill()
            return true
        }
    }
}

private struct ColorThemeKey: EnvironmentKey {
    static let defaultValue = ColorTheme.standard
}

extension EnvironmentValues {
    /// Set by `themed(_:)`.
    var colorTheme: ColorTheme {
        get { self[ColorThemeKey.self] }
        set { self[ColorThemeKey.self] = newValue }
    }
}

/// Secondary labels: the theme's dimmed color, or the system's secondary style by default.
struct DimmedStyle: ShapeStyle {
    func resolve(in environment: EnvironmentValues) -> AnyShapeStyle {
        let theme = environment.colorTheme
        return theme == .standard ? AnyShapeStyle(.secondary) : AnyShapeStyle(Color(nsColor: theme.palette.dimmed))
    }
}

extension ShapeStyle where Self == DimmedStyle {
    static var dimmed: DimmedStyle { DimmedStyle() }
}

extension View {
    /// Text and control colors for a window's content. The default theme keeps the system styles.
    /// Nothing here is conditional on structure, so switching themes never rebuilds a view.
    func themed(_ theme: ColorTheme) -> some View {
        let palette = theme.palette
        // Set only the primary style: SwiftUI derives the fainter levels (separators, borders,
        // button fills) from it. Naming a secondary style would flatten all of them to that color.
        return self
            .foregroundStyle(theme == .standard ? AnyShapeStyle(.foreground) : AnyShapeStyle(Color(nsColor: palette.text)))
            .environment(\.colorTheme, theme)
            .tint(palette.accent.map { Color(nsColor: $0) })
    }

    /// Borderless menus draw their label in the tint color; keep it the color of text instead.
    func themedMenuLabel(_ theme: ColorTheme) -> some View {
        tint(theme == .standard ? nil : Color(nsColor: theme.palette.text))
    }

    /// Fills surfaces that otherwise keep their system material, such as Settings and the dropdown.
    func themedBackground(_ theme: ColorTheme) -> some View {
        background {
            if theme != .standard { Color(nsColor: theme.palette.windowBackground).ignoresSafeArea() }
        }
    }
}
