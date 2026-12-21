import AppKit

// Optional Accessibility integration. Only walk the system menu bar, stopping at
// each embedded application's root. Never inspect its windows or menu contents.
enum MenuReader {
    private static func read(_ element: AXUIElement, _ key: String) -> CFTypeRef? {
        var result: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, key as CFString, &result) == .success else { return nil }
        return result
    }
    private static func children(_ element: AXUIElement) -> [AXUIElement] {
        read(element, kAXChildrenAttribute) as? [AXUIElement] ?? []
    }
    private static func position(_ node: AXUIElement) -> CGPoint? {
        guard let v = read(node,kAXPositionAttribute), CFGetTypeID(v) == AXValueGetTypeID() else { return nil }
        var p = CGPoint.zero
        return AXValueGetValue(v as! AXValue, .cgPoint, &p) ? p : nil
    }
    struct Snapshot {
        var bundles = Set<String>()
        var groups: [String: CGFloat] = [:]
    }
    static func snapshot() -> Snapshot {
        var result = Snapshot()
        guard AXIsProcessTrusted(),
              let pid = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.MenuBarAgent").first?.processIdentifier else { return result }
        let agent = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(agent, 0.25)
        var widest: CGFloat = 0
        for window in children(agent) where read(window, kAXRoleAttribute) as? String == "AXWindow" {
            var positions: [String: CGFloat] = [:]
            var overflow = false
            for group in children(window) {
                guard let point = position(group) else { continue }
                let name = read(group, kAXIdentifierAttribute) as? String
                if name?.hasPrefix("menu-bar-overflow-indicator") == true {
                    overflow = true
                    continue
                }
                for node in children(group) {
                    var owner: pid_t = 0
                    guard AXUIElementGetPid(node, &owner) == .success, owner > 0, owner != pid,
                          let id = NSRunningApplication(processIdentifier: owner)?.bundleIdentifier else { continue }
                    result.bundles.insert(id)
                    positions[id] = max(point.x, positions[id] ?? -.infinity)
                }
            }
            if !overflow, let hi = positions.values.max(), let lo = positions.values.min(),
               hi - lo > widest, positions[Bundle.main.bundleIdentifier ?? ""] != nil {
                widest = hi - lo
                result.groups = positions
            }
        }
        return result
    }
}

struct Entry: Identifiable {
    let id: String
    let name: String
    let image: NSImage?
    var system: Bool { id.hasPrefix("system.") }
    static func catalog(known: Set<String>, selected: Set<String>) -> [Entry] {
        var rows: [String:Entry] = [:]
        let own = Bundle.main.bundleIdentifier
        for app in NSWorkspace.shared.runningApplications {
            guard let id = app.bundleIdentifier, let url = app.bundleURL, id != own,
                  !Policy.protected.contains(id), rows[id] == nil else { continue }
            let helper = url.path.contains(".app/Contents/")
            if !known.contains(id) && !selected.contains(id) {
                guard !id.hasPrefix("com.apple."), !helper, url.pathExtension == "app",
                      app.activationPolicy != .prohibited else { continue }
            }
            let root = URL(fileURLWithPath: url.path.components(separatedBy: ".app/")[0] + (helper ? ".app" : ""))
            let parent = helper ? Bundle(url:root)?.bundleIdentifier : nil
            let host = parent.flatMap { NSRunningApplication.runningApplications(withBundleIdentifier:$0).first }
            let label = helper && (app.localizedName ?? "").localizedCaseInsensitiveContains("helper")
                ? host?.localizedName ?? app.localizedName : app.localizedName
            rows[id] = Entry(id: id, name: label ?? url.deletingPathExtension().lastPathComponent,
                             image: label == host?.localizedName ? host?.icon ?? app.icon : app.icon)
        }
        let symbols = [0:"battery.100percent",1:"wave.3.right",3:"display",4:"keyboard",5:"speaker.wave.2.fill",6:"wifi",7:"rectangle.on.rectangle"]
        for (n, title) in Policy.systemItems {
            let key = "system.\(n)"
            rows[key] = Entry(id:key, name:title, image:NSImage(systemSymbolName:symbols[n]!, accessibilityDescription:title))
        }
        for id in selected.union(known) where rows[id] == nil && id != own && !Policy.protected.contains(id) {
            let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier:id)
            guard selected.contains(id) || url != nil else { continue }
            rows[id] = Entry(id:id, name:url?.deletingPathExtension().lastPathComponent ?? id,
                            image:url.map { NSWorkspace.shared.icon(forFile:$0.path) })
        }
        return rows.values.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
}

extension MenuReader {
    private static let extras = [
        "system.0":["battery"], "system.1":["bluetooth"], "system.3":["display","displays"],
        "system.4":["keyboard"], "system.5":["sound","volume"], "system.6":["wifi"],
        "system.7":["screen-mirroring","screenmirroring"]
    ]
    // Only issue an action on a matching menu extra, never a coordinate or
    // an arbitrary child of an app's main menu. A menu may block AX until dismissed.
    static func press(_ id: String, context: Bool) -> Bool {
        guard AXIsProcessTrusted(),
              let pid = NSRunningApplication.runningApplications(withBundleIdentifier:"com.apple.MenuBarAgent").first?.processIdentifier else { return false }
        let root = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(root, 0.15)
        var matches = [AXUIElement]()
        var clients = Set<pid_t>()
        for window in children(root) where read(window,kAXRoleAttribute) as? String == "AXWindow" {
            for group in children(window) {
                for node in children(group) {
                    var owner: pid_t = 0
                    guard AXUIElementGetPid(node, &owner) == .success else { continue }
                    if owner == pid, let suffixes = extras[id] {
                        for extra in children(node) {
                            if let key = read(extra,kAXIdentifierAttribute) as? String,
                               suffixes.contains(where:{ "com.apple.menuextra." + $0 == key.lowercased() }) {
                                matches.append(extra)
                            }
                        }
                    } else if owner != pid, NSRunningApplication(processIdentifier:owner)?.bundleIdentifier == id {
                        clients.insert(owner)
                        if let role = read(node,kAXRoleAttribute) as? String, ["AXButton","AXMenuBarItem"].contains(role) {
                            matches.append(node)
                        }
                    }
                }
            }
        }
        for client in clients {
            let app = AXUIElementCreateApplication(client)
            AXUIElementSetMessagingTimeout(app,0.15)
            if let bar = read(app,"AXExtrasMenuBar"), CFGetTypeID(bar) == AXUIElementGetTypeID() {
                matches.append(contentsOf:children(bar as! AXUIElement))
            }
        }
        for element in matches {
            AXUIElementSetMessagingTimeout(element,0.25)
            let action = context ? kAXShowMenuAction : kAXPressAction
            let result = AXUIElementPerformAction(element,action as CFString)
            if result == .success || result == .cannotComplete { return true }
        }
        return false
    }
}
