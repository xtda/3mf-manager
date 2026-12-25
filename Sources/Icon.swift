import AppKit

let folder = URL(fileURLWithPath: CommandLine.arguments[1])
let mark = NSImage(contentsOfFile:"Web/mark.svg")!
for side in [16,32,128,256,512] {
    for scale in 1...2 {
        let px = side * scale
        let image = NSBitmapImageRep(bitmapDataPlanes:nil, pixelsWide:px, pixelsHigh:px,
            bitsPerSample:8, samplesPerPixel:4, hasAlpha:true, isPlanar:false,
            colorSpaceName:.deviceRGB, bytesPerRow:0,bitsPerPixel:0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep:image)
        let factor = CGFloat(px) / 1024
        NSGraphicsContext.current!.cgContext.scaleBy(x:factor,y:factor)
        let background = NSBezierPath(roundedRect:NSRect(x:96,y:96,width:832,height:832),xRadius:178,yRadius:178)
        NSColor.white.setFill()
        background.fill()
        NSGradient(starting:NSColor.white,ending:NSColor(red:0.87,green:0.91,blue:1,alpha:1))!.draw(in:background,angle:-90)
        mark.draw(in:NSRect(x:178,y:178,width:668,height:668))
        NSGraphicsContext.restoreGraphicsState()
        let name = "icon_\(side)x\(side)" + (scale == 2 ? "@2x" : "") + ".png"
        try image.representation(using:.png,properties:[:])!.write(to:folder.appendingPathComponent(name))
    }
}
