import SwiftUI

struct AppGlyph: View {
    let entry: Entry
    let side: CGFloat
    var body: some View {
        Group {
            if let image = entry.image {
                Image(nsImage:image).resizable().interpolation(.high).scaledToFit()
            } else {
                Image(systemName:"app.dashed").resizable().scaledToFit()
            }
        }.padding(entry.system ? side * 0.16 : 0).frame(width:side,height:side)
    }
}

private struct ClickSurface: NSViewRepresentable {
    let title: String
    let perform: (Bool, Bool) -> Void
    final class HitButton: NSButton {
        var handler: ((Bool,Bool) -> Void)?
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func rightMouseDown(with event: NSEvent) {}
        override func rightMouseUp(with event: NSEvent) {
            if bounds.contains(convert(event.locationInWindow,from:nil)) {
                handler?(true,event.modifierFlags.contains(.option))
            }
        }
        @objc func performPrimary() {
            let flags = NSApp.currentEvent?.modifierFlags ?? []
            handler?(flags.contains(.control),flags.contains(.option))
        }
    }
    func makeNSView(context: Context) -> HitButton {
        let b = HitButton()
        b.title = ""
        b.isBordered = false
        b.isTransparent = true
        b.target = b
        b.action = #selector(HitButton.performPrimary)
        b.setButtonType(.momentaryChange)
        return b
    }
    func updateNSView(_ b: HitButton, context: Context) {
        b.setAccessibilityLabel(title)
        b.toolTip = title + "\n临时显示并打开 · 按住 ⌥ 仅显示图标"
        b.handler = perform
    }
}

private final class Badges: ObservableObject {
    @Published var values: [String:LiveBadge] = [:]
    private let queue = DispatchQueue(label:"FoldBar.LiveStatus",qos:.utility)
    private var reading = false
    func refresh(_ ids: [String]) {
        guard !reading else { return }
        reading = true
        queue.async { [weak self] in
            guard self != nil else { return }
            let current = LiveStatus.read(ids)
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.reading = false
                if self.values != current { self.values = current }
            }
        }
    }
}

private struct ShelfButton: View {
    let entry: Entry
    let side: CGFloat
    let badge: LiveBadge?
    let action: (Entry,Bool,Bool) -> Void
    @State private var hovered = false
    var body: some View {
        AppGlyph(entry:entry,side:side-10)
            .frame(width:side,height:side)
            .background(.primary.opacity(hovered ? 0.12 : 0),in:RoundedRectangle(cornerRadius:10))
            .overlay(alignment:.bottomTrailing) {
                if let badge {
                    Text(badge.text)
                        .font(.system(size:side > 40 ? 10 : 9,weight:.bold,design:.rounded))
                        .lineLimit(1).minimumScaleFactor(0.74).foregroundStyle(.white)
                        .padding(.horizontal,4).padding(.vertical,1.5)
                        .background(badge.active ? Color(red:0.03,green:0.42,blue:0.35) : Color(white:0.35),in:Capsule())
                        .overlay(Capsule().strokeBorder(.white.opacity(0.45),lineWidth:0.7))
                        .offset(x:1,y:1)
                }
            }
            .overlay {
                ClickSurface(title: entry.name + (badge.map { " · " + $0.detail } ?? "")) { right,manual in
                    action(entry,right,manual)
                }.frame(width:side,height:side)
            }
            .onHover { hovered = $0 }
    }
}

private struct Tray: View {
    let rows: [Entry]
    let columns: Int
    let side: CGFloat
    @ObservedObject var badges: Badges
    let action: (Entry,Bool,Bool) -> Void
    var body: some View {
        VStack(spacing:2) {
            if rows.isEmpty {
                Text("已选应用均未运行").foregroundStyle(.secondary).padding(8)
            }
            ForEach(0..<((rows.count+columns-1)/columns),id:\.self) { i in
                HStack(spacing:2) {
                    ForEach(Array(rows.dropFirst(i*columns).prefix(columns))) { entry in
                        ShelfButton(entry:entry,side:side,badge:badges.values[entry.id],action:action)
                    }
                }
            }
        }.padding(.horizontal,7).padding(.vertical,6)
            .background(.regularMaterial,in:RoundedRectangle(cornerRadius:17,style:.continuous))
            .overlay(RoundedRectangle(cornerRadius:17).strokeBorder(.white.opacity(0.24),lineWidth:1))
            .fixedSize()
    }
}

