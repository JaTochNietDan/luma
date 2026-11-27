import AppKit
let size = 1024
let image = NSImage(size: NSSize(width: size, height: size))
image.lockFocus()
let rect = NSRect(x: 60, y: 60, width: 904, height: 904)
let shape = NSBezierPath(roundedRect: rect, xRadius: 215, yRadius: 215)
NSGradient(starting: NSColor(calibratedRed: 0.52, green: 0.40, blue: 0.98, alpha: 1), ending: NSColor(calibratedRed: 0.19, green: 0.13, blue: 0.48, alpha: 1))!.draw(in: shape, angle: -70)
let star = NSBezierPath()
star.move(to: NSPoint(x: 512, y: 790))
star.curve(to: NSPoint(x: 790, y: 512), controlPoint1: NSPoint(x: 555, y: 580), controlPoint2: NSPoint(x: 580, y: 555))
star.curve(to: NSPoint(x: 512, y: 234), controlPoint1: NSPoint(x: 580, y: 469), controlPoint2: NSPoint(x: 555, y: 444))
star.curve(to: NSPoint(x: 234, y: 512), controlPoint1: NSPoint(x: 469, y: 444), controlPoint2: NSPoint(x: 444, y: 469))
star.curve(to: NSPoint(x: 512, y: 790), controlPoint1: NSPoint(x: 444, y: 555), controlPoint2: NSPoint(x: 469, y: 580))
star.close(); NSColor.white.setFill(); star.fill()
image.unlockFocus()
let rep = NSBitmapImageRep(data: image.tiffRepresentation!)!
try rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
