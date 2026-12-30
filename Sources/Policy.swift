import CoreGraphics
import Foundation

struct Plan: Equatable {
    let applications: [String]
    let system: [Int]
}

// Save the app the user chose, but address its dedicated menu extra by
// the bundle ID that actually owns the button. Never match a whole prefix.
struct MenuBarOwners: Equatable {
    private var byHost: [String:String] = [:]
    private var byOwner: [String:String] = [:]

    init(_ candidates: [(host:String, agent:String)] = []) {
        var matches: [String:Set<String>] = [:]
        for (host,agent) in candidates where !host.isEmpty && !host.hasPrefix("com.apple.") {
            guard agent == host + ".menu-bar" || agent == host + ".menubar" else { continue }
            matches[host,default:[]].insert(agent)
        }
        for (host,agents) in matches where agents.count == 1 {
            guard let agent = agents.first else { continue }
            byHost[host] = agent
            byOwner[agent] = host
        }
    }
    func target(_ id: String) -> String { byHost[id] ?? id }
    func isOwner(_ id: String) -> Bool { byOwner[id] != nil }
    func targets(_ ids: Set<String>) -> Set<String> { Set(ids.map(target)) }
    func preferences(_ ids: Set<String>) -> Set<String> { Set(ids.map { byOwner[$0] ?? $0 }) }
}

enum Reveal {
    static func isPathRestricted(id: String, paths: [String]) -> Bool {
        guard !id.hasPrefix("system."), !id.hasPrefix("com.apple.") else { return false }
        return paths.contains { !$0.hasPrefix("/Applications/") && !$0.hasPrefix("/System/Applications/") }
    }

    static func isMenuFrame(_ frame: CGRect, on screen: CGRect) -> Bool {
        guard frame.width >= 4, frame.height > 4, frame.height <= 55 else { return false }
        let center = CGPoint(x:frame.midX, y:frame.midY)
        return screen.contains(center) && center.y - screen.minY < 50
    }
}

enum Policy {
    static let systemItems = [0:"电池", 1:"蓝牙", 3:"显示器", 4:"输入法", 5:"声音", 6:"Wi-Fi", 7:"屏幕镜像"]
    static let protected: Set<String> = ["com.apple.MenuBarAgent", "com.apple.controlcenter", "com.apple.systemuiserver"]
    static func accessTargets(_ selection: Set<String>, own: String, installed: (String) -> Bool) -> Set<String> {
        selection.subtracting(protected).subtracting([own]).filter {
            !$0.isEmpty && !$0.hasPrefix("system.") && installed($0)
        }
    }
    static func makePlan(selection: Set<String>, running: Set<String>, own: String, revealing: String? = nil) -> Plan? {
        let selection = selection.subtracting(revealing.map { [$0] } ?? [])
        let apps = selection.intersection(running).subtracting(protected).subtracting([own])
        let system = Set(systemItems.keys.filter { selection.contains("system.\($0)") })
        guard !apps.isEmpty || !system.isEmpty else { return nil }
        return Plan(applications: running.union(protected).union([own]).subtracting(apps).sorted(),
                    system: (0...8).filter { !system.contains($0) })
    }
}

// An expansion or replacement always wins over an earlier, asynchronous activation.
final class Lease<Handle> {
    private var generation = 0
    private var active: Handle?
    private var appliedPlan: Plan?
    private(set) var target: Plan?
    private(set) var isApplied = false
    private let release: (Handle) -> Void
    init(release: @escaping (Handle) -> Void) { self.release = release }
    func reset() {
        generation += 1
        target = nil
        appliedPlan = nil
        isApplied = false
        if let active { release(active) }
        active = nil
    }
    func request(_ plan: Plan, start: (@escaping (Handle?, Error?) -> Void) -> Void,
                 finished: @escaping (String?) -> Void) {
        guard target != plan else { return }
        target = plan
        isApplied = false
        generation += 1
        let attempt = generation
        let finish: (Handle?, Error?) -> Void = { [self] handle, error in
            guard generation == attempt else {
                if let handle { release(handle) }
                return
            }
            generation += 1
            guard let handle else {
                // The previous assertion still hides the other icons. A failed
                // replacement (including a timeout) must not invalidate it.
                target = appliedPlan
                isApplied = active != nil
                finished(error.map { "\(($0 as NSError).domain) \(($0 as NSError).code)" } ?? "请求超时")
                return
            }
            let previous = active
            active = handle
            appliedPlan = plan
            if let previous { release(previous) }
            isApplied = true
            finished(nil)
        }
        start(finish)
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
            if self?.generation == attempt { finish(nil, nil) }
        }
    }
}

struct DeviceActivity: Equatable {
    var microphone = false
    var camera = false
    var active: Bool { microphone || camera }
    var label: String {
        switch (microphone,camera) {
        case (true,true): return "麦克风和摄像头使用中"
        case (true,false): return "麦克风使用中"
        case (false,true): return "摄像头使用中"
        default: return ""
        }
    }
}

