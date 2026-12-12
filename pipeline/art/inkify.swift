// Turns a generated drawing into pure line art for the app's template-rendered images:
// flattens it onto white, makes darkness the alpha (white fills become transparent),
// scales it to the given width and trims the empty margin. Output is black ink with alpha,
// which the app tints with its own ink colour in light and dark mode.
//
//   swift pipeline/art/inkify.swift <generated.png> <out.png> <width-px>
import AppKit

let args = CommandLine.arguments
let (src, dst, outW) = (args[1], args[2], Int(args[3])!)
guard let img = NSImage(contentsOfFile: src) else { fatalError("cannot read \(src)") }
let outH = Int((Double(outW) * img.size.height / img.size.width).rounded())

let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: outW, pixelsHigh: outH, bitsPerSample: 8, samplesPerPixel: 4,
                           hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState()
let ctx = NSGraphicsContext(bitmapImageRep: rep)!
ctx.imageInterpolation = .high
NSGraphicsContext.current = ctx
NSColor.white.setFill(); NSRect(x: 0, y: 0, width: outW, height: outH).fill()
img.draw(in: NSRect(x: 0, y: 0, width: outW, height: outH))
NSGraphicsContext.restoreGraphicsState()

let p = rep.bitmapData!, bpr = rep.bytesPerRow
var inked = 0
for y in 0..<outH {
    for x in 0..<outW {
        let i = y * bpr + x * 4
        let l = (0.2126 * Double(p[i]) + 0.7152 * Double(p[i+1]) + 0.0722 * Double(p[i+2])) / 255
        // near-white is paper, not ink: a small floor keeps faint off-white noise out
        let a = max(0, min(1, (1 - l - 0.06) / 0.80))
        p[i] = 0; p[i+1] = 0; p[i+2] = 0; p[i+3] = UInt8((a * 255).rounded())
        if a > 0.5 { inked += 1 }
    }
}
// trim the empty margin around the drawing (keeping a little air), so layout spacing stays the app's own
var (minX, minY, maxX, maxY) = (outW, outH, -1, -1)
for y in 0..<outH {
    // only clearly visible ink counts: the faint wisps where a drawing fades out may be cut
    for x in 0..<outW where p[y * bpr + x * 4 + 3] > 56 {
        minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, y); maxY = max(maxY, y)
    }
}
guard maxX >= minX else { fatalError("no ink found in \(src)") }
let pad = Int(Double(max(maxX - minX, maxY - minY)) * 0.02)
let crop = NSRect(x: max(0, minX - pad), y: max(0, minY - pad),
                  width: min(outW, maxX + pad + 1) - max(0, minX - pad), height: min(outH, maxY + pad + 1) - max(0, minY - pad))
let cw = Int(crop.width), ch = Int(crop.height)
let out = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: cw, pixelsHigh: ch, bitsPerSample: 8, samplesPerPixel: 4,
                           hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
let q = out.bitmapData!, qbpr = out.bytesPerRow
for y in 0..<ch {
    // bitmap rows run top-down; crop.origin.y is a row index here
    memcpy(q + y * qbpr, p + (Int(crop.origin.y) + y) * bpr + Int(crop.origin.x) * 4, cw * 4)
}
try! out.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: dst))
print("\(dst): \(cw)x\(ch) (trimmed from \(outW)x\(outH)), \(String(format: "%.1f", Double(inked) * 100 / Double(outW * outH)))% ink")
