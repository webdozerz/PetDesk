// Turns a generated sprite sheet (frames in an even grid on a black background) into a sprite pet:
// cuts the grid, removes the black background, lines every frame up on the keyboard and writes
// 640×688 PNGs plus pet.json.
//
//   swift tools/import-sheet.swift <sheet> <cols> <rows> <outDir> <id> <name> [states]
//
// `states` is a comma list in reading order (left→right, top→bottom); "-" skips a cell.
// Extra key=value options tune the fringe cleanup for art without a dark outline:
//   reach=N   how deep (px) to clean along the edge (default 4)
//   bg=alpha  the sheet already has a transparent background: only drop faint noise and specks
//   kb=N      keyboard width in the output frame (default 528); lower it when the pet is large
//             next to its keyboard and would otherwise run off the frame
//   warm=N    also clean warm dark pixels (brown/black specks) up to brightness N; cool grays such as
//             the keyboard are kept. Use it only when the character has no dark outline (default off).
// Default: idle,look_left,look_right,blink,typing_left,typing_right,password,sleep,petted
import AppKit

let args = CommandLine.arguments
guard args.count >= 7, let cols = Int(args[2]), let rows = Int(args[3]) else {
    print("usage: import-sheet <sheet> <cols> <rows> <outDir> <id> <name> [states]"); exit(1)
}
let alphaBackground = -1   // sentinel value of the bg=alpha option
let positional = args.dropFirst(7).filter { !$0.contains("=") }
let options = Dictionary(args.dropFirst(7).filter { $0.contains("=") }.map {
    let kv = $0.split(separator: "=", maxSplits: 1)
    return (String(kv[0]), kv[1] == "alpha" ? alphaBackground : (Int(kv[1]) ?? 0))
}, uniquingKeysWith: { $1 })
let states = (positional.first ?? "idle,look_left,look_right,blink,typing_left,typing_right,password,sleep,petted")
    .split(separator: ",").map(String.init)

// Output frame and where the keyboard goes (matches PetRenderer at 4×: canvas 160×172).
let outW = 640, outH = 688
let keyboardWidth = Double(options["kb"] ?? 528), keyboardCenterX = 320.0, keyboardBottom = 672.0

// MARK: - Pixel buffer

