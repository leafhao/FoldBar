import AppKit

extension DeviceActivity {
    // The system may already show the device glyph. Keep a single, fixed-width arrow.
    func statusImage(expanded: Bool, warning: Bool = false) -> NSImage? {
        let name = warning ? "exclamationmark.triangle" : (expanded ? "chevron.up" : "chevron.down")
        guard let symbol = NSImage(systemSymbolName:name, accessibilityDescription:"FoldBar")?
            .withSymbolConfiguration(.init(pointSize:13,weight:.bold)) else { return nil }
        guard active, !warning else { return symbol }

        let image = NSImage(size:symbol.size, flipped:false) { rect in
            symbol.draw(in:rect, from:.zero, operation:.copy, fraction:1)
            let split = microphone && camera
            let (left, right) = rect.divided(atDistance:rect.width / 2, from:.minXEdge)
            if microphone {
                NSColor.systemOrange.setFill()
                (split ? left : rect).fill(using:.sourceAtop)
            }
            if camera {
                NSColor.systemGreen.setFill()
                (split ? right : rect).fill(using:.sourceAtop)
            }
            return true
        }
        image.isTemplate = false
        return image
    }
}
