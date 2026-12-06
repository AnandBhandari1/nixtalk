import AppKit

let args = CommandLine.arguments
let size = CGFloat(Int(args[1])!)
let outPath = args[2]
let mono = args[3] == "mono"

let cs = CGColorSpaceCreateDeviceRGB()
let ctx = CGContext(
    data: nil,
    width: Int(size),
    height: Int(size),
    bitsPerComponent: 8,
    bytesPerRow: 0,
    space: cs,
    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
)!
let ns = NSGraphicsContext(cgContext: ctx, flipped: false)
NSGraphicsContext.current = ns

let inset = mono ? size * 0.04 : size * 0.1
let rect = CGRect(x: inset, y: inset, width: size - 2 * inset, height: size - 2 * inset)
let squircle = NSBezierPath(roundedRect: rect, xRadius: rect.width * 0.225, yRadius: rect.width * 0.225)

func drawWaveform(in r: CGRect, color: NSColor) {
    let heights: [CGFloat] = [0.24, 0.48, 0.68, 0.42, 0.24]
    let barWidth = r.width * 0.088
    let gap = r.width * 0.062
    let totalW = CGFloat(heights.count) * barWidth + CGFloat(heights.count - 1) * gap
    let startX = r.midX - totalW / 2
    color.setFill()
    for (i, hFrac) in heights.enumerated() {
        let h = r.height * hFrac
        let x = startX + CGFloat(i) * (barWidth + gap)
        let y = r.midY - h / 2
        let bar = NSBezierPath(roundedRect: CGRect(x: x, y: y, width: barWidth, height: h), xRadius: barWidth / 2, yRadius: barWidth / 2)
        bar.fill()
    }
}

if mono {
    NSColor.black.setFill()
    squircle.fill()
    ctx.setBlendMode(.destinationOut)
    drawWaveform(in: rect, color: .white)
} else {
    ctx.saveGState()
    ctx.setShadow(
        offset: CGSize(width: 0, height: -size * 0.012),
        blur: size * 0.03,
        color: NSColor.black.withAlphaComponent(0.35).cgColor
    )
    NSColor.black.setFill()
    squircle.fill()
    ctx.restoreGState()

    squircle.addClip()
    NSGradient(colors: [
        NSColor(srgbRed: 0.14, green: 0.72, blue: 0.96, alpha: 1),
        NSColor(srgbRed: 0.29, green: 0.30, blue: 0.92, alpha: 1),
        NSColor(srgbRed: 0.22, green: 0.16, blue: 0.68, alpha: 1)
    ])!.draw(in: rect, angle: -55)

    // Subtle top highlight
    let glow = NSBezierPath(ovalIn: CGRect(x: rect.minX - rect.width * 0.1, y: rect.midY + rect.height * 0.08, width: rect.width * 1.2, height: rect.height * 0.7))
    NSColor.white.withAlphaComponent(0.10).setFill()
    glow.fill()

    ctx.saveGState()
    ctx.setShadow(
        offset: CGSize(width: 0, height: -size * 0.008),
        blur: size * 0.02,
        color: NSColor.black.withAlphaComponent(0.22).cgColor
    )
    drawWaveform(in: rect, color: .white)
    ctx.restoreGState()
}

let img = ctx.makeImage()!
let rep = NSBitmapImageRep(cgImage: img)
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: outPath))
