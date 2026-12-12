import AppKit

/// A cat drawn as pixel art: every frame is rasterized on an 80×86 grid
/// (the 160×172 canvas at 1/2) and scaled up without smoothing.
struct PixelSpec: Codable, Equatable {
    var id: String
    var name: String
    /// Colors are hex strings: "#RRGGBB".
    var body: String
    /// Muzzle and chest.
    var belly: String
    /// Inner ears, nose and toe beans.
    var inner: String
    var outline: String
    var eye: String
    var iris: String?
    /// Tabby stripes on the forehead, cheeks and tail.
    var stripes: String?
}

enum PixelRenderer {
    static let width = 80, height = 86
    /// Layout is written in 40×43 "cells"; the grid has `s` pixels per cell.
    private static let s = 2.0

    static func draw(_ spec: PixelSpec, pose p: Pose) {
        var grid = PixelGrid(width: width, height: height)
        paint(spec, pose: p, into: &grid)
        guard let image = grid.makeImage(),
              let cg = NSGraphicsContext.current?.cgContext else { return }
        cg.saveGState()
        cg.interpolationQuality = .none
        // The view is flipped; CGImage draws bottom-up, so flip it back.
        cg.translateBy(x: 0, y: PetRenderer.canvas.height)
        cg.scaleBy(x: 1, y: -1)
        cg.draw(image, in: CGRect(origin: .zero, size: PetRenderer.canvas))
        cg.restoreGState()
    }

    // MARK: - Layout (cell coordinates, top-left origin)

