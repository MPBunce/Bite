// Renders every App Store image for Bite from the raw simulator screenshots.
// Usage (from AppStore/Screenshots):  swift make_assets.swift .
import AppKit

let root = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "."

let captions: [(String, String, String)] = [
    ("1-dashboard", "See what's left\nat a glance", "Calories, macros, water and weight in one place"),
    ("2-diary", "Log every meal\nin seconds", "Copy yesterday, save meals and build recipes"),
    ("3-add-food", "Your foods,\none tap away", "Recents, favorites, barcode scan and quick add"),
    ("4-food-detail", "Every macro,\ncrystal clear", "Servings or grams, with full nutrition facts"),
    ("5-progress", "Watch your progress\nadd up", "Weight trends and weekly calorie charts"),
    ("6-reports", "Go deeper with\nBite Plus", "Reports, weekday goals and CSV export"),
]

/// Portrait screenshot sets: folder, width, height.
let screenshotSets: [(String, Int, Int)] = [
    ("6.9-inch", 1320, 2868),   // iPhone 6.9" (required)
    ("6.5-inch", 1284, 2778),   // iPhone 6.5"
    ("6.3-inch", 1206, 2622),   // iPhone 6.1"/6.3"
    ("iPad-13-inch", 2064, 2752), // iPad 13"
]

let green1 = NSColor(red: 0.20, green: 0.80, blue: 0.53, alpha: 1)
let green2 = NSColor(red: 0.05, green: 0.52, blue: 0.43, alpha: 1)

func image(_ name: String) -> NSImage { NSImage(contentsOfFile: "\(root)/raw/\(name).png")! }

/// Draws into an opaque RGB canvas (App Store rejects transparency) and saves a PNG.
func render(_ path: String, _ W: Int, _ H: Int, _ draw: (CGFloat, CGFloat) -> Void) {
    let cg = CGContext(data: nil, width: W, height: H, bitsPerComponent: 8, bytesPerRow: 0,
                       space: CGColorSpace(name: CGColorSpace.sRGB)!,
                       bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    NSGraphicsContext.current = NSGraphicsContext(cgContext: cg, flipped: false)
    NSGradient(starting: green1, ending: green2)!.draw(in: NSRect(x: 0, y: 0, width: W, height: H), angle: -90)
    draw(CGFloat(W), CGFloat(H))
    NSGraphicsContext.current = nil
    let png = NSBitmapImageRep(cgImage: cg.makeImage()!).representation(using: .png, properties: [:])!
    try! png.write(to: URL(fileURLWithPath: path))
}

/// A screenshot inside a rounded phone frame with a soft shadow.
func drawPhone(_ shot: NSImage, in rect: NSRect, scale s: CGFloat) {
    let radius = rect.width * 0.081
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow(); shadow.shadowBlurRadius = 60 * s
    shadow.shadowOffset = NSSize(width: 0, height: -20 * s)
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.35); shadow.set()
    NSColor.white.setFill()
    NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
    NSGraphicsContext.restoreGraphicsState()
    NSGraphicsContext.saveGraphicsState()
    NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).addClip()
    shot.draw(in: rect)
    NSGraphicsContext.restoreGraphicsState()
    NSColor.black.withAlphaComponent(0.85).setStroke()
    let bezel = NSBezierPath(roundedRect: rect.insetBy(dx: -6 * s, dy: -6 * s),
                             xRadius: radius + 6 * s, yRadius: radius + 6 * s)
    bezel.lineWidth = 14 * s
    bezel.stroke()
}

func text(_ string: String, size: CGFloat, weight: NSFont.Weight, alpha: CGFloat = 1,
          align: NSTextAlignment = .center) -> NSAttributedString {
    let para = NSMutableParagraphStyle(); para.alignment = align; para.lineSpacing = size * 0.06
    return NSAttributedString(string: string, attributes: [
        .font: NSFont.systemFont(ofSize: size, weight: weight),
        .foregroundColor: NSColor.white.withAlphaComponent(alpha),
        .paragraphStyle: para])
}

// MARK: - Portrait screenshot sets

