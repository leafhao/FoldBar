import AppKit

// A permission summary is for display only. Check the actual target again
// before use, as macOS can change a grant while the panel is open.
struct MenuAccess: Equatable {
    static let agent = "com.apple.MenuBarAgent"
    var targets = Set<String>()
    var allowed = Set<String>()
    var canReadBar = false
    var missing: Set<String> { targets.subtracting(allowed) }

    static func allows(_ id: String) -> Bool {
        if #available(macOS 27.3, *) {
            let target = id.hasPrefix("system.") ? agent : id
            let options = [kAXTrustedCheckOptionTargetBundleIdentifier as String: target]
            return AXIsProcessTrustedWithOptions(options as CFDictionary)
        }
        return AXIsProcessTrusted()
    }

    static func inspect(_ selection: Set<String>) -> Self {
        let targets = Policy.accessTargets(selection, own:Bundle.main.bundleIdentifier ?? "") { id in
            NSWorkspace.shared.urlForApplication(withBundleIdentifier:id) != nil ||
                !NSRunningApplication.runningApplications(withBundleIdentifier:id).isEmpty
        }
        return Self(targets:targets, allowed:targets.filter(allows), canReadBar:allows(agent))
    }

    @available(macOS 27.3, *)
    func requestOptions(for displayed: Set<String>) -> CFDictionary? {
        let ids = missing.intersection(displayed).sorted()
        guard !ids.isEmpty else { return nil }
        let options: [String:Any] = [
            kAXTrustedCheckOptionTargetBundleIdentifier as String: ids,
            kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true
        ]
        return options as CFDictionary
    }

    // Some "Ask First" entries only prompt when the target is actually
    // queried. Only do this in response to a user pressing that app's button.
    @available(macOS 27.3, *)
    static func askForMenuAccess(_ id: String) {
        guard !allows(id) else { return }
        let options: [String:Any] = [
            kAXTrustedCheckOptionTargetBundleIdentifier as String: id,
            kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true
        ]
        guard !AXIsProcessTrustedWithOptions(options as CFDictionary),
              let app = NSRunningApplication.runningApplications(withBundleIdentifier:id).first else { return }
        let root = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(root,0.3)
        var bar: CFTypeRef?
        _ = AXUIElementCopyAttributeValue(root,"AXExtrasMenuBar" as CFString,&bar)
    }

    @discardableResult
    static func openSettings() -> Bool {
        guard let url = URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") else { return false }
        return NSWorkspace.shared.open(url)
    }
}

// A request is not a grant. Only navigate automatically if the initial
// selection still needs attention and the user hasn't left the window.
struct AccessRequest: Identifiable {
    let id = UUID()
    let displayed: Set<String>
    func shouldOpenSettings(current: MenuAccess, active: Bool, alreadyOpened: Bool) -> Bool {
        active && !alreadyOpened && !displayed.isEmpty && displayed.isSubset(of:current.missing)
    }
}
