import AppKit
import Foundation

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let resources = root.appendingPathComponent("Resources", isDirectory: true)
let iconset = resources.appendingPathComponent("AppIcon.iconset", isDirectory: true)
let output = resources.appendingPathComponent("AppIcon.icns")

try? FileManager.default.removeItem(at: iconset)
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)

struct IconImage {
    let name: String
    let pixels: Int
}

let images = [
    IconImage(name: "icon_16x16.png", pixels: 16),
    IconImage(name: "icon_16x16@2x.png", pixels: 32),
    IconImage(name: "icon_32x32.png", pixels: 32),
    IconImage(name: "icon_32x32@2x.png", pixels: 64),
    IconImage(name: "icon_128x128.png", pixels: 128),
    IconImage(name: "icon_128x128@2x.png", pixels: 256),
    IconImage(name: "icon_256x256.png", pixels: 256),
    IconImage(name: "icon_256x256@2x.png", pixels: 512),
    IconImage(name: "icon_512x512.png", pixels: 512),
    IconImage(name: "icon_512x512@2x.png", pixels: 1024)
]

func drawIcon(size: Int) -> NSImage {
    let image = NSImage(size: NSSize(width: size, height: size))
    image.lockFocus()

    let rect = NSRect(x: 0, y: 0, width: size, height: size)
    let radius = CGFloat(size) * 0.22
    let path = NSBezierPath(roundedRect: rect.insetBy(dx: CGFloat(size) * 0.04, dy: CGFloat(size) * 0.04), xRadius: radius, yRadius: radius)
    NSColor(calibratedRed: 0.06, green: 0.07, blue: 0.08, alpha: 1).setFill()
    path.fill()

    let topColor = NSColor(calibratedRed: 0.13, green: 0.41, blue: 0.35, alpha: 1)
    let bottomColor = NSColor(calibratedRed: 0.07, green: 0.13, blue: 0.15, alpha: 1)
    NSGradient(starting: topColor, ending: bottomColor)?.draw(in: path, angle: 90)

    let center = NSPoint(x: rect.midX, y: rect.midY)
    let ringRadius = CGFloat(size) * 0.30
    let ringRect = NSRect(
        x: center.x - ringRadius,
        y: center.y - ringRadius,
        width: ringRadius * 2,
        height: ringRadius * 2
    )
    let ring = NSBezierPath(ovalIn: ringRect)
    ring.lineWidth = max(2, CGFloat(size) * 0.055)
    NSColor(calibratedRed: 0.86, green: 0.97, blue: 0.83, alpha: 1).setStroke()
    ring.stroke()

    let dotRadius = CGFloat(size) * 0.075
    let dotRect = NSRect(
        x: center.x - dotRadius,
        y: center.y - dotRadius,
        width: dotRadius * 2,
        height: dotRadius * 2
    )
    NSColor(calibratedRed: 1.0, green: 0.77, blue: 0.31, alpha: 1).setFill()
    NSBezierPath(ovalIn: dotRect).fill()

    let rayCount = 8
    for index in 0..<rayCount {
        let angle = (CGFloat(index) / CGFloat(rayCount)) * CGFloat.pi * 2
        let inner = CGFloat(size) * 0.39
        let outer = CGFloat(size) * 0.44
        let start = NSPoint(x: center.x + cos(angle) * inner, y: center.y + sin(angle) * inner)
        let end = NSPoint(x: center.x + cos(angle) * outer, y: center.y + sin(angle) * outer)
        let ray = NSBezierPath()
        ray.move(to: start)
        ray.line(to: end)
        ray.lineCapStyle = .round
        ray.lineWidth = max(1.5, CGFloat(size) * 0.028)
        NSColor(calibratedRed: 0.86, green: 0.97, blue: 0.83, alpha: 0.82).setStroke()
        ray.stroke()
    }

    image.unlockFocus()
    return image
}

for item in images {
    let image = drawIcon(size: item.pixels)
    guard let tiff = image.tiffRepresentation,
          let bitmap = NSBitmapImageRep(data: tiff),
          let png = bitmap.representation(using: .png, properties: [:]) else {
        throw NSError(domain: "Icon", code: 1)
    }

    try png.write(to: iconset.appendingPathComponent(item.name))
}

let process = Process()
process.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
process.arguments = ["-c", "icns", iconset.path, "-o", output.path]
try process.run()
process.waitUntilExit()

guard process.terminationStatus == 0 else {
    throw NSError(domain: "Icon", code: Int(process.terminationStatus))
}

try? FileManager.default.removeItem(at: iconset)
print(output.path)