struct Bitmap {
    var w: Int, h: Int, px: [UInt8]   // RGBA, premultiplied
    init(w: Int, h: Int) { self.w = w; self.h = h; px = [UInt8](repeating: 0, count: w * h * 4) }
    init?(url: URL) {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil),
              let img = CGImageSourceCreateImageAtIndex(src, 0, nil) else { return nil }
        self.init(w: img.width, h: img.height)
        let (ww, hh) = (w, h)
        px.withUnsafeMutableBytes { buf in
            let ctx = CGContext(data: buf.baseAddress, width: ww, height: hh, bitsPerComponent: 8, bytesPerRow: ww * 4,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            ctx.draw(img, in: CGRect(x: 0, y: 0, width: ww, height: hh))
        }
    }
    func cgImage() -> CGImage {
        var copy = px
        return copy.withUnsafeMutableBytes { buf in
            CGContext(data: buf.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                      space: CGColorSpace(name: CGColorSpace.sRGB)!,
                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!.makeImage()!
        }
    }
    func crop(x: Int, y: Int, w cw: Int, h ch: Int) -> Bitmap {
        var out = Bitmap(w: cw, h: ch)
        for row in 0..<ch {
            let s = ((y + row) * w + x) * 4, d = row * cw * 4
            out.px.replaceSubrange(d..<d + cw * 4, with: px[s..<s + cw * 4])
        }
        return out
    }
    func maxChannel(_ i: Int) -> Int { Int(max(px[i * 4], px[i * 4 + 1], px[i * 4 + 2])) }
}

// MARK: - Background removal

/// 1. Flood fill dark pixels from the cell border (the black background).
/// 2. Grow that region a few pixels further through the fringe generators leave around a sticker-like
///    outline: whitish halo pixels and dark JPEG noise. The distance limit keeps it off the artwork.
/// 3. Drop small detached specks. 4. Shave thin bumps off the edge. 5. Feather it by one pixel.
func removeBackground(_ b: inout Bitmap) {
    let n = b.w * b.h
    let hard = 40
    var bg = [Bool](repeating: false, count: n)
    var stack: [Int] = []
    func neighbors(_ i: Int) -> [Int] {
        let x = i % b.w, y = i / b.w
        var out: [Int] = []
        if x > 0 { out.append(i - 1) }
        if x < b.w - 1 { out.append(i + 1) }
        if y > 0 { out.append(i - b.w) }
        if y < b.h - 1 { out.append(i + b.w) }
        return out
    }
    func rgb(_ i: Int) -> (Int, Int, Int) { (Int(b.px[i * 4]), Int(b.px[i * 4 + 1]), Int(b.px[i * 4 + 2])) }

    if options["bg"] == alphaBackground {
        cleanTransparent(&b)
        return
    }

    // 1. background
    func seed(_ i: Int) { if !bg[i] && b.maxChannel(i) < hard { bg[i] = true; stack.append(i) } }
    for x in 0..<b.w { seed(x); seed((b.h - 1) * b.w + x) }
    for y in 0..<b.h { seed(y * b.w); seed(y * b.w + b.w - 1) }
    while let i = stack.popLast() { neighbors(i).forEach(seed) }

    // 2. fringe, at most `reach` pixels deep
    let reach = options["reach"] ?? 4
    let warm = options["warm"] ?? 0
    func isFringe(_ i: Int) -> Bool {
        let (r, g, bl) = rgb(i)
        let mx = max(r, g, bl), mn = min(r, g, bl)
        let whitish = mn > 150 && mx - mn < 45
        let darkNoise = mx < 62
        let warmDark = mx < warm && r - bl > 12
        return whitish || darkNoise || warmDark
    }
    var depth = [Int](repeating: -1, count: n)
    var frontier: [Int] = []
    for i in 0..<n where bg[i] { depth[i] = 0; frontier.append(i) }
    for d in 1...reach {
        var next: [Int] = []
        for i in frontier {
            for j in neighbors(i) where depth[j] < 0 && isFringe(j) {
                depth[j] = d; bg[j] = true; next.append(j)
            }
        }
        frontier = next
    }

    // 3. specks: foreground islands smaller than this are removed (hearts and "z" are far bigger)
    let minIsland = 160
    var seen = [Bool](repeating: false, count: n)
    for start in 0..<n where !bg[start] && !seen[start] {
        var island = [start]; seen[start] = true
        var k = 0
        while k < island.count {
            for j in neighbors(island[k]) where !bg[j] && !seen[j] { seen[j] = true; island.append(j) }
            k += 1
        }
        if island.count < minIsland { island.forEach { bg[$0] = true } }
    }

    // 4. opening (erode then dilate, 3×3, twice): shaves bumps of noise stuck to the outline
    for _ in 0..<2 {
        var eroded = bg
        for i in 0..<n where !bg[i] { if neighbors(i).contains(where: { bg[$0] }) { eroded[i] = true } }
        var dilated = eroded
        for i in 0..<n where eroded[i] && !bg[i] { if neighbors(i).contains(where: { !eroded[$0] }) { dilated[i] = false } }
        bg = dilated
    }

    // 5. clear the background and feather the edge
    var alpha = [Int](repeating: 255, count: n)
    for i in 0..<n {
        if bg[i] { alpha[i] = 0; continue }
        let open = neighbors(i).filter { bg[$0] }.count
        if open > 0 { alpha[i] = 255 - open * 45 }
    }
    for i in 0..<n where alpha[i] < 255 {
        for c in 0..<4 { b.px[i * 4 + c] = UInt8(Int(b.px[i * 4 + c]) * alpha[i] / 255) }
    }
}

/// For sheets that already come with transparency: faint pixels (noise left by the generator's
/// background removal) go, nearly opaque ones become fully opaque, detached specks are dropped.
func cleanTransparent(_ b: inout Bitmap) {
    let n = b.w * b.h, w = b.w, h = b.h
    func neighbors(_ i: Int) -> [Int] {
        let x = i % w, y = i / w
        var out: [Int] = []
        if x > 0 { out.append(i - 1) }
        if x < w - 1 { out.append(i + 1) }
        if y > 0 { out.append(i - w) }
        if y < h - 1 { out.append(i + w) }
        return out
    }
    var bg = [Bool](repeating: false, count: n)
    for i in 0..<n where b.px[i * 4 + 3] < 48 { bg[i] = true }
    var seen = [Bool](repeating: false, count: n)
    for start in 0..<n where !bg[start] && !seen[start] {
        var island = [start]; seen[start] = true
        var k = 0
        while k < island.count {
            for j in neighbors(island[k]) where !bg[j] && !seen[j] { seen[j] = true; island.append(j) }
            k += 1
        }
        if island.count < 160 { island.forEach { bg[$0] = true } }
    }
    for i in 0..<n {
        if bg[i] { b.px.replaceSubrange(i * 4..<i * 4 + 4, with: [0, 0, 0, 0]); continue }
        let a = Int(b.px[i * 4 + 3])
        if a >= 236 && a < 255 {   // un-premultiply to full opacity
            for c in 0..<3 { b.px[i * 4 + c] = UInt8(min(255, Int(b.px[i * 4 + c]) * 255 / a)) }
            b.px[i * 4 + 3] = 255
        }
    }
}

// MARK: - Keyboard detection: widest opaque span near the bottom of the frame

struct Keyboard { var minX: Int, maxX: Int, bottom: Int }

func findKeyboard(_ b: Bitmap) -> Keyboard? {
    func opaque(_ x: Int, _ y: Int) -> Bool { b.px[(y * b.w + x) * 4 + 3] > 128 }
    var bottom = -1
    for y in stride(from: b.h - 1, through: 0, by: -1) where (0..<b.w).contains(where: { opaque($0, y) }) { bottom = y; break }
    guard bottom > 0 else { return nil }
    var minX = b.w, maxX = 0
    for y in max(0, bottom - 30)...bottom {
        for x in 0..<b.w where opaque(x, y) { minX = min(minX, x); maxX = max(maxX, x) }
    }
    return Keyboard(minX: minX, maxX: maxX, bottom: bottom)
}

// MARK: - Main

guard let sheet = Bitmap(url: URL(fileURLWithPath: args[1])) else { print("cannot read \(args[1])"); exit(1) }
let out = URL(fileURLWithPath: args[4], isDirectory: true)
try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)

