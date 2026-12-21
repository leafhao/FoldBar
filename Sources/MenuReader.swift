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

    enum Outcome { case missing, sent, uncertain }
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
    private static func pressApplicationItem(_ id: String, context: Bool, ticket: PressTicket) -> Outcome {
        if let node = remembered(id) { return perform(node,context:context,ticket:ticket) }
        let items = statusItems(id)
        guard items.count == 1, let item = items.first else { return .missing }
        return perform(item,context:context,ticket:ticket)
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
    static func pressVisible(_ id: String, context: Bool, screen: CGRect, ticket: PressTicket) -> Outcome {
        guard ticket.valid, MenuAccess.allows(id) else { return .missing }
        guard MenuAccess.allows(MenuAccess.agent) else {
            return pressApplicationItem(id,context:context,ticket:ticket)
        }
        guard let pid = NSRunningApplication.runningApplications(withBundleIdentifier:MenuAccess.agent).first?.processIdentifier else { return .missing }
        let root = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(root,0.15)
        var matches = [AXUIElement]()
        for window in children(root) where read(window,kAXRoleAttribute) as? String == "AXWindow" {
            for group in children(window) {
                guard let point = position(group), screen.contains(point) else { continue }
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
                    } else if owner != pid, NSRunningApplication(processIdentifier:owner)?.bundleIdentifier == id,
                              let role = read(node,kAXRoleAttribute) as? String, ["AXButton","AXMenuBarItem"].contains(role) {
                        matches.append(node)
                    }
                }
            }
        }
        if matches.count == 1, !id.hasPrefix("system.") { remember(matches[0],id:id) }
        for item in matches {
            let outcome = perform(item,context:context,ticket:ticket)
            if outcome != .missing { return outcome }
        }
        if context, matches.count == 1, let node = matches.first,
           rightClick(node,app:id,screen:screen,ticket:ticket) { return .sent }
        // A hosted status item can appear as AXApplication on an inactive display.
        return pressApplicationItem(id,context:context,ticket:ticket)
    }
}

final class PressTicket {
    private let lock = NSLock()
    private var cancelled = false
    var valid: Bool { lock.withLock { !cancelled } }
    func cancel() { lock.withLock { cancelled = true } }
}
