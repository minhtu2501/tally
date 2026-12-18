import AppKit

/// Frames of an animation, written as a GIF. GitHub plays GIFs inline in a README; it doesn't play
/// MP4 files from the repository there.
///
/// ImageIO's GIF writer shares one dithered palette and repeats whole frames. This one stores only the
/// rectangle that changed, with a palette of its own, which keeps text sharp and files small.
struct Film {
    private var frames: [(pixels: [UInt32], hundredths: Int)] = []
    private var width = 0
    private var height = 0

    var seconds: Double { Double(frames.reduce(0) { $0 + $1.hundredths }) / 100 }

    mutating func add(_ image: CGImage, seconds: Double) {
        (width, height) = (image.width, image.height)
        var pixels = [UInt32](repeating: 0, count: width * height)
        pixels.withUnsafeMutableBytes {
            let context = CGContext(
                data: $0.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )!
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        // GIF pixels are opaque or clear.
        for index in pixels.indices where pixels[index] >> 24 != 0xFF { pixels[index] = pixels[index] >> 24 < 0x80 ? 0 : pixels[index] | 0xFF00_0000 }
        let hundredths = Int((seconds * 100).rounded())
        if let last = frames.last, last.pixels == pixels {
            frames[frames.count - 1].hundredths += hundredths
        } else {
            frames.append((pixels, hundredths))
        }
    }

    func gif() -> Data {
        var data = Data("GIF89a".utf8)
        data.append16(width)
        data.append16(height)
        data.append(contentsOf: [0x70, 0, 0])
        data.append(contentsOf: [0x21, 0xFF, 11] + Array("NETSCAPE2.0".utf8) + [3, 1, 0, 0, 0])
        var previous = [UInt32](repeating: 0, count: width * height)
        for frame in frames {
            append(frame.pixels, after: previous, hundredths: frame.hundredths, to: &data)
            previous = frame.pixels
        }
        data.append(0x3B)
        return data
    }

    private func append(_ pixels: [UInt32], after previous: [UInt32], hundredths: Int, to data: inout Data) {
        var (left, right, top, bottom) = (width, 0, height, 0)
        for y in 0..<height {
            for x in 0..<width where pixels[y * width + x] != previous[y * width + x] {
                (left, right) = (min(left, x), max(right, x))
                (top, bottom) = (min(top, y), max(bottom, y))
            }
        }
        if left > right { (left, right, top, bottom) = (0, 0, 0, 0) }

        var counts: [UInt32: Int] = [:]
        for y in top...bottom {
            for x in left...right where pixels[y * width + x] != previous[y * width + x] { counts[pixels[y * width + x], default: 0] += 1 }
        }
        let palette = Self.palette(counts)
        // Index 0 is clear and keeps the previous frame's pixel.
        var indexes: [UInt32: UInt8] = [:]
        for color in counts.keys { indexes[color] = Self.nearest(color, in: palette) }
        var indexed: [UInt8] = []
        indexed.reserveCapacity((right - left + 1) * (bottom - top + 1))
        for y in top...bottom {
            for x in left...right {
                let pixel = pixels[y * width + x]
                indexed.append(pixel == previous[y * width + x] ? 0 : indexes[pixel]!)
            }
        }

        data.append(contentsOf: [0x21, 0xF9, 4, 0x05])
        data.append16(hundredths)
        data.append(contentsOf: [0, 0, 0x2C])
        for value in [left, top, right - left + 1, bottom - top + 1] { data.append16(value) }
        data.append(0x87)
        for index in 0..<256 {
            let color = index > 0 && index <= palette.count ? palette[index - 1] : 0
            data.append(contentsOf: [UInt8(color & 0xFF), UInt8(color >> 8 & 0xFF), UInt8(color >> 16 & 0xFF)])
        }
        data.append(8)
        let compressed = Self.lzw(indexed)
        for start in stride(from: 0, to: compressed.count, by: 255) {
            let block = compressed[start..<min(start + 255, compressed.count)]
            data.append(UInt8(block.count))
            data.append(contentsOf: block)
        }
        data.append(0)
    }

    /// Every color when they fit; otherwise the most common ones that differ enough from each other.
    private static func palette(_ counts: [UInt32: Int]) -> [UInt32] {
        let colors = counts.filter { $0.key != 0 }.sorted { ($1.value, $0.key) < ($0.value, $1.key) }.map(\.key)
        guard colors.count > 255 else { return colors }
        var chosen: [UInt32] = []
        for spacing in 1... {
            chosen = []
            for color in colors where !chosen.contains(where: { distance($0, color) <= spacing * spacing }) {
                chosen.append(color)
                if chosen.count > 255 { break }
            }
            if chosen.count <= 255 { break }
        }
        return chosen
    }

    private static func nearest(_ color: UInt32, in palette: [UInt32]) -> UInt8 {
        guard color != 0 else { return 0 }
        return UInt8(palette.indices.min { distance(palette[$0], color) < distance(palette[$1], color) }! + 1)
    }

    private static func distance(_ a: UInt32, _ b: UInt32) -> Int {
        [0, 8, 16].reduce(0) { sum, shift in
            let difference = Int(a >> UInt32(shift) & 0xFF) - Int(b >> UInt32(shift) & 0xFF)
            return sum + difference * difference
        }
    }

    /// GIF's variable-width LZW with eight-bit symbols.
    private static func lzw(_ symbols: [UInt8]) -> [UInt8] {
        let clear = 256, end = 257
        var output: [UInt8] = []
        var bits = 0, bitCount = 0, width = 9, next = 258
        var table: [Int: Int] = [:]
        func emit(_ code: Int) {
            bits |= code << bitCount
            bitCount += width
            while bitCount >= 8 {
                output.append(UInt8(bits & 0xFF))
                bits >>= 8
                bitCount -= 8
            }
        }
        emit(clear)
        var prefix = Int(symbols[0])
        for symbol in symbols.dropFirst() {
            let key = prefix << 8 | Int(symbol)
            if let code = table[key] {
                prefix = code
                continue
            }
            emit(prefix)
            if next < 4096 {
                table[key] = next
                if next == 1 << width { width += 1 }
                next += 1
            } else {
                emit(clear)
                table.removeAll(keepingCapacity: true)
                (width, next) = (9, 258)
            }
            prefix = Int(symbol)
        }
        emit(prefix)
        emit(end)
        if bitCount > 0 { output.append(UInt8(bits & 0xFF)) }
        return output
    }
}

private extension Data {
    mutating func append16(_ value: Int) { append(contentsOf: [UInt8(value & 0xFF), UInt8(value >> 8 & 0xFF)]) }
}
