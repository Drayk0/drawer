import AppKit

// Icône 1024 px : carré arrondi graphite, tiroir blanc d'où dépassent deux fiches.
// Dessinée à la main : la licence des SF Symbols d'Apple ne permet pas d'en faire une icône d'appli.
let px = 1024
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8,
                           samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                           bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
let graphite = NSColor(srgbRed: 0.13, green: 0.14, blue: 0.16, alpha: 1)
graphite.setFill()
NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 185, yRadius: 185).fill()

func bar(width w: CGFloat, y: CGFloat, height h: CGFloat, radius r: CGFloat, _ color: NSColor) {
    color.setFill()
    NSBezierPath(roundedRect: NSRect(x: (CGFloat(px) - w) / 2, y: y, width: w, height: h), xRadius: r, yRadius: r).fill()
}
bar(width: 340, y: 655, height: 72, radius: 26, NSColor.white.withAlphaComponent(0.45)) // fiche du fond
bar(width: 440, y: 557, height: 72, radius: 26, NSColor.white.withAlphaComponent(0.75)) // fiche du milieu
bar(width: 540, y: 297, height: 234, radius: 54, .white)                                // façade du tiroir
bar(width: 160, y: 396, height: 36, radius: 18, graphite)                               // poignée
NSGraphicsContext.restoreGraphicsState()
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