    private static func paint(_ spec: PixelSpec, pose p: Pose, into grid: inout PixelGrid) {
        var g = Canvas(grid: grid, s: s)
        defer { grid = g.grid }

        let body = Color(hex: spec.body), belly = Color(hex: spec.belly), inner = Color(hex: spec.inner)
        let line = Color(hex: spec.outline), eye = Color(hex: spec.eye)
        let stripes = spec.stripes.map(Color.init(hex:))
        let white = Color(hex: "#FFFFFF"), blush = Color(hex: "#FF9DB0")

        let sink = (p.sleep > 0.5 ? 1.5 : 0) + (p.breath > 0.55 ? 0.5 : 0)
        let hx = 20.0, hy = 21.5 + sink

        // Tail curls up on the right and sways.
        let sway = (p.tail * 1.5).rounded() / 2
        let tail = (0...14).map { i -> (Double, Double) in
            let t = Double(i) / 14
            return (30 + t * 6 + sin(t * .pi) * 1.5 + sway * t * t, 35 - t * 13 - sin(t * .pi) * 0.5)
        }
        let tailHit = { (x: Double, y: Double) in tail.contains { hypot(x - $0.0, y - $0.1) < 1.5 } }
        g.stamp(line: line, color: body, tailHit)
        if let stripes {
            for k in [24.5, 27.5, 30.5] { g.fill(stripes) { x, y in tailHit(x, y) && abs(y - k) < 0.6 } }
        }

        // Body and chest.
        g.stamp(line: line, color: body) { x, y in ellipse(x, y, 20, 35 + sink * 0.5, 9.5, 6) }
        g.fill(belly) { x, y in ellipse(x, y, 20, 34 + sink * 0.5, 4.5, 3.5) }

        // Ears.
        let ear = [(8.6, hy - 2), (10.6, hy - 11.6), (17.8, hy - 7.6)]
        let earIn = [(10.8, hy - 3.6), (11.6, hy - 9.6), (16.0, hy - 7.2)]
        g.stamp(line: line, color: body) { x, y in triangle(x, y, ear) || triangle(40 - x, y, ear) }
        g.fill(inner) { x, y in triangle(x, y, earIn) || triangle(40 - x, y, earIn) }

        // Head: wide and soft, cheeks a little puffy.
        let head = { (x: Double, y: Double) in
            ellipse(x, y, hx, hy, 12.6, 9.6) || ellipse(x, y, hx - 7, hy + 3.6, 5.6, 4.4) || ellipse(x, y, hx + 7, hy + 3.6, 5.6, 4.4)
        }
        g.stamp(line: line, color: body, head)
        if let stripes {
            for dx in [-2.2, 0, 2.2] {
                g.fill(stripes) { x, y in abs(x - (hx + dx)) < 0.55 && y > hy - 9.4 && y < hy - 7.2 + (dx == 0 ? 0.8 : 0) }
            }
        }

        // Eyes.
        let closed = p.blink > 0.5 || p.sleep > 0.5
        let lookX = max(-1, min(1, p.look.x)) * 0.8, lookY = max(-1, min(1, p.look.y)) * 0.5
        for ex in [hx - 5.4, hx + 5.4] {
            let ey = hy + 1.0
            if p.happy > 0.5 {
                g.fill(eye) { x, y in abs(hypot(x - ex, y - ey - 1.3) - 2.1) < 0.45 && y < ey + 0.9 }
            } else if closed {
                g.fill(eye) { x, y in abs(hypot(x - ex, y - ey + 1.1) - 2.1) < 0.45 && y > ey }
            } else {
                g.fill(eye) { x, y in ellipse(x, y, ex, ey, 2.7, 3.1) }
                if let iris = spec.iris.map(Color.init(hex:)) {
                    let light = iris.mixed(with: white, 0.45)
                    g.fill(iris) { x, y in ellipse(x, y, ex + lookX * 0.3, ey + lookY * 0.3, 2.0, 2.4) }
                    g.fill(light) { x, y in ellipse(x, y, ex + lookX * 0.3, ey + lookY * 0.3, 2.0, 2.4) && y > ey + 0.9 + lookY * 0.3 }
                    g.fill(eye) { x, y in ellipse(x, y, ex + lookX, ey + lookY, 1.05, 1.75) }
                }
                g.fill(white) { x, y in hypot(x - (ex - 0.9 + lookX * 0.5), y - (ey - 1.2)) < 1.0 }
                g.fill(white) { x, y in hypot(x - (ex + 1.0 + lookX * 0.5), y - (ey + 1.3)) < 0.45 }
                // Looking down at the keys: the upper lid drops over the eye.
                // Tired: the same lid, heavier.
                let lid = max(min(max((Double(p.look.y) - 0.5) / 0.4, 0), 1) * 0.3, Double(p.drowsy) * 0.45)
                if lid > 0 {
                    // A soft, rounded lid: the bottom of a wide oval just over the top of the eye.
                    let cut = ey - 3.1 + 6.2 * lid
                    let inEye = { (x: Double, y: Double) in ellipse(x, y, ex, ey, 2.9, 3.3) }
                    g.fill(eye) { x, y in inEye(x, y) && ellipse(x, y, ex, cut - 3.2, 5.0, 3.7) }
                    g.fill(body) { x, y in inEye(x, y) && ellipse(x, y, ex, cut - 3.7, 5.0, 3.7) }
                }
            }
        }

        // Blush, nose, mouth, whiskers.
        g.fill(blush) { x, y in ellipse(x, y, hx - 8.4, hy + 4.0, 1.8, 0.95) || ellipse(x, y, hx + 8.4, hy + 4.0, 1.8, 0.95) }
        // Nose and an "ω" mouth, placed pixel by pixel so they stay crisp.
        let gx = Int(hx * s) - 4, gy = Int((hy + 3.4) * s)
        let face: [String] = p.happy > 0.5
            ? ["..NNNN..", "...NN...", "L..LL..L", ".LLMMLL.", "..LMML..", "...LL..."]
            : ["..NNNN..", "...NN...", "L..LL..L", ".LL..LL."]
        for (dy, row) in face.enumerated() {
            for (dx, c) in row.enumerated() {
                switch c {
                case "N": g.grid.set(gx + dx, gy + dy, inner)
                case "L": g.grid.set(gx + dx, gy + dy, line)
                case "M": g.grid.set(gx + dx, gy + dy, Color(hex: "#FF7A93"))
                default: break
                }
            }
        }
        for side in [-1.0, 1.0] {
            g.segment(line, (hx + side * 11.2, hy + 3.2), (hx + side * 13.6, hy + 2.6))
            g.segment(line, (hx + side * 11.2, hy + 4.6), (hx + side * 13.6, hy + 5.0))
        }

        // Keyboard.
        let kb = Color(hex: "#3A3A46"), kbLine = Color(hex: "#1C1C24"), key = Color(hex: "#6E6E80"), keyHot = Color(hex: "#BDE3FF")
        g.stamp(line: kbLine, color: kb) { x, y in x > 5 && x < 35 && y > 37 && y < 42 }
        for (row, start) in [(38.5, 6.5), (40.5, 7.5)] {
            for kx in stride(from: start, to: 33.5, by: 2) { g.fill(key) { x, y in abs(x - kx - 0.4) < 0.6 && abs(y - row) < 0.5 } }
        }

        // Paws: rest on the keyboard, press when typing, cover the eyes on a password.
        let cover = p.cover > 0.5
        for (side, press) in [(-1.0, p.leftPaw), (1.0, p.rightPaw)] {
            let down = press > 0.3
            let px = cover ? hx + side * 5.3 : hx + side * 6.2
            let py = cover ? hy + 1.8 : (down ? 37.4 : 35.8)
            if down && !cover {
                g.fill(keyHot) { x, y in abs(x - px) < 2.4 && abs(y - 38.5) < 0.5 }
            }
            g.stamp(line: line, color: body) { x, y in ellipse(x, y, px, py, cover ? 3.3 : 2.9, cover ? 2.8 : 2.3) }
            let by = py + (cover ? 0.6 : 0.4)
            for dx in [-1.1, 0, 1.1] { g.fill(inner) { x, y in hypot(x - (px + dx), y - by) < 0.5 } }
        }

        // Zzz.
        if p.sleep > 0.5 {
            let zc = Color(hex: "#9DB4FF")
            let phase = Int(p.time * 1.5) % 2
            for (i, (zx, zy, n)) in [(60, 16, 4), (66, 8, 5)].enumerated() where !(i == 1 && phase == 0) {
                for d in 0..<n { g.grid.set(zx + d, zy, zc); g.grid.set(zx + d, zy + n - 1, zc); g.grid.set(zx + n - 1 - d, zy + d, zc) }
            }
        }

        // Hearts: x in canvas points, rising with age.
        let heart = Color(hex: "#FF5D82"), shine = Color(hex: "#FFB3C4")
        let shape = [".XX.XX.", "XWXXXXX", "XXXXXXX", ".XXXXX.", "..XXX..", "...X..."]
        for h in p.hearts where h.age < 0.95 {
            let x0 = Int(h.x / 2) - 3, y0 = Int(18 - h.age * 16)
            for (dy, row) in shape.enumerated() {
                for (dx, c) in row.enumerated() where c != "." { g.grid.set(x0 + dx, y0 + dy, c == "W" ? shine : heart) }
            }
        }
    }

