import AppKit

extension DeviceActivity {
    // Keep both glyphs in the same clickable item as the chevron. Only
    // the device glyphs are tinted, so AppKit can adapt the chevron itself.
    var symbols: NSAttributedString {
        let title = NSMutableAttributedString()
        func append(_ name: String, color: NSColor, width: CGFloat) {
            guard let symbol = NSImage(systemSymbolName:name, accessibilityDescription:nil)?
                .withSymbolConfiguration(.init(pointSize:12,weight:.semibold)) else { return }
            let size = NSSize(width:width,height:15)
            let icon = NSImage(size:size, flipped:false) { rect in
                let factor = min(rect.width / symbol.size.width, rect.height / symbol.size.height)
                let w = symbol.size.width * factor, h = symbol.size.height * factor
                symbol.draw(in:CGRect(x:(rect.width-w)/2,y:(rect.height-h)/2,width:w,height:h))
                color.setFill()
                rect.fill(using:.sourceAtop)
                return true
            }
            let attachment = NSTextAttachment()
            attachment.image = icon
            attachment.bounds = CGRect(x:0,y:-3,width:width,height:15)
            if title.length > 0 { title.append(NSAttributedString(string:" ")) }
            title.append(NSAttributedString(attachment:attachment))
        }
        if microphone { append("mic.fill",color:.systemOrange,width:11) }
        if camera { append("video.fill",color:.systemGreen,width:15) }
        return title
    }
}
