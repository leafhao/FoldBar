import SwiftUI

@available(macOS 27.3, *)
struct AccessGuide: View {
    @ObservedObject var model: Controller
    let batch: AccessRequest
    @Environment(\.dismiss) private var dismiss
    @State private var waiting = true
    @State private var opened = false
    @State private var failed = false
    @State private var checkedAt: Date?
    @State private var retry: String?
    @State private var leftWindow = false
    @State private var closing = false

    private var pending: Set<String> { model.access.missing.intersection(batch.displayed) }
    private var entries: [Entry] { model.entries.filter { batch.displayed.contains($0.id) } }
    private var complete: Bool { pending.isEmpty }
    private var status: String {
        if complete { return "本次所选 App 已全部授权" }
        if failed { return "未能打开设置，请从「系统设置 → 隐私与安全」进入。" }
        if waiting { return "正在请求权限，未收到确认时将打开系统设置…" }
        if let retry, pending.contains(retry), let item = entries.first(where:{ $0.id == retry }) {
            return "正在请求 " + item.name + " 的许可…"
        }
        if let checkedAt { return "已于 " + checkedAt.formatted(.dateTime.hour().minute().second()) + " 检测，仍有 \(pending.count) 个 App 待确认" }
        return "还有 \(pending.count) 个 App 待确认，授权后这里会自动更新"
    }

    var body: some View {
        VStack(alignment:.leading,spacing:14) {
            HStack(spacing:12) {
                Image(systemName:complete ? "checkmark.circle.fill" : "hand.raised.fill")
                    .font(.title).foregroundStyle(complete ? Color.green : Color.accentColor)
                VStack(alignment:.leading,spacing:4) {
                    Text("App 控制权限").font(.title3.bold())
                    Text(status).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                }
                Spacer()
                if waiting && !complete { ProgressView().controlSize(.small) }
            }
            ScrollView {
                VStack(spacing:0) {
                    ForEach(entries) { entry in
                        HStack(spacing:8) {
                            AppGlyph(entry:entry,side:24)
                            Text(entry.name).lineLimit(1)
                            Spacer()
                            if model.access.allowed.contains(entry.id) {
                                Label("已授权",systemImage:"checkmark.circle.fill").foregroundStyle(.green)
                            } else {
                                Text("待确认").foregroundStyle(.secondary)
                                Button(retry == entry.id ? "请求中…" : "单独请求") {
                                    retry = entry.id
                                    model.retryAccess(entry.id)
                                }
                                .controlSize(.small)
                                .disabled(waiting || retry != nil)
                                .accessibilityLabel("单独请求 " + entry.name)
                            }
                        }.font(.callout).padding(.horizontal,12).frame(height:36)
                    }
                }
            }
            .frame(height:CGFloat(max(1,min(5,entries.count))) * 36)
            .background(.background,in:RoundedRectangle(cornerRadius:10))
            if !complete {
                VStack(alignment:.leading,spacing:7) {
                    Text("在「系统与 App 保护覆盖」中").font(.headline)
                    Text("点 FoldBar 右侧的 ⓘ，再点 ＋。按住 ⌘ 可多选缺少的 App。")
                    Text("已添加并设为「先请求许可」的 App，请先启动它，再点上方的「单独请求」。未授权也能手动操作。")
                        .foregroundStyle(.secondary)
                }.font(.callout).fixedSize(horizontal:false,vertical:true)
            }
            Divider()
            HStack {
                Button(complete ? "完成" : "稍后再说") {
                    closing = true
                    dismiss()
                }.keyboardShortcut(.cancelAction)
                Spacer()
                if !complete {
                    Button("重新检测") { check() }
                    Button("打开系统设置") { openSettings() }
                        .buttonStyle(.borderedProminent)
                }
            }
        }
        .padding(22).frame(width:466)
        .onReceive(NotificationCenter.default.publisher(for:NSApplication.didResignActiveNotification)) { _ in
            leftWindow = true
        }
        .onReceive(NotificationCenter.default.publisher(for:NSApplication.didBecomeActiveNotification)) { _ in
            check()
        }
        .task(id:retry) {
            guard retry != nil else { return }
            do { try await Task.sleep(for:.seconds(2)) } catch { return }
            retry = nil
            check()
        }
        .task {
            guard waiting, !closing else { return }
            model.requestAccess(batch.displayed)
            do {
                try await Task.sleep(for:.milliseconds(1600))
                guard !closing else { return }
                model.refreshAccess()
                waiting = false
                if batch.shouldOpenSettings(current:model.access,
                        active:NSApp.isActive && NSApp.keyWindow != nil && !leftWindow,
                        alreadyOpened:opened) { openSettings() }
                // Only check while the guide is open. Returning to FoldBar
                // always checks immediately, even after this timer ends.
                for _ in 0..<90 {
                    guard !complete, !closing else { return }
                    try await Task.sleep(for:.seconds(1))
                    model.refreshAccess()
                }
            } catch { return }
        }
    }
    private func check() {
        model.refreshAccess()
        checkedAt = Date()
        failed = false
    }
    private func openSettings() {
        opened = true
        waiting = false
        checkedAt = nil
        failed = !MenuAccess.openSettings()
    }
}