    private static func ellipse(_ x: Double, _ y: Double, _ cx: Double, _ cy: Double, _ rx: Double, _ ry: Double) -> Bool {
        let dx = (x - cx) / rx, dy = (y - cy) / ry
        return dx * dx + dy * dy <= 1
    }

    private static func triangle(_ x: Double, _ y: Double, _ t: [(Double, Double)]) -> Bool {
        func side(_ a: (Double, Double), _ b: (Double, Double)) -> Double { (b.0 - a.0) * (y - a.1) - (b.1 - a.1) * (x - a.0) }
        let d1 = side(t[0], t[1]), d2 = side(t[1], t[2]), d3 = side(t[2], t[0])
        return !((d1 < 0 || d2 < 0 || d3 < 0) && (d1 > 0 || d2 > 0 || d3 > 0))
    }
}

/// Draws shapes given in cell coordinates onto the pixel grid.
private struct Canvas {
    var grid: PixelGrid
    let s: Double

    mutating func fill(_ c: Color, _ inside: (Double, Double) -> Bool) {
        grid.fill(c) { x, y in inside(x / s, y / s) }
    }

    mutating func stamp(line: Color, color: Color, _ inside: (Double, Double) -> Bool) {
        grid.stamp(line: line, color: color) { x, y in inside(x / s, y / s) }
    }

