import AppKit
import ServiceManagement

final class Controller: ObservableObject {
    private let prefs = UserDefaults.standard
    private let own = Bundle.main.bundleIdentifier!
    private let lease = Lease<Any>(release: HBNativeVisibilityInvalidate)
    private let capture = CaptureActivityMonitor()
    private let reader = DispatchQueue(label: "FoldBar.MenuBar", qos: .userInitiated)
    private var rehide: Timer?
    private var change: DispatchWorkItem?
    private var observedApps: NSKeyValueObservation?
    private var generation = 0
    private var baseline = Set<Int>()
    @Published private(set) var revealing: String?
    private var expiry: TimeInterval = 0
    var onHint: ((String) -> Void)?
    private var running: Set<String> { Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier)) }
    @Published var entries: [Entry] = []
    @Published private(set) var selected: Set<String>
    @Published private(set) var known: Set<String>
    @Published private(set) var folded = false
    @Published private(set) var requested = false
    @Published private(set) var paused = false
    @Published var authorized = AXIsProcessTrusted()
    @Published var warning: String?
    @Published var info: String?
    @Published var hotkeyReady = false
    @Published var login = SMAppService.mainApp.status == .enabled
    @Published var delay: Int { didSet { prefs.set(delay,forKey:"delay") } }
    @Published var large: Bool { didSet { prefs.set(large,forKey:"large") } }
    @Published var hover: Bool { didSet { prefs.set(hover,forKey:"hover"); onUpdate?() } }
    var onUpdate: (() -> Void)?
    var showSettings: (() -> Void)?
    var shelfEntries: [Entry] {
        let ids = running
        return entries.filter { selected.contains($0.id) && ($0.system || ids.contains($0.id)) }
    }
    var firstRun: Bool { !prefs.bool(forKey:"configured") }
    var status: String {
        if warning != nil { return "已展开" }
        if revealing != nil { return "临时显示中" }
        if paused { return "音视频使用中，暂停折叠" }
        if folded { return "已折叠" }
        if requested { return lease.target == nil ? "等待应用启动" : "正在折叠" }
        return "已展开"
    }
    init() {
        selected = Set(prefs.stringArray(forKey:"selection") ?? [])
        known = Set(prefs.stringArray(forKey:"known") ?? [])
        delay = prefs.object(forKey:"delay") as? Int ?? 5
        hover = prefs.bool(forKey:"hover")
        large = prefs.bool(forKey:"large")
    }
    func start() {
        capture.onChange = { [weak self] in self?.apply() }
        let center = NSWorkspace.shared.notificationCenter
        // Launch notifications can miss LSUIElement agents. Observe the whole list.
        observedApps = NSWorkspace.shared.observe(\.runningApplications, options:[.new]) { [weak self] _, _ in
            DispatchQueue.main.async { self?.queueUpdate() }
        }
        for name in [NSWorkspace.didWakeNotification, NSWorkspace.sessionDidBecomeActiveNotification, NSWorkspace.didLaunchApplicationNotification] {
            center.addObserver(self, selector:#selector(workspaceChanged(_:)), name:name, object:nil)
        }
        guard HBNativeVisibilityIsAvailable() else { fail("当前系统没有可用的菜单栏折叠接口。"); return }
        refresh()
        if !firstRun && prefs.bool(forKey:"restore") { collapse() }
    }
    @objc private func workspaceChanged(_ note: Notification) {
        if note.name == NSWorkspace.didWakeNotification || note.name == NSWorkspace.sessionDidBecomeActiveNotification ||
            (note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.bundleIdentifier == "com.apple.MenuBarAgent" {
            lease.reset()
            folded = false
        }
        queueUpdate()
    }
    private func queueUpdate() {
        change?.cancel()
        let task = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.apply()
            if NSApp.isActive { self.refresh() }
        }
        change = task
        DispatchQueue.main.asyncAfter(deadline: .now()+0.45, execute:task)
    }
    private func catalog() { entries = Entry.catalog(known:known,selected:selected) }
    func refresh(group: Bool = false) {
        authorized = AXIsProcessTrusted()
        login = SMAppService.mainApp.status == .enabled
        catalog()
        guard authorized, !requested else { return }
        let version = generation
        reader.async { [weak self] in
            let data = MenuReader.snapshot()
            DispatchQueue.main.async { [weak self] in
                guard let self, !self.requested, self.generation == version else { return }
                self.known.formUnion(data.bundles.subtracting([self.own]).subtracting(Policy.protected))
                self.prefs.set(self.known.sorted(), forKey:"known")
                self.catalog()
                if group {
                    guard let edge = data.groups[self.own] else {
                        self.info = "未找到完整布局。请先在宽屏上显示箭头，或直接勾选应用。"
                        return
                    }
                    let left = Set(data.groups.filter { $0.value < edge }.keys).subtracting(Policy.protected)
                    self.setSelection(self.selected.subtracting(data.groups.keys).union(left))
                    self.info = "已按位置选中左侧的 \(left.count) 个应用。系统项目需单独勾选。"
                }
            }
        }
    }
    func importLayout() {
        expand()
        info = "正在读取菜单栏…"
        DispatchQueue.main.asyncAfter(deadline:.now()+0.45) { self.refresh(group:true) }
    }
    func setLogin(_ enabled: Bool) {
        do {
            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            if SMAppService.mainApp.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
        } catch { info = error.localizedDescription }
        login = SMAppService.mainApp.status == .enabled
    }
    func select(_ id: String) { setSelection(selected.symmetricDifference([id])) }
    func setSelection(_ list: Set<String>) {
        if revealing != nil {
            generation += 1
            revealing = nil
            rehide?.invalidate()
        }
        info = nil
        selected = list.subtracting(Policy.protected).subtracting([own])
        prefs.set(selected.sorted(),forKey:"selection")
        if selected.isEmpty { expand() }
        else if requested { apply() }
    }
    func collapse() {
        guard !selected.isEmpty else { return }
        generation += 1
        rehide?.invalidate()
        revealing = nil
        warning = nil
        requested = true
        prefs.set(true,forKey:"restore")
        prefs.set(true,forKey:"configured")
        apply()
    }
    func expand() {
        generation += 1
        requested = false
        lease.reset()
        folded = false
        paused = false
        revealing = nil
        prefs.set(false,forKey:"restore")
        onUpdate?()
        rehide?.invalidate()
    }
    func reveal(_ entry: Entry, context: Bool = false) {
        let id = entry.id
        guard requested, selected.contains(id) else { return }
        generation += 1
        let ticket = generation
        rehide?.invalidate()
        baseline = Set(Self.popups())
        revealing = id
        apply()
        if AXIsProcessTrusted() {
            attemptPress(id,context:context,ticket:ticket,remaining:6)
        } else {
            manualHint(entry.name)
        }
    }
    private func manualHint(_ name: String) {
        let suffix = AXIsProcessTrusted() ? "，此项暂时无法自动打开" : "，授权辅助功能后可直接打开菜单"
        onHint?("请在顶部点按 " + name + suffix)
        waitForMenu(seconds:10)
    }
    private func attemptPress(_ id: String, context: Bool, ticket: Int, remaining: Int) {
        DispatchQueue.main.asyncAfter(deadline:.now()+0.16) {
            guard self.generation == ticket, self.revealing == id else { return }
            self.reader.async {
                let ok = MenuReader.press(id,context:context)
                DispatchQueue.main.async {
                    guard self.generation == ticket, self.revealing == id else { return }
                    if ok { self.waitForMenu(seconds:2.5) }
                    else if remaining > 0 { self.attemptPress(id,context:context,ticket:ticket,remaining:remaining-1) }
                    else { self.manualHint(self.entries.first { $0.id == id }?.name ?? "图标") }
                }
            }
        }
    }
    private func waitForMenu(seconds: TimeInterval) {
        expiry = ProcessInfo.processInfo.systemUptime + seconds
        rehide = Timer.scheduledTimer(withTimeInterval:0.45,repeats:true) { [weak self] timer in
            guard let self, self.revealing != nil else { timer.invalidate(); return }
            let now = ProcessInfo.processInfo.systemUptime
            if !self.baseline.isSuperset(of:Self.popups()) { self.expiry = now + 0.6 }
            if now >= self.expiry && NSEvent.pressedMouseButtons == 0 { self.collapse() }
        }
    }
    private func apply() {
        guard requested else { return }
        paused = capture.isActive
        guard let plan = Policy.makePlan(selection:selected.subtracting(revealing.map { [$0] } ?? []),running:running,own:own,capturing:paused) else {
            lease.reset()
            folded = false
            onUpdate?()
            return
        }
        lease.request(plan,start:{ callback in
            HBNativeVisibilityActivate(plan.system.map { NSNumber(value:$0) }, plan.applications,callback)
        }) { [weak self] error in
            guard let self else { return }
            if let error { self.fail("系统未允许折叠，已恢复显示。\(error)"); return }
            self.folded = true
            self.onUpdate?()
        }
        onUpdate?()
    }
    private func fail(_ message: String) {
        warning = message
        expand()
        showSettings?()
    }
    private static func popups() -> [Int] {
        let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly,.excludeDesktopElements], kCGNullWindowID) as? [[String:Any]] ?? []
        let edges = NSScreen.screens.compactMap { screen in
            (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? UInt32).map(CGDisplayBounds)
        }
        return windows.compactMap { row in
            guard let layer = row[kCGWindowLayer as String] as? Int, layer >= 0,
                  let pid = row[kCGWindowOwnerPID as String] as? pid_t, pid != getpid(),
                  let bounds = row[kCGWindowBounds as String] as? NSDictionary,
                  let f = CGRect(dictionaryRepresentation:bounds), f.height > 38,
                  edges.contains(where:{ $0.intersects(f) && abs(f.minY - $0.minY) < 52 && f.width < $0.width * 0.65 }) else { return nil }
            return row[kCGWindowNumber as String] as? Int
        }
    }
    func stop() {
        generation += 1
        rehide?.invalidate()
        observedApps?.invalidate()
        change?.cancel()
        lease.reset()
    }
}