final class Shelf {
    private let panel = NSPanel(contentRect:.zero,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
    private var outside: Any?
    private var local: Any?
    private var timer: Timer?
    private var pendingDismissal: DispatchWorkItem?
    private var lastInside = Date()
    var onClose: (() -> Void)?
    var visible: Bool { panel.isVisible }
    init() {
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.isFloatingPanel = true
        panel.level = .popUpMenu
        panel.collectionBehavior = [.canJoinAllSpaces,.fullScreenAuxiliary,.ignoresCycle]
        panel.hidesOnDeactivate = false
        panel.animationBehavior = .none
        panel.isReleasedWhenClosed = false
        panel.setAccessibilityLabel("FoldBar 图标栏")
    }
    func close() {
        pendingDismissal?.cancel()
        pendingDismissal = nil
        guard visible else { return }
        timer?.invalidate()
        if let outside { NSEvent.removeMonitor(outside); self.outside = nil }
        if let local { NSEvent.removeMonitor(local); self.local = nil }
        panel.orderOut(nil)
        panel.contentView = nil
        onClose?()
    }
    // macOS 27 hosts the status button in MenuBarAgent. Its mouse-down can
    // look like an outside click just before AppKit delivers our button action.
    // Give the button priority, cancelling this fallback on every close/reopen.
    private func outsideClick() {
        let p = NSEvent.mouseLocation
        guard NSScreen.screens.contains(where: {
            $0.frame.contains(p) && p.y >= $0.frame.maxY - max(34, $0.safeAreaInsets.top)
        }) else { close(); return }
        pendingDismissal?.cancel()
        let task = DispatchWorkItem { [weak self] in self?.close() }
        pendingDismissal = task
        DispatchQueue.main.asyncAfter(deadline:.now()+0.15,execute:task)
    }
    func show(_ model: Controller, anchor: NSStatusBarButton?, fromButton: Bool) {
        close()
        guard let screen = NSScreen.screens.first(where:{ $0.frame.contains(NSEvent.mouseLocation) }) ?? NSScreen.main else { return }
        let rect = screen.frame
        let side: CGFloat = model.large ? 48 : 39
        let columns = max(1,min(12,Int((rect.width-110)/(side+2))))
        let display = (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? UInt32).map(CGDisplayBounds) ?? .zero
        let rows = model.shelfEntries
        let ids = rows.map(\.id)
        let badges = Badges()
        badges.refresh(ids)
        let content = Tray(rows:rows,columns:columns,side:side,badges:badges,action:{ [weak self] entry,right,manual in
            self?.close()
            model.reveal(entry,context:right,screen:display,manual:manual)
        })
        let view = NSHostingView(rootView:content)
        let size = view.fittingSize
        let bar = max(24,screen.safeAreaInsets.top,NSStatusBar.system.thickness)
        let arrow = anchor?.window?.frame ?? .zero
        let x = fromButton ? NSEvent.mouseLocation.x : (rect.contains(NSPoint(x:arrow.midX,y:arrow.midY)) ? arrow.midX : rect.maxX-210)
        let origin = NSPoint(x:max(rect.minX+8,min(rect.maxX-size.width-8,x-size.width/2)).rounded(),
                             y:(rect.maxY-bar-size.height-5).rounded())
        panel.contentView = view
        panel.setFrame(NSRect(origin:origin,size:size),display:true)
        panel.orderFrontRegardless()
        panel.invalidateShadow()
        let down: NSEvent.EventTypeMask = [.leftMouseDown,.rightMouseDown,.otherMouseDown]
        let openedAt = ProcessInfo.processInfo.systemUptime
        outside = NSEvent.addGlobalMonitorForEvents(matching:down) { [weak self] event in
            guard event.timestamp > openedAt else { return }
            self?.outsideClick()
        }
        local = NSEvent.addLocalMonitorForEvents(matching:down.union(.keyDown)) { [weak self] event in
            if event.type == .keyDown {
                if event.keyCode == 53 { self?.close(); return nil }
            } else if event.window !== self?.panel && event.window !== anchor?.window { self?.outsideClick() }
            return event
        }
        lastInside = Date()
        var refreshAfter = Date().addingTimeInterval(1)
        timer = Timer.scheduledTimer(withTimeInterval:0.25,repeats:true) { [weak self, weak badges] _ in
            guard let self else { return }
            if Date() >= refreshAfter {
                badges?.refresh(ids)
                refreshAfter = Date().addingTimeInterval(1)
            }
            let p = NSEvent.mouseLocation
            if self.panel.frame.insetBy(dx:-8,dy:-10).contains(p) || arrow.contains(p) {
                self.lastInside = Date()
            } else if model.delay > 0 && Date().timeIntervalSince(self.lastInside) > Double(model.delay) {
                self.close()
            }
        }
    }
}
