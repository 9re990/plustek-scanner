import AppKit

let canvas = 512
let scale = CGFloat(canvas) / 1024

func scaled(_ value: CGFloat) -> CGFloat { value * scale }

guard let bitmap = NSBitmapImageRep(
    bitmapDataPlanes: nil,
    pixelsWide: canvas,
    pixelsHigh: canvas,
    bitsPerSample: 8,
    samplesPerPixel: 4,
    hasAlpha: true,
    isPlanar: false,
    colorSpaceName: .deviceRGB,
    bytesPerRow: 0,
    bitsPerPixel: 0
) else {
    fputs("failed to create bitmap\n", stderr)
    exit(1)
}
bitmap.size = NSSize(width: canvas, height: canvas)

NSGraphicsContext.saveGraphicsState()
guard let graphics = NSGraphicsContext(bitmapImageRep: bitmap) else {
    fputs("missing graphics context\n", stderr)
    exit(1)
}
NSGraphicsContext.current = graphics
let context = graphics.cgContext

context.setAllowsAntialiasing(true)
context.setShouldAntialias(true)
context.interpolationQuality = .high
context.clear(CGRect(x: 0, y: 0, width: canvas, height: canvas))

// macOS icon body on a 1024 canvas: 824×824 squircle inset by 100 px.
// Coordinates below are in AppKit's bottom-left space after scaling.
let squircle = CGMutablePath()
squircle.move(to: CGPoint(x: scaled(512), y: scaled(924)))
squircle.addCurve(to: CGPoint(x: scaled(763.8), y: scaled(899.4)),
                  control1: CGPoint(x: scaled(640.4), y: scaled(924)),
                  control2: CGPoint(x: scaled(704.6), y: scaled(924)))
squircle.addCurve(to: CGPoint(x: scaled(899.4), y: scaled(763.8)),
                  control1: CGPoint(x: scaled(823.0), y: scaled(874.8)),
                  control2: CGPoint(x: scaled(874.8), y: scaled(823.0)))
squircle.addCurve(to: CGPoint(x: scaled(924), y: scaled(512)),
                  control1: CGPoint(x: scaled(924), y: scaled(704.6)),
                  control2: CGPoint(x: scaled(924), y: scaled(640.4)))
squircle.addCurve(to: CGPoint(x: scaled(899.4), y: scaled(260.2)),
                  control1: CGPoint(x: scaled(924), y: scaled(383.6)),
                  control2: CGPoint(x: scaled(924), y: scaled(319.4)))
squircle.addCurve(to: CGPoint(x: scaled(763.8), y: scaled(124.6)),
                  control1: CGPoint(x: scaled(874.8), y: scaled(201.0)),
                  control2: CGPoint(x: scaled(823.0), y: scaled(149.2)))
squircle.addCurve(to: CGPoint(x: scaled(512), y: scaled(100)),
                  control1: CGPoint(x: scaled(704.6), y: scaled(100)),
                  control2: CGPoint(x: scaled(640.4), y: scaled(100)))
squircle.addCurve(to: CGPoint(x: scaled(260.2), y: scaled(124.6)),
                  control1: CGPoint(x: scaled(383.6), y: scaled(100)),
                  control2: CGPoint(x: scaled(319.4), y: scaled(100)))
squircle.addCurve(to: CGPoint(x: scaled(124.6), y: scaled(260.2)),
                  control1: CGPoint(x: scaled(201.0), y: scaled(149.2)),
                  control2: CGPoint(x: scaled(149.2), y: scaled(201.0)))
squircle.addCurve(to: CGPoint(x: scaled(100), y: scaled(512)),
                  control1: CGPoint(x: scaled(100), y: scaled(319.4)),
                  control2: CGPoint(x: scaled(100), y: scaled(383.6)))
squircle.addCurve(to: CGPoint(x: scaled(124.6), y: scaled(763.8)),
                  control1: CGPoint(x: scaled(100), y: scaled(640.4)),
                  control2: CGPoint(x: scaled(100), y: scaled(704.6)))
squircle.addCurve(to: CGPoint(x: scaled(260.2), y: scaled(899.4)),
                  control1: CGPoint(x: scaled(149.2), y: scaled(823.0)),
                  control2: CGPoint(x: scaled(201.0), y: scaled(874.8)))
