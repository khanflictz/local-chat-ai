// Draws the icon: a cream speech bubble with three dots on deep teal. Usage: icon OUT.iconset
import AppKit

func rgb(_ h: Int, _ a: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat(h >> 16 & 255) / 255, green: CGFloat(h >> 8 & 255) / 255, blue: CGFloat(h & 255) / 255, alpha: a)
}
let out = CommandLine.arguments[1]
let space = CGColorSpace(name: CGColorSpace.sRGB)!
for point in [16, 32, 128, 256, 512] {
    for multiple in [1, 2] {
        let px = point * multiple
        let c = CGContext(
            data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0, space: space,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        let k = CGFloat(px) / 1024
        c.scaleBy(x: k, y: k)
        let tile = CGPath(roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824), cornerWidth: 186, cornerHeight: 186, transform: nil)
        c.saveGState()
        c.setShadow(offset: CGSize(width: 0, height: -12 * k), blur: 26 * k, color: CGColor(gray: 0, alpha: 0.3))
        c.addPath(tile)
        c.setFillColor(rgb(0x0B4A45))
        c.fillPath()
        c.restoreGState()
        c.saveGState()
        c.addPath(tile)
        c.clip()
        c.drawLinearGradient(
            CGGradient(colorsSpace: space, colors: [rgb(0x1FA08F), rgb(0x0F6E66), rgb(0x0A413D)] as CFArray, locations: [0, 0.5, 1])!,
            start: CGPoint(x: 300, y: 924), end: CGPoint(x: 724, y: 100), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        c.restoreGState()
        let b = CGMutablePath()
        b.addRoundedRect(in: CGRect(x: 244, y: 366, width: 536, height: 392), cornerWidth: 150, cornerHeight: 150)
        let tail = CGMutablePath()
        tail.move(to: CGPoint(x: 330, y: 440))
        tail.addQuadCurve(to: CGPoint(x: 276, y: 262), control: CGPoint(x: 334, y: 330))
        tail.addQuadCurve(to: CGPoint(x: 520, y: 372), control: CGPoint(x: 420, y: 276))
        tail.closeSubpath()
        let shape = b.union(tail)
        c.saveGState()
        c.setShadow(offset: CGSize(width: 0, height: -14 * k), blur: 34 * k, color: CGColor(gray: 0, alpha: 0.28))
        c.addPath(shape)
        c.setFillColor(rgb(0xFBF7EC))
        c.fillPath()
        c.restoreGState()
        for (i, color) in [0x0F6E66, 0x1FA08F, 0xF0905A].enumerated() {
            c.setFillColor(rgb(color))
            c.fillEllipse(in: CGRect(x: 352 + CGFloat(i) * 121, y: 523, width: 78, height: 78))
        }
        try! NSBitmapImageRep(cgImage: c.makeImage()!).representation(using: .png, properties: [:])!.write(
            to: URL(fileURLWithPath: "\(out)/icon_\(point)x\(point)\(multiple==2 ? "@2x":"").png"))
    }
}
