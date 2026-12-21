import AppKit

enum PopupTracker {
    static func snapshot() -> [PopupWindow] {
        let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly,.excludeDesktopElements],kCGNullWindowID) as? [[String:Any]] ?? []
        return windows.compactMap { row in
            guard let pid = row[kCGWindowOwnerPID as String] as? pid_t, pid != getpid(),
                  let number = row[kCGWindowNumber as String] as? Int,
                  let layer = row[kCGWindowLayer as String] as? Int, layer >= 0,
                  let bounds = row[kCGWindowBounds as String] as? NSDictionary,
                  let frame = CGRect(dictionaryRepresentation:bounds) else { return nil }
            return PopupWindow(number:number,pid:pid,layer:layer,frame:frame)
        }
    }
    static var displays: [CGRect] {
        NSScreen.screens.compactMap { screen in
            (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? UInt32).map(CGDisplayBounds)
        }
    }
    static func owners(_ id: String) -> Set<pid_t> {
        let list = NSWorkspace.shared.runningApplications
        let ids: Set<String> = id.hasPrefix("system.") ? ["com.apple.controlcenter","com.apple.MenuBarAgent","com.apple.TextInputMenuAgent"] : [id]
        let roots = Set(list.compactMap { app -> String? in
            guard let key = app.bundleIdentifier, ids.contains(key), let path = app.bundleURL?.path else { return nil }
            if let marker = path.range(of:".app/Contents/") { return String(path[..<marker.lowerBound]) + ".app" }
            return path
        })
        return Set(list.compactMap { app in
            if let key = app.bundleIdentifier, ids.contains(key) { return app.processIdentifier }
            guard let path = app.bundleURL?.path,
                  roots.contains(where:{ path == $0 || path.hasPrefix($0 + "/Contents/") }) else { return nil }
            return app.processIdentifier
        })
    }
}