squircle.addCurve(to: CGPoint(x: scaled(512), y: scaled(924)),
                  control1: CGPoint(x: scaled(319.4), y: scaled(924)),
                  control2: CGPoint(x: scaled(383.6), y: scaled(924)))
squircle.closeSubpath()

context.saveGState()
context.addPath(squircle)
context.clip()

let background = CGGradient(
    colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
    colors: [
        CGColor(srgbRed: 0.20, green: 0.24, blue: 0.28, alpha: 1),
        CGColor(srgbRed: 0.09, green: 0.11, blue: 0.13, alpha: 1)
    ] as CFArray,
    locations: [0, 1]
)!
context.drawLinearGradient(
    background,
    start: CGPoint(x: 256, y: 462),
    end: CGPoint(x: 256, y: 50),
    options: []
)

// Centered 35 mm film strip. Large shapes stay readable at Dock sizes.
let strip = CGRect(x: 168, y: 108, width: 176, height: 296)
let stripPath = CGPath(roundedRect: strip, cornerWidth: 22, cornerHeight: 22, transform: nil)
context.setFillColor(CGColor(srgbRed: 0.07, green: 0.07, blue: 0.08, alpha: 1))
context.addPath(stripPath)
context.fillPath()

let frame = CGRect(x: 198, y: 168, width: 116, height: 176)
let framePath = CGPath(roundedRect: frame, cornerWidth: 8, cornerHeight: 8, transform: nil)
context.saveGState()
context.addPath(framePath)
context.clip()
let film = CGGradient(
    colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
    colors: [
        CGColor(srgbRed: 0.98, green: 0.72, blue: 0.32, alpha: 1),
        CGColor(srgbRed: 0.86, green: 0.38, blue: 0.16, alpha: 1)
    ] as CFArray,
    locations: [0, 1]
)!
context.drawLinearGradient(
    film,
    start: CGPoint(x: frame.midX, y: frame.maxY),
    end: CGPoint(x: frame.midX, y: frame.minY),
    options: []
)

// Simple landscape inside the frame: sky band, hill, and sun. No photograph, no text.
context.setFillColor(CGColor(srgbRed: 0.99, green: 0.86, blue: 0.55, alpha: 1))
context.fillEllipse(in: CGRect(x: 252, y: 286, width: 28, height: 28))

context.setFillColor(CGColor(srgbRed: 0.55, green: 0.22, blue: 0.12, alpha: 1))
let hill = CGMutablePath()
hill.move(to: CGPoint(x: frame.minX, y: frame.minY))
hill.addLine(to: CGPoint(x: frame.minX, y: 214))
hill.addCurve(to: CGPoint(x: 248, y: 236),
              control1: CGPoint(x: 214, y: 228),
              control2: CGPoint(x: 228, y: 242))
hill.addCurve(to: CGPoint(x: frame.maxX, y: 206),
              control1: CGPoint(x: 274, y: 228),
              control2: CGPoint(x: 292, y: 198))
hill.addLine(to: CGPoint(x: frame.maxX, y: frame.minY))
hill.closeSubpath()
context.addPath(hill)
context.fillPath()
context.restoreGState()

func sprocket(x: CGFloat, y: CGFloat) {
    let hole = CGRect(x: x, y: y, width: 16, height: 22)
    context.setFillColor(CGColor(srgbRed: 0.93, green: 0.90, blue: 0.84, alpha: 1))
    context.addPath(CGPath(roundedRect: hole, cornerWidth: 4, cornerHeight: 4, transform: nil))
    context.fillPath()
}

for index in 0..<4 {
    let y = 132 + CGFloat(index) * 68
    sprocket(x: 176, y: y)
    sprocket(x: 320, y: y)
}

context.restoreGState()
NSGraphicsContext.restoreGraphicsState()

guard let png = bitmap.representation(using: .png, properties: [:]) else {
    fputs("failed to encode icon\n", stderr)
    exit(1)
}

let output = URL(fileURLWithPath: CommandLine.arguments.count > 1
    ? CommandLine.arguments[1]
    : "AppIcon-512.png")
try png.write(to: output)
print(output.path)
