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
    private static func menuFrame(_ node: AXUIElement, on screen: CGRect) -> CGRect? {
        guard let point = position(node), let data = read(node,kAXSizeAttribute),
              CFGetTypeID(data) == AXValueGetTypeID() else { return nil }
        var size = CGSize.zero
        guard AXValueGetValue(data as! AXValue,.cgSize,&size) else { return nil }
        let frame = CGRect(origin:point, size:size)
        return Reveal.isMenuFrame(frame,on:screen) ? frame : nil
    }
    static func isPathRestricted(_ id: String) -> Bool {
        let paths = NSRunningApplication.runningApplications(withBundleIdentifier:id).compactMap {
            ($0.bundleURL ?? $0.executableURL)?.resolvingSymlinksInPath().standardizedFileURL.path
        }
        return Reveal.isPathRestricted(id:id,paths:paths)
    }
    struct Snapshot {
        var bundles = Set<String>()
        var groups: [String: CGFloat] = [:]
    }
    // Only retain selected menu extras, never their text or coordinates. Some
    // hosted AXButtons remain actionable after leaving MenuBarAgent's tree.
    private static let cacheLock = NSLock()
    private static var cached: [String:AXUIElement] = [:]
    private static func remember(_ node: AXUIElement, id: String) {
        cacheLock.withLock { cached[id] = node }
    }
    private static func remembered(_ id: String) -> AXUIElement? {
        guard MenuAccess.allows(id), let node = cacheLock.withLock({ cached[id] }) else { return nil }
        var pid: pid_t = 0
        AXUIElementSetMessagingTimeout(node,0.15)
        guard AXUIElementGetPid(node,&pid) == .success,
              NSRunningApplication(processIdentifier:pid)?.bundleIdentifier == id,
              let role = read(node,kAXRoleAttribute) as? String,
              ["AXButton","AXMenuBarItem"].contains(role) else { return nil }
        return node
    }
    static func prepare(_ selection: Set<String>) {
        cacheLock.withLock { cached = cached.filter { selection.contains($0.key) } }
        guard AXIsProcessTrusted() else { return }
        _ = snapshot(remembering:selection)
        for id in selection where remembered(id) == nil {
            let items = statusItems(id)
            if items.count == 1 { remember(items[0],id:id) }
        }
    }
    static func snapshot(remembering ids: Set<String> = []) -> Snapshot {
        var result = Snapshot()
        guard MenuAccess.allows(MenuAccess.agent),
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
                    if ids.contains(id), MenuAccess.allows(id), let role = read(node,kAXRoleAttribute) as? String,
                       ["AXButton","AXMenuBarItem"].contains(role) {
                        remember(node,id:id)
                    }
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

extension MenuBarOwners {
    static func running() -> Self {
        Self(NSWorkspace.shared.runningApplications.compactMap { app in
            guard let id = app.bundleIdentifier, id.hasSuffix(".menu-bar") || id.hasSuffix(".menubar"),
                  let url = app.bundleURL, let root = enclosingApp(url),
                  let host = Bundle(url:root)?.bundleIdentifier,
                  Bundle(url:url)?.object(forInfoDictionaryKey:"LSUIElement") as? Bool == true else { return nil }
            return (host,id)
        })
    }
}

private func enclosingApp(_ url: URL) -> URL? {
    let path = url.path
    guard let marker = path.range(of:".app/Contents/") else { return nil }
    return URL(fileURLWithPath:String(path[..<marker.lowerBound]) + ".app")
}

struct Entry: Identifiable {
    let id: String
    let name: String
    let image: NSImage?
    var system: Bool { id.hasPrefix("system.") }
    var outsideApplications = false
    static func catalog(known: Set<String>, selected: Set<String>, owners: MenuBarOwners) -> [Entry] {
        var rows: [String:Entry] = [:]
        let own = Bundle.main.bundleIdentifier
        for app in NSWorkspace.shared.runningApplications {
            guard let id = app.bundleIdentifier, let url = app.bundleURL, id != own,
                  !Policy.protected.contains(id), rows[id] == nil, owners.target(id) == id else { continue }
            let root = enclosingApp(url)
            let dedicated = owners.isOwner(id)
            if !known.contains(id) && !selected.contains(id) && !dedicated {
                guard !id.hasPrefix("com.apple."), root == nil, url.pathExtension == "app",
                      app.activationPolicy != .prohibited else { continue }
            }
            let parent = root.flatMap { Bundle(url:$0)?.bundleIdentifier }
            let host = parent.flatMap { NSRunningApplication.runningApplications(withBundleIdentifier:$0).first }
            let label = root != nil && (app.localizedName ?? "").localizedCaseInsensitiveContains("helper")
                ? host?.localizedName ?? app.localizedName : app.localizedName
            let icon = dedicated ? host?.icon ?? root.map { NSWorkspace.shared.icon(forFile:$0.path) }
                : (label == host?.localizedName ? host?.icon : nil)
            rows[id] = Entry(id: id, name: label ?? url.deletingPathExtension().lastPathComponent,
                             image: icon ?? app.icon,
                             outsideApplications: (known.contains(id) || selected.contains(id)) &&
                                 MenuReader.isPathRestricted(id))
        }
        let symbols = [0:"battery.100percent",1:"wave.3.right",3:"display",4:"keyboard",5:"speaker.wave.2.fill",6:"wifi",7:"rectangle.on.rectangle"]
        for (n, title) in Policy.systemItems {
            let key = "system.\(n)"
            rows[key] = Entry(id:key, name:title, image:NSImage(systemSymbolName:symbols[n]!, accessibilityDescription:title))
        }
        for id in owners.targets(selected.union(known)) where rows[id] == nil && id != own && !Policy.protected.contains(id) {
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
    private static func statusItems(_ id: String) -> [AXUIElement] {
        guard !id.hasPrefix("system."), MenuAccess.allows(id) else { return [] }
        return NSRunningApplication.runningApplications(withBundleIdentifier:id).flatMap { app -> [AXUIElement] in
            let root = AXUIElementCreateApplication(app.processIdentifier)
            AXUIElementSetMessagingTimeout(root,0.12)
            guard let bar = read(root,"AXExtrasMenuBar"), CFGetTypeID(bar) == AXUIElementGetTypeID() else { return [] }
            let element = bar as! AXUIElement
            AXUIElementSetMessagingTimeout(element,0.12)
            return children(element).filter { node in
                AXUIElementSetMessagingTimeout(node,0.12)
                var owner: pid_t = 0
                return AXUIElementGetPid(node,&owner) == .success && owner == app.processIdentifier
            }
        }
    }
    static func badge(_ id: String) -> LiveBadge? {
        let items = remembered(id).map { [$0] } ?? statusItems(id)
        for node in items {
            for attr in [kAXHelpAttribute,kAXTitleAttribute,kAXDescriptionAttribute,kAXValueAttribute] {
                if let text = read(node,attr) as? String, let value = LiveBadge.parse(text) { return value }
            }
        }
        return nil
    }

    enum Outcome { case notVisible, missing, manual, sent, uncertain }
    private static func perform(_ item: AXUIElement, context: Bool, ticket: PressTicket) -> Outcome {
        AXUIElementSetMessagingTimeout(item,0.22)
        var names: CFArray?
        let action = context ? kAXShowMenuAction : kAXPressAction
        guard AXUIElementCopyActionNames(item,&names) == .success,
              (names as? [String])?.contains(action) == true, ticket.valid else { return .missing }
        switch AXUIElementPerformAction(item,action as CFString) {
        case .success: return .sent
        // Synchronous menus often block until dismissed. Never send a second
        // click when the first may already have reached its target.
        case .cannotComplete: return .uncertain
        default: return .missing
        }
    }
    // With per-app access we can only inspect a fresh AXExtrasMenuBar.
    // Cached elements may still respond to AXPress after disappearing.
    private static func pressApplicationItem(_ id: String, context: Bool, screen: CGRect,
                                             ticket: PressTicket, manual: Bool) -> Outcome {
        guard MenuAccess.allows(id) else { return .manual }
        let items = statusItems(id).filter { menuFrame($0,on:screen) != nil }
        guard !items.isEmpty else { return .notVisible }
        guard !manual, items.count == 1 else { return .manual }
        return perform(items[0],context:context,ticket:ticket)
    }

    // Only use pointer events for a visible, uniquely identified third-party
    // item under the exact hit point on the display where the shelf was opened.
    private static func rightClick(_ node: AXUIElement, app id: String, screen: CGRect, ticket: PressTicket) -> Bool {
        guard !id.hasPrefix("system."), let p = position(node), let data = read(node,kAXSizeAttribute),
              CFGetTypeID(data) == AXValueGetTypeID() else { return false }
        var size = CGSize.zero
        guard AXValueGetValue(data as! AXValue,.cgSize,&size), size.width >= 6, size.height > 4, size.height <= 55 else { return false }
        let point = CGPoint(x:p.x + size.width/2,y:p.y + size.height/2)
        guard screen.contains(point), point.y - screen.minY < 50 else { return false }
        var hit: AXUIElement?
        guard AXUIElementCopyElementAtPosition(AXUIElementCreateSystemWide(),Float(point.x),Float(point.y),&hit) == .success,
              let hit, let role = read(hit,kAXRoleAttribute) as? String,
              ["AXMenuBarItem","AXButton"].contains(role), let hitPoint = position(hit),
              abs(hitPoint.x - p.x) < 3, abs(hitPoint.y - p.y) < 3,
              let down = CGEvent(mouseEventSource:nil,mouseType:.rightMouseDown,mouseCursorPosition:point,mouseButton:.right),
              let up = CGEvent(mouseEventSource:nil,mouseType:.rightMouseUp,mouseCursorPosition:point,mouseButton:.right) else { return false }
        var owner: pid_t = 0
        guard AXUIElementGetPid(hit,&owner) == .success, NSRunningApplication(processIdentifier:owner)?.bundleIdentifier == id,
              NSEvent.pressedMouseButtons == 0, ticket.valid else { return false }
        for event in [down,up] {
            event.flags = []
            event.setIntegerValueField(.mouseEventClickState,value:1)
            event.post(tap:.cghidEventTap)
        }
        return true
    }
    static func pressVisible(_ id: String, context: Bool, screen: CGRect, ticket: PressTicket,
                             manual: Bool = false) -> Outcome {
        guard ticket.valid else { return .missing }
        let manual = manual || !MenuAccess.allows(id)
        guard MenuAccess.allows(MenuAccess.agent) else {
            return pressApplicationItem(id,context:context,screen:screen,ticket:ticket,manual:manual)
        }
        guard let pid = NSRunningApplication.runningApplications(withBundleIdentifier:MenuAccess.agent).first?.processIdentifier else { return .missing }
        let root = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(root,0.15)
        var matches = [AXUIElement]()
        var hosted = false
        for window in children(root) where read(window,kAXRoleAttribute) as? String == "AXWindow" {
            for group in children(window) {
                guard menuFrame(group,on:screen) != nil else { continue }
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
                        hosted = true
                        if manual { return .manual }
                        if let role = read(node,kAXRoleAttribute) as? String, ["AXButton","AXMenuBarItem"].contains(role) {
                            matches.append(node)
                        }
                    }
                }
            }
        }
        // A hosted app may appear as AXApplication on an inactive display.
        // Never override the agent's negative result with stale app geometry.
        if matches.isEmpty {
            guard hosted else { return .notVisible }
            return pressApplicationItem(id,context:context,screen:screen,ticket:ticket,manual:manual)
        }
        if manual { return .manual }
        if matches.count == 1, !id.hasPrefix("system.") { remember(matches[0],id:id) }
        for item in matches {
            let outcome = perform(item,context:context,ticket:ticket)
            if outcome != .missing { return outcome }
        }
        if context, matches.count == 1, let node = matches.first,
           rightClick(node,app:id,screen:screen,ticket:ticket) { return .sent }
        return .missing
    }
}

final class PressTicket {
    private let lock = NSLock()
    private var cancelled = false
    var valid: Bool { lock.withLock { !cancelled } }
    func cancel() { lock.withLock { cancelled = true } }
}