// Watch for missed stop notifications only while a device is active.
// This observer never creates, resets or resumes a menu bar restriction.
final class ActivityIndicator {
    private var timer: Timer?
    private let interval: TimeInterval
    private let read: () -> DeviceActivity
    private(set) var current = DeviceActivity()
    var changed: ((DeviceActivity) -> Void)?
    var monitoring: Bool { timer != nil }

    init(interval: TimeInterval = 1, read: @escaping () -> DeviceActivity) {
        self.interval = interval
        self.read = read
    }
    func refresh() {
        let next = read()
        if !next.active { stop() }
        else if timer == nil {
            let check = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
                self?.refresh()
            }
            check.tolerance = interval * 0.1
            timer = check
            RunLoop.main.add(check, forMode: .common)
        }
        guard current != next else { return }
        current = next
        changed?(next)
    }
    func stop() {
        timer?.invalidate()
        timer = nil
    }
    deinit { stop() }
}

struct PopupWindow: Equatable {
    let number: Int
    let pid: Int32
    let layer: Int
    let frame: CGRect
}

struct PopupSession {
    private let baseline: [Int: PopupWindow]
    private var deadline: TimeInterval
    private var lastVisible: TimeInterval?
    private var tracked = Set<Int>()

    init(before: [PopupWindow], now: TimeInterval, manual: Bool) {
        baseline = Dictionary(before.map { ($0.number, $0) }, uniquingKeysWith: { first, _ in first })
        // Some AX actions succeed without ever showing a detectable menu.
        // Allow time to reach the newly visible icon in that case.
        deadline = now + (manual ? 10 : 6)
    }

    mutating func shouldHide(_ windows: [PopupWindow], owners: Set<Int32>, displays: [CGRect],
                             now: TimeInterval, pressed: Bool) -> Bool {
        var visible = Set<Int>()
        for w in windows where owners.contains(w.pid) && w.layer >= 0 {
            guard w.frame.height > 12, w.frame.width > 12, w.frame.width.isFinite else { continue }
            let popup = displays.contains { screen in
                guard screen.intersects(w.frame), w.frame.width < screen.width * 0.85,
                      w.frame.height < screen.height * 0.98 else { return false }
                // Floating menus can extend away from the menu bar. Regular
                // windows must be compact and attached to the top of a display.
                return w.layer >= 3 || (abs(w.frame.minY - screen.minY) < 65 && w.frame.width < screen.width * 0.6)
            }
            guard popup, tracked.contains(w.number) || baseline[w.number] != w else { continue }
            visible.insert(w.number)
        }
        tracked = visible
        if !visible.isEmpty { lastVisible = now; return false }
        guard !pressed else { return false }
        return now >= (lastVisible.map { $0 + 0.38 } ?? deadline)
    }
}

// Display only recognized status fields. A complete tooltip may also contain
// subscription names, account identifiers or unrelated private text.
struct LiveBadge: Equatable {
    let text: String
    let detail: String
    let active: Bool
    init(_ text: String, _ detail: String, active: Bool = true) {
        self.text = text
        self.detail = detail
        self.active = active
    }
    static func parse(_ value: String) -> LiveBadge? {
        let input = String(value.prefix(512))
        func match(_ pattern: String) -> String? {
            guard let range = input.range(of: pattern, options:[.regularExpression,.caseInsensitive]) else { return nil }
            return String(input[range])
        }
        func flag(_ label: String) -> Bool? {
            guard let row = match("(?m)^\\s*(?:" + label + ")\\s*[:：]\\s*(?:on|off|enabled|disabled|开启|关闭|已开启|已关闭)\\s*$") else { return nil }
            let s = row.trimmingCharacters(in:.whitespacesAndNewlines).lowercased()
            return s.hasSuffix("on") || s.hasSuffix("enabled") || s.hasSuffix("开启")
        }
        let proxy = flag("系统代理|system proxy")
        let tun = flag("TUN|TUN 模式|TUN mode")
        if proxy != nil || tun != nil {
            let detail = [proxy.map { "系统代理" + ($0 ? "开" : "关") }, tun.map { "TUN " + ($0 ? "开" : "关") }]
                .compactMap { $0 }.joined(separator:" · ")
            if tun == true { return LiveBadge(proxy == true ? "双开" : "TUN",detail) }
            return LiveBadge(proxy == true ? "代理" : "关", detail, active: proxy == true)
        }
        if let speed = match(#"(?<![\d.])\d{1,4}(?:\.\d{1,2})?\s*[KMGT]?i?B/s\b"#) {
            return LiveBadge(speed.replacingOccurrences(of:" ",with:"").replacingOccurrences(of:"/s",with:""),speed)
        }
        if let pct = match(#"(?<![\d.])(?:100|\d{1,2})\s*[%％]"#) {
            return LiveBadge(pct.replacingOccurrences(of:" ",with:""),pct)
        }
        if let day = match(#"(?<=Itsycal, )\d{1,2}\b"#) { return LiveBadge(day,"今天 " + day + " 日") }
        return nil
    }
}
