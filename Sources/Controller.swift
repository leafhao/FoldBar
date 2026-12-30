import AppKit
import ServiceManagement

final class Controller: ObservableObject {
    private let prefs = UserDefaults.standard
    private let own = Bundle.main.bundleIdentifier!
    private let lease = Lease<Any>(release: HBNativeVisibilityInvalidate)
    private let capture = CaptureActivityMonitor()
    private lazy var indicator = ActivityIndicator { [capture] in
        DeviceActivity(microphone:capture.microphoneActive, camera:capture.cameraActive)
    }
    private let reader = DispatchQueue(label: "FoldBar.MenuBar", qos: .userInitiated)
    private var rehide: Timer?
    private var change: DispatchWorkItem?
    private var observedApps: NSKeyValueObservation?
    private var owners = MenuBarOwners()
    private var generation = 0
    private var pendingPress: PressTicket?
    private var onRevealReady: (() -> Void)?
    @Published private(set) var revealing: String?
    var onHint: ((String) -> Void)?
    private var running: Set<String> { Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier)) }
    @Published var entries: [Entry] = []
    @Published private(set) var selected: Set<String>
    @Published private(set) var known: Set<String>
    @Published private(set) var folded = false
    @Published private(set) var requested = false
    @Published private(set) var activity = DeviceActivity()
    @Published private(set) var access = MenuAccess()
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
        activity.active ? foldingStatus + " · " + activity.label : foldingStatus
    }
    private var foldingStatus: String {
        if warning != nil { return "已展开" }
        if revealing != nil { return "临时显示中" }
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
        indicator.changed = { [weak self] state in
            self?.activity = state
            self?.onUpdate?()
        }
        capture.onChange = { [weak self] in self?.indicator.refresh() }
        indicator.refresh()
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
            indicator.refresh()
            lease.reset()
            folded = false
        }
        queueUpdate()
    }
    private func queueUpdate() {
        change?.cancel()
        let task = DispatchWorkItem { [weak self] in
            guard let self else { return }
            let changed = self.updateOwners()
            self.apply()
            if NSApp.isActive || changed { self.refreshLists() }
        }
        change = task
        DispatchQueue.main.asyncAfter(deadline: .now()+0.45, execute:task)
    }
    // An embedded menu app can start after its host or restart independently.
    // Rebind both the shelf and policy even when the settings window is closed.
    @discardableResult
    private func updateOwners() -> Bool {
        let next = MenuBarOwners.running()
        guard next != owners else { return false }
        let rebound = next.targets(owners.preferences(selected))
        known = next.targets(owners.preferences(known))
        owners = next
        if selected != rebound {
            generation += 1
            if let revealing, !rebound.contains(revealing) {
                cancelPress()
                self.revealing = nil
            }
            selected = rebound
        }
        return true
    }
    private func catalog() { entries = Entry.catalog(known:known,selected:selected,owners:owners) }
    func refresh(group: Bool = false) {
        if updateOwners() { apply() }
        refreshLists(group:group)
    }
    private func refreshLists(group: Bool = false) {
        refreshAccess()
        login = SMAppService.mainApp.status == .enabled
        catalog()
        guard access.canReadBar, !requested else { return }
        let version = generation
        let remembered = selected
        reader.async { [weak self] in
            let data = MenuReader.snapshot(remembering:remembered)
            DispatchQueue.main.async { [weak self] in
                guard let self, !self.requested, self.generation == version else { return }
                self.known.formUnion(self.owners.targets(data.bundles.subtracting([self.own]).subtracting(Policy.protected)))
                self.prefs.set(self.owners.preferences(self.known).sorted(), forKey:"known")
                self.catalog()
                if group {
                    guard let edge = data.groups[self.own] else {
                        self.info = "未找到完整布局。请先在宽屏上显示箭头，或直接勾选应用。"
                        return
                    }
                    let left = Set(data.groups.filter { $0.value < edge }.keys).subtracting(Policy.protected)
                    self.setSelection(self.selected.subtracting(self.owners.targets(Set(data.groups.keys))).union(left))
                    self.info = "已按位置选中左侧的 \(left.count) 个应用。系统项目需单独勾选。"
                }
            }
        }
    }
    func refreshAccess() {
        let updated = MenuAccess.inspect(selected)
        if access != updated { access = updated }
    }
    @available(macOS 27.3, *)
    func requestAccess(_ displayed: Set<String>) {
        refreshAccess()
        guard let options = access.requestOptions(for:displayed) else { return }
        _ = AXIsProcessTrustedWithOptions(options)
    }
    @available(macOS 27.3, *)
    func retryAccess(_ id: String) {
        refreshAccess()
        guard access.missing.contains(id) else { return }
        reader.async { MenuAccess.askForMenuAccess(id) }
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
        if revealing != nil || pendingPress != nil {
            generation += 1
            revealing = nil
            cancelPress()
        }
        let targets = owners.targets(list).subtracting(Policy.protected).subtracting([own])
        let added = !targets.isSubset(of:selected)
        info = nil
        selected = targets
        access = MenuAccess.inspect(selected)
        prefs.set(owners.preferences(selected).sorted(),forKey:"selection")
        if selected.isEmpty { expand() }
        else if requested {
            generation += 1
            if added { prepareAndApply() } else { apply() }
        }
    }
    func collapse() {
        guard !selected.isEmpty else { return }
        let starting = !requested
        generation += 1
        cancelPress()
        revealing = nil
        warning = nil
        requested = true
        prefs.set(true,forKey:"restore")
        prefs.set(true,forKey:"configured")
        if starting { prepareAndApply() } else { apply() }
    }
    private func prepareAndApply() {
        guard AXIsProcessTrusted() else { apply(); return }
        let version = generation
        let ids = selected
        // Bound the preflight so a hung third-party app cannot block folding.
        let start = DispatchWorkItem { [weak self] in
            guard let self, self.generation == version, self.requested else { return }
            self.apply()
        }
        DispatchQueue.main.asyncAfter(deadline:.now()+0.45,execute:start)
        reader.async {
            MenuReader.prepare(ids)
            DispatchQueue.main.async {
                guard self.generation == version, self.requested else { return }
                start.cancel()
                self.apply()
            }
        }
    }
    func expand() {
        generation += 1
        requested = false
        lease.reset()
        folded = false
        revealing = nil
        prefs.set(false,forKey:"restore")
        onUpdate?()
        cancelPress()
    }
    private func cancelPress() {
        rehide?.invalidate()
        rehide = nil
        onRevealReady = nil
        pendingPress?.cancel()
        pendingPress = nil
    }
    func reveal(_ entry: Entry, context: Bool, screen: CGRect, manual: Bool = false) {
        let id = entry.id
        guard requested, selected.contains(id) else { return }
        generation += 1
        cancelPress()
        let ticket = PressTicket()
        pendingPress = ticket
        // Only remove this item from the hidden set, even if macOS may
        // ignore the allow-list for apps running outside /Applications.
        revealing = id
        onRevealReady = { [weak self] in
            guard let self, ticket.valid, self.revealing == id else { return }
            self.interact(entry,context:context,screen:screen,ticket:ticket,
                          manual:manual || !MenuAccess.allows(id))
        }
        apply()
    }
    private func didApplyVisibility() {
        let ready = onRevealReady
        onRevealReady = nil
        onUpdate?()
        ready?()
    }
    private func interact(_ entry: Entry, context: Bool, screen: CGRect, ticket: PressTicket, manual: Bool) {
        let baseline = PopupTracker.snapshot()
        func wait(_ manual: Bool, missing: Bool = false) {
            guard ticket.valid else { return }
            if manual {
                let verb = context ? "右键点击" : "点按"
                let suffix = MenuAccess.allows(entry.id) ? "" : "，也可在设置中查看授权"
                if self.folded && MenuReader.isPathRestricted(entry.id) {
                    self.onHint?("若看不到 " + entry.name + "，请将它移到 /Applications 后重启")
                } else if missing {
                    self.onHint?("未在当前屏幕找到 " + entry.name + "，可检查菜单栏溢出区")
                } else {
                    self.onHint?("请在顶部" + verb + " " + entry.name + suffix)
                }
            }
            self.waitForMenu(entry.id,before:baseline,manual:manual)
        }
        func attempt(_ remaining: Int) {
            DispatchQueue.main.asyncAfter(deadline:.now() + (remaining == 8 ? 0.18 : 0.10)) {
                guard ticket.valid else { return }
                self.reader.async {
                    let result = MenuReader.pressVisible(entry.id,context:context,screen:screen,ticket:ticket,manual:manual)
                    DispatchQueue.main.async {
                        guard ticket.valid else { return }
                        switch result {
                        case .sent, .uncertain:
                            wait(false)
                        case .manual:
                            wait(true)
                        case .missing, .notVisible:
                            if remaining > 0 {
                                attempt(remaining-1)
                            } else {
                                wait(true,missing:result == .notVisible)
                            }
                        }
                    }
                }
            }
        }
        // Bound the wait even if a target hangs during an AX query.
        let timeout = DispatchWorkItem { [weak self] in
            guard ticket.valid, let self, self.rehide == nil else { return }
            self.collapse()
        }
        DispatchQueue.main.asyncAfter(deadline:.now()+5,execute:timeout)
        attempt(8)
    }
    private func waitForMenu(_ id: String, before: [PopupWindow], manual: Bool) {
        var session = PopupSession(before:before,now:ProcessInfo.processInfo.systemUptime,manual:manual)
        let timer = Timer(timeInterval:0.2,repeats:true) { [weak self] timer in
            guard let self, self.revealing == id else { timer.invalidate(); return }
            if session.shouldHide(PopupTracker.snapshot(),owners:PopupTracker.owners(id),
                                  displays:PopupTracker.displays,now:ProcessInfo.processInfo.systemUptime,
                                  pressed:NSEvent.pressedMouseButtons != 0) {
                self.collapse()
            }
        }
        rehide = timer
        RunLoop.main.add(timer,forMode:.common)
    }
    private func apply() {
        guard requested else { return }
        guard let plan = Policy.makePlan(selection:selected,running:running,own:own,revealing:revealing) else {
            lease.reset()
            folded = false
            didApplyVisibility()
            return
        }
        if lease.target == plan {
            // If still pending, the original completion will pick up the newest ticket.
            if lease.isApplied, onRevealReady != nil { didApplyVisibility() }
            return
        }
        lease.request(plan,start:{ callback in
            HBNativeVisibilityActivate(plan.system.map { NSNumber(value:$0) }, plan.applications,callback)
        }) { [weak self] error in
            guard let self else { return }
            if let error {
                if self.revealing != nil {
                    self.collapse()
                    self.onHint?("未能单独显示该图标，已取消本次展开")
                    return
                }
                self.fail("系统未允许折叠，已恢复显示。\(error)")
                return
            }
            self.folded = true
            self.didApplyVisibility()
        }
        onUpdate?()
    }
    private func fail(_ message: String) {
        warning = message
        expand()
        showSettings?()
    }
    func stop() {
        capture.onChange = nil
        indicator.stop()
        requested = false
        generation += 1
        cancelPress()
        observedApps?.invalidate()
        change?.cancel()
        lease.reset()
    }
}
