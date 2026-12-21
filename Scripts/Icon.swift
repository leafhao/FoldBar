import AppKit
let base = URL(fileURLWithPath:CommandLine.arguments[1])
for scale in [1,2] {
    for size in [16,32,128,256,512] {
        let pixels = size*scale
        let rep = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:pixels,pixelsHigh:pixels,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep:rep)
        let ctx = NSGraphicsContext.current!.cgContext
        ctx.scaleBy(x:CGFloat(pixels)/1024,y:CGFloat(pixels)/1024)
        let shape = NSBezierPath(roundedRect:NSRect(x:96,y:96,width:832,height:832),xRadius:194,yRadius:194)
        ctx.saveGState()
        ctx.setShadow(offset:CGSize(width:0,height:-12),blur:24,color:NSColor.black.withAlphaComponent(0.3).cgColor)
        NSColor.systemIndigo.setFill(); shape.fill()
        ctx.restoreGState()
        NSGradient(starting:NSColor(srgbRed:0.12,green:0.23,blue:0.68,alpha:1),ending:NSColor(srgbRed:0.19,green:0.75,blue:0.94,alpha:1))!.draw(in:shape,angle:68)
        let track = NSBezierPath(roundedRect:NSRect(x:219,y:534,width:586,height:221),xRadius:108,yRadius:108)
        NSColor.white.withAlphaComponent(0.95).setFill(); track.fill()
        for x in [346,512,678] {
            NSColor(srgbRed:0.12,green:0.37,blue:0.79,alpha:1).setFill()
            NSBezierPath(ovalIn:NSRect(x:x-51,y:594,width:102,height:102)).fill()
        }
        let arrow = NSBezierPath()
        arrow.move(to:NSPoint(x:362,y:419)); arrow.line(to:NSPoint(x:512,y:295)); arrow.line(to:NSPoint(x:662,y:419))
        arrow.lineCapStyle = .round; arrow.lineJoinStyle = .round; arrow.lineWidth = 81
        NSColor.white.setStroke(); arrow.stroke()
        let suffix = scale == 2 ? "@2x" : ""
        try rep.representation(using:.png,properties:[:])!.write(to:base.appendingPathComponent("icon_\(size)x\(size)\(suffix).png"))
    }
}
