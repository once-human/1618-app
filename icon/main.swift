import AppKit
// Draws the app icon: swift icon/main.swift <out.png>
let s = 1024
let c = CGContext(data: nil, width: s, height: s, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
c.setFillColor(CGColor(red: 0.08, green: 0.08, blue: 0.075, alpha: 1)); c.fill(CGRect(x: 0, y: 0, width: s, height: s))
let font = NSFont(name: "NewYork-Regular", size: 340) ?? NSFont(descriptor: NSFont.systemFont(ofSize: 340).fontDescriptor.withDesign(.serif)!, size: 340)!
let t = NSAttributedString(string: "1618", attributes: [.font: font, .kern: -14, .foregroundColor: NSColor(red: 0.95, green: 0.93, blue: 0.88, alpha: 1)])
let line = CTLineCreateWithAttributedString(t), b = CTLineGetImageBounds(line, c)
c.textPosition = CGPoint(x: 512 - b.midX, y: 512 - b.midY); CTLineDraw(line, c)
try NSBitmapImageRep(cgImage: c.makeImage()!).representation(using: .png, properties: [:])!.write(to: URL(filePath: CommandLine.arguments[1]))
