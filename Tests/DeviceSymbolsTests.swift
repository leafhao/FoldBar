import AppKit

@main
struct DeviceSymbolsTests {
    @MainActor static func main() {
        _ = NSApplication.shared
        for expanded in [false, true] {
            let idle = DeviceActivity().statusImage(expanded:expanded)!
            precondition(idle.isTemplate)
            for state in [DeviceActivity(microphone:true), DeviceActivity(camera:true),
                          DeviceActivity(microphone:true, camera:true)] {
                let arrow = state.statusImage(expanded:expanded)!
                precondition(arrow.size == idle.size && !arrow.isTemplate)
                precondition(state.statusImage(expanded:expanded, warning:true)!.isTemplate)
                let pixels = NSBitmapImageRep(data:arrow.tiffRepresentation!)!
                // Only sample opaque pixels away from the join of the two halves.
                for left in [true, false] {
                    var count = 0
                    for x in 0..<pixels.pixelsWide where left ? x < pixels.pixelsWide / 3 : x >= pixels.pixelsWide * 2 / 3 {
                        for y in 0..<pixels.pixelsHigh {
                            guard let color = pixels.colorAt(x:x, y:y)?.usingColorSpace(.sRGB),
                                  color.alphaComponent > 0.9 else { continue }
                            let orange = state.microphone && (left || !state.camera)
                            precondition(orange ? color.redComponent > color.greenComponent :
                                                 color.greenComponent > color.redComponent)
                            count += 1
                        }
                    }
                    precondition(count > 0)
                }
            }
        }
        print("PASS: single fixed-size arrow, microphone, camera, simultaneous use and warnings")
    }
}