for (folder, W, H) in screenshotSets {
    try? FileManager.default.createDirectory(atPath: "\(root)/\(folder)", withIntermediateDirectories: true)
    for (name, title, subtitle) in captions {
        render("\(root)/\(folder)/\(name).png", W, H) { w, h in
            // Scale type to the narrower dimension so iPad text isn't oversized.
            let s = min(w / 1320, h / 2868)
            let top = h - 120 * s
            text(title, size: 104 * s, weight: .heavy)
                .draw(in: NSRect(x: 60 * s, y: top - 280 * s, width: w - 120 * s, height: 280 * s))
            text(subtitle, size: 50 * s, weight: .medium, alpha: 0.88)
                .draw(in: NSRect(x: 80 * s, y: top - 400 * s, width: w - 160 * s, height: 110 * s))

            let shot = image(name)
            let aspect = shot.size.height / shot.size.width
            // Fill the width on phones; on iPad, fit by height and let it bleed off the bottom a bit.
            var shotW = 1060 * (w / 1320)
            let maxH = h - (480 * s) + 200 * s
            if shotW * aspect > maxH { shotW = maxH / aspect }
            let shotH = shotW * aspect
            let rect = NSRect(x: (w - shotW) / 2, y: top - 480 * s - shotH, width: shotW, height: shotH)
            drawPhone(shot, in: rect, scale: s)
        }
    }
}

// MARK: - Promotional artwork (header + search results)

func banner(_ path: String, _ W: Int, _ H: Int, headline: String, tagline: String, shots: [String]) {
    render(path, W, H) { w, h in
        // Scale by whichever side is tighter so text fits on wide (16:9, 7:3) and 3:2 canvases.
        let s = min(h / 1646, w / 2930)
        // Keep everything inside a centered safe area (Apple may crop edges on some layouts).
        let safe = NSRect(x: w * 0.08, y: h * 0.10, width: w * 0.84, height: h * 0.80)

        // Left: icon, name, tagline.
        let icon = NSImage(contentsOfFile: "\(root)/../../Bite/Assets.xcassets/AppIcon.appiconset/AppIcon.png")!
        let iconSize = 260 * s
        let leftX = safe.minX
        let midY = safe.midY
        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(roundedRect: NSRect(x: leftX, y: midY + 120 * s, width: iconSize, height: iconSize),
                     xRadius: iconSize * 0.225, yRadius: iconSize * 0.225).addClip()
        icon.draw(in: NSRect(x: leftX, y: midY + 120 * s, width: iconSize, height: iconSize))
        NSGraphicsContext.restoreGraphicsState()
        text(headline, size: 170 * s, weight: .heavy, align: .left)
            .draw(in: NSRect(x: leftX, y: midY - 160 * s, width: safe.width * 0.52, height: 260 * s))
        text(tagline, size: 64 * s, weight: .medium, alpha: 0.9, align: .left)
            .draw(in: NSRect(x: leftX, y: midY - 420 * s, width: safe.width * 0.5, height: 240 * s))

        // Right: fanned phones.
        // Phones live in the right ~55% of the safe area; size them to fit both ways.
        var phoneH = safe.height * 1.05
        var phoneW = phoneH / 2868 * 1320
        if phoneW * 2.25 > safe.width * 0.56 {
            phoneW = safe.width * 0.56 / 2.25
            phoneH = phoneW / 1320 * 2868
        }
        let baseX = safe.maxX - phoneW * 2.25
        for (i, name) in shots.enumerated() {
            let x = baseX + CGFloat(i) * phoneW * 0.62
            let y = safe.midY - phoneH * 0.52 + CGFloat(i == 1 ? 1 : 0) * phoneH * 0.06
            drawPhone(image(name), in: NSRect(x: x, y: y, width: phoneW, height: phoneH), scale: s * 0.6)
        }
    }
}

let promo = "\(root)/Promotional"
try? FileManager.default.createDirectory(atPath: promo, withIntermediateDirectories: true)
banner("\(promo)/header-5244x2950.png", 5244, 2950,
       headline: "Bite", tagline: "Calories, macros and progress.\nEvery tool, free.",
       shots: ["2-diary", "1-dashboard", "5-progress"])
for (W, H) in [(3840, 2560), (1920, 1280)] {
    banner("\(promo)/header-\(W)x\(H).png", W, H,
           headline: "Bite", tagline: "Calories, macros and progress.\nEvery tool, free.",
           shots: ["2-diary", "1-dashboard", "5-progress"])
}
for (W, H) in [(5244, 2950), (3840, 2560), (1920, 1280)] {
    banner("\(promo)/search-results-\(W)x\(H).png", W, H,
           headline: "Bite", tagline: "The calm calorie counter.\nNo ads. No accounts.",
           shots: ["2-diary", "1-dashboard", "5-progress"])
}
print("done")