    mutating func dot(_ x: Double, _ y: Double, _ c: Color) {
        grid.set(Int(x * s), Int(y * s), c)
    }

    /// A 1-pixel line between two points.
    mutating func segment(_ c: Color, _ a: (Double, Double), _ b: (Double, Double)) {
        let steps = Int(max(abs(b.0 - a.0), abs(b.1 - a.1)) * s * 2) + 1
        for i in 0...steps {
            let t = Double(i) / Double(steps)
            grid.set(Int((a.0 + (b.0 - a.0) * t) * s), Int((a.1 + (b.1 - a.1) * t) * s), c)
        }
    }
}

struct Color: Equatable {
    var r: UInt8, g: UInt8, b: UInt8
    func mixed(with o: Color, _ t: Double) -> Color {
        func m(_ a: UInt8, _ b: UInt8) -> UInt8 { UInt8(Double(a) + (Double(b) - Double(a)) * t) }
        return Color(r: m(r, o.r), g: m(g, o.g), b: m(b, o.b))
    }
    init(r: UInt8, g: UInt8, b: UInt8) { self.r = r; self.g = g; self.b = b }
    init(hex: String) {
        let s = hex.trimmingCharacters(in: CharacterSet(charactersIn: "# "))
        var v: UInt64 = 0
        Scanner(string: s).scanHexInt64(&v)
        self.init(r: UInt8((v >> 16) & 0xFF), g: UInt8((v >> 8) & 0xFF), b: UInt8(v & 0xFF))
    }
}

struct PixelGrid {
    let width: Int, height: Int
    private var pixels: [Color?]

    init(width: Int, height: Int) {
        self.width = width; self.height = height
        pixels = Array(repeating: nil, count: width * height)
    }

    mutating func set(_ x: Int, _ y: Int, _ c: Color) {
        guard x >= 0, x < width, y >= 0, y < height else { return }
        pixels[y * width + x] = c
    }

    /// Fills every pixel whose centre lies inside the shape.
    mutating func fill(_ c: Color, _ inside: (Double, Double) -> Bool) {
        for y in 0..<height {
            for x in 0..<width where inside(Double(x) + 0.5, Double(y) + 0.5) { pixels[y * width + x] = c }
        }
    }

    /// Fills the shape and draws a 1-pixel outline around it.
    mutating func stamp(line: Color, color: Color, _ inside: (Double, Double) -> Bool) {
        var hit = [Bool](repeating: false, count: width * height)
        for y in 0..<height { for x in 0..<width { hit[y * width + x] = inside(Double(x) + 0.5, Double(y) + 0.5) } }
        func at(_ x: Int, _ y: Int) -> Bool { x >= 0 && x < width && y >= 0 && y < height && hit[y * width + x] }
        for y in 0..<height {
            for x in 0..<width {
                if at(x, y) { pixels[y * width + x] = color }
                else if at(x - 1, y) || at(x + 1, y) || at(x, y - 1) || at(x, y + 1) { pixels[y * width + x] = line }
            }
        }
    }

    func makeImage() -> CGImage? {
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        for (i, c) in pixels.enumerated() {
            guard let c else { continue }
            bytes[i * 4] = c.r; bytes[i * 4 + 1] = c.g; bytes[i * 4 + 2] = c.b; bytes[i * 4 + 3] = 255
        }
        guard let provider = CGDataProvider(data: Data(bytes) as CFData) else { return nil }
        return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
                       space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    }
}