let cellW = sheet.w / cols, cellH = sheet.h / rows
var frames: [(state: String, bmp: Bitmap, kb: Keyboard)] = []
for (index, state) in states.enumerated() where state != "-" {
    let col = index % cols, row = index / cols
    guard row < rows else { break }
    var cell = sheet.crop(x: col * cellW, y: row * cellH, w: cellW, h: cellH)
    removeBackground(&cell)
    guard let kb = findKeyboard(cell) else { print("no keyboard in \(state)"); continue }
    frames.append((state, cell, kb))
}

// One scale for the whole set so the pet doesn't change size between frames.
let widths = frames.map { Double($0.kb.maxX - $0.kb.minX) }.sorted()
let scale = keyboardWidth / widths[widths.count / 2]

for f in frames {
    let ctx = CGContext(data: nil, width: outW, height: outH, bitsPerComponent: 8, bytesPerRow: outW * 4,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.interpolationQuality = .high
    let kbCenter = Double(f.kb.minX + f.kb.maxX) / 2
    // CG origin is bottom-left; the bitmap rows are top-down.
    let x = keyboardCenterX - kbCenter * scale
    let topY = keyboardBottom - Double(f.kb.bottom + 1) * scale
    let w = Double(f.bmp.w) * scale, h = Double(f.bmp.h) * scale
    ctx.draw(f.bmp.cgImage(), in: CGRect(x: x, y: Double(outH) - topY - h, width: w, height: h))
    let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
    try rep.representation(using: .png, properties: [:])!.write(to: out.appendingPathComponent("\(f.state).png"))
    print("\(f.state): keyboard \(f.kb.maxX - f.kb.minX)px")
}

let manifest: [String: Any] = ["id": args[5], "name": args[6], "kind": "sprite"]
try JSONSerialization.data(withJSONObject: manifest, options: [.prettyPrinted, .sortedKeys])
    .write(to: out.appendingPathComponent("pet.json"))
print("scale \(String(format: "%.3f", scale)) → \(out.path)")
