import AppKit
import Carbon
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private let model = Controller()
    private let shelf = Shelf()
    private let status = NSStatusBar.system.statusItem(withLength:NSStatusItem.squareLength)
    private var settings: NSWindow?
    private var hint: NSPanel?
    private var hoverTask: DispatchWorkItem?
    private var tracking: NSTrackingArea?
    private lazy var preferencesKey = HotKey(id:2) { [weak self] in self?.showSettings() }
    private lazy var shortcut = HotKey(id:1) { [weak self] in self?.toggle(false) }
    func applicationDidFinishLaunching(_ notification: Notification) {
        status.autosaveName = "FoldBar"
        status.isVisible = true
        let button = status.button!
        button.target = self
        button.action = #selector(clicked)
        button.sendAction(on:[.leftMouseUp,.rightMouseUp])
        button.setAccessibilityLabel("FoldBar")
        let area = NSTrackingArea(rect:.zero,options:[.activeAlways,.mouseEnteredAndExited,.inVisibleRect],owner:self,userInfo:nil)
        tracking = area
        button.addTrackingArea(area)
        model.hotkeyReady = shortcut.install(key:kVK_ANSI_B, modifiers:optionKey | controlKey)
        model.showSettings = { [weak self] in self?.showSettings() }
        model.onUpdate = { [weak self] in self?.updateButton() }
        model.onHint = { [weak self] message in self?.showHint(message) }
        shelf.onClose = { [weak self] in
            self?.preferencesKey.uninstall()
            self?.updateButton()
        }
        model.start()
        updateButton()
        if model.firstRun || !model.requested { showSettings() }
    }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showSettings()
        return true
    }
    func applicationWillTerminate(_ notification: Notification) {
        shelf.close()
        model.stop()
    }
    private func updateButton() {
        let icon = model.warning != nil ? "exclamationmark.triangle" : (shelf.visible ? "chevron.up" : "chevron.down")
        guard let button = status.button else { return }
        let activity = model.activity
        button.attributedTitle = activity.symbols
        button.imagePosition = activity.active ? .imageRight : .imageOnly
        status.length = activity.active ? NSStatusItem.variableLength : NSStatusItem.squareLength
        button.setAccessibilityLabel(activity.active ? "FoldBar，" + activity.label : "FoldBar")
        button.image = NSImage(systemSymbolName:icon,accessibilityDescription:"FoldBar")?
            .withSymbolConfiguration(.init(pointSize:13,weight:.bold))
        button.toolTip = "FoldBar · " + model.status + "\n点按展开或收起，右键打开设置"
    }
    @objc(mouseEntered:) func mouseEntered(with event: NSEvent) {
        guard model.hover, model.requested, !shelf.visible else { return }
        hoverTask?.cancel()
        let task = DispatchWorkItem { [weak self] in
            guard let self, self.model.hover, !self.shelf.visible else { return }
            self.toggle(true)
        }
        hoverTask = task
        DispatchQueue.main.asyncAfter(deadline:.now()+0.38,execute:task)
    }
    @objc(mouseExited:) func mouseExited(with event: NSEvent) { hoverTask?.cancel() }
    @objc private func clicked() {
        hoverTask?.cancel()
        let e = NSApp.currentEvent
        let right = e?.type == .rightMouseUp || e?.type == .rightMouseDown || (NSEvent.pressedMouseButtons & 2 != 0)
        if right && !NSEvent.modifierFlags.contains(.option) {
            showSettings()
        } else if right || e?.modifierFlags.contains(.control) == true {
            shelf.close()
            let menu = NSMenu()
            for (title,action) in [("FoldBar 设置…",#selector(showSettings)),(model.requested ? "暂停折叠" : "启用折叠",#selector(pause)),("退出 FoldBar",#selector(quit))] {
                let item = menu.addItem(withTitle:title,action:action,keyEquivalent:"")
                item.target = self
            }
            menu.popUp(positioning:nil,at:NSEvent.mouseLocation,in:nil)
        } else { toggle(true) }
    }
    @objc private func quit() { NSApp.terminate(nil) }
    @objc private func pause() {
        if model.requested { model.expand() }
        else if model.selected.isEmpty { showSettings() }
        else { model.collapse() }
    }
    private func toggle(_ fromButton: Bool) {
        if shelf.visible { shelf.close(); return }
        if model.selected.isEmpty { showSettings(); return }
        if !model.requested || model.revealing != nil { model.collapse() }
        hint?.orderOut(nil)
        shelf.show(model,anchor:status.button,fromButton:fromButton)
        if shelf.visible { _ = preferencesKey.install(key:kVK_ANSI_Comma, modifiers:cmdKey) }
        updateButton()
    }
    @objc private func showSettings() {
        shelf.close()
        model.refresh()
        if settings == nil {
            let view = SettingsView(model:model, preview:{ [weak self] in
                guard let self else { return }
                self.shelf.close()
                DispatchQueue.main.asyncAfter(deadline:.now()+0.24) {
                    guard self.model.requested, self.model.warning == nil else { return }
                    self.settings?.orderOut(nil)
                    self.toggle(false)
                }
            })
            let window = NSWindow(contentRect:NSRect(x:0,y:0,width:540,height:575),styleMask:[.titled,.closable,.miniaturizable],backing:.buffered,defer:false)
            window.title = "FoldBar"
            window.titleVisibility = .hidden
            window.titlebarAppearsTransparent = true
            window.isReleasedWhenClosed = false
            window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
            window.contentView = NSHostingView(rootView:view)
            window.delegate = self
            window.center()
            settings = window
        }
        guard let window = settings else { return }
        if window.isMiniaturized { window.deminiaturize(nil) }
        // MenuBarAgent can finish the status-item click with the previous
        // app still active. Raise this window once, at its normal level.
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless()
    }
    private func showHint(_ message:String) {
        hint?.orderOut(nil)
        guard let screen = NSScreen.screens.first(where:{ $0.frame.contains(NSEvent.mouseLocation) }) ?? NSScreen.main else { return }
        let panel = NSPanel(contentRect:.zero,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        let content = NSHostingView(rootView:Text(message).padding(.horizontal,16).padding(.vertical,10).background(.regularMaterial,in:Capsule()).fixedSize())
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.level = .floating
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.contentView = content
        let size = content.fittingSize
        panel.setFrame(NSRect(x:screen.frame.midX-size.width/2,y:screen.frame.maxY-100,width:size.width,height:size.height),display:true)
        panel.orderFrontRegardless()
        hint = panel
        DispatchQueue.main.asyncAfter(deadline:.now()+2.8) { panel.orderOut(nil) }
    }
}
let application = NSApplication.shared
application.setActivationPolicy(.accessory)
let delegate = AppDelegate()
application.delegate = delegate
application.run()
