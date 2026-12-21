import SwiftUI

struct SettingsView: View {
    @ObservedObject var model: Controller
    let preview: () -> Void
    @State private var tab = 0
    @State private var search = ""
    @State private var more = false
    private var chosen: [Entry] { model.entries.filter { model.selected.contains($0.id) } }
    private func matches(_ item: Entry) -> Bool {
        search.isEmpty || item.name.localizedCaseInsensitiveContains(search) || item.id.localizedCaseInsensitiveContains(search)
    }
    var body: some View {
        VStack(spacing:15) {
            HStack(spacing:10) {
                Image(nsImage:NSApp.applicationIconImage).resizable().frame(width:45,height:45)
                VStack(alignment:.leading,spacing:3) {
                    Text("FoldBar").font(.system(size:20,weight:.bold,design:.rounded))
                    Text(model.status).font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer()
                Picker("",selection:$tab) {
                    Text("图标栏").tag(0)
                    Text("设置").tag(1)
                }.labelsHidden().pickerStyle(.segmented).frame(width:165)
            }
            if let text = model.warning ?? model.info {
                HStack {
                    Text(text).font(.callout)
                    Spacer()
                    Button { model.info = nil; model.warning = nil } label: { Image(systemName:"xmark") }.buttonStyle(.plain)
                }.padding(10).background(.orange.opacity(0.12),in:RoundedRectangle(cornerRadius:10))
            }
            if tab == 0 { icons } else { preferences }
            Divider()
            HStack {
                Button("退出") { NSApp.terminate(nil) }
                Spacer()
                if model.requested {
                    Button("暂停折叠") { model.expand() }
                }
                Button(model.requested ? "打开图标栏" : "折叠并预览") {
                    if !model.requested { model.collapse() }
                    preview()
                }.buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction).disabled(chosen.isEmpty)
            }
        }.padding(.horizontal,22).padding(.bottom,18).padding(.top,6)
            .frame(width:540,height:575)
            .onReceive(NotificationCenter.default.publisher(for:NSApplication.didBecomeActiveNotification)) { _ in model.refresh() }
    }
    private var icons: some View {
        VStack(alignment:.leading,spacing:12) {
            HStack {
                Text("下拉图标栏").font(.headline)
                Text("\(chosen.count)").foregroundStyle(.secondary).monospacedDigit()
                Spacer()
                Button("清空") { model.setSelection([]) }.buttonStyle(.link).disabled(chosen.isEmpty)
            }
            HStack(spacing:2) {
                if chosen.isEmpty {
                    Text("在下方勾选应用，将它们收进这里").foregroundStyle(.secondary)
                } else {
                    ForEach(Array(chosen.prefix(11))) { item in
                        Button { model.select(item.id) } label: {
                            AppGlyph(entry:item,side:32).padding(3)
                        }.help("移出 " + item.name).buttonStyle(.plain)
                    }
                    if chosen.count > 11 { Text("+\(chosen.count-11)").foregroundStyle(.secondary) }
                }
            }.frame(maxWidth:.infinity,minHeight:54)
                .background(.regularMaterial,in:RoundedRectangle(cornerRadius:15))
                .overlay(RoundedRectangle(cornerRadius:15).strokeBorder(.quaternary))
            HStack(spacing:8) {
                Image(systemName:"magnifyingglass").foregroundStyle(.secondary)
                TextField("搜索应用或系统项目",text:$search).textFieldStyle(.plain)
                if !search.isEmpty {
                    Button { search = "" } label: { Image(systemName:"xmark.circle.fill") }.buttonStyle(.plain)
                }
                Button { model.refresh() } label: { Image(systemName:"arrow.clockwise") }.buttonStyle(.borderless).help("刷新")
            }.padding(.horizontal,10).padding(.vertical,7).background(.background,in:RoundedRectangle(cornerRadius:9))
            ScrollView {
                LazyVStack(alignment:.leading,spacing:2) {
                    let apps = model.entries.filter { !$0.system && matches($0) }
                    let pinned = apps.filter { model.known.contains($0.id) || model.selected.contains($0.id) }
                    let rest = apps.filter { !model.known.contains($0.id) && !model.selected.contains($0.id) }
                    if !pinned.isEmpty { group("菜单栏应用与已选项目",pinned) }
                    if !rest.isEmpty {
                        if model.known.isEmpty || !search.isEmpty { group("正在运行的应用",rest) }
                        else {
                            DisclosureGroup("其他运行中的应用（\(rest.count)）",isExpanded:$more) {
                                ForEach(rest) { row($0) }
                            }.padding(8).font(.callout)
                        }
                    }
                    let system = model.entries.filter { $0.system && matches($0) }
                    if !system.isEmpty { group("系统项目 · 仅对已显示的图标生效",system) }
                    if apps.isEmpty && system.isEmpty {
                        Text("没有匹配的项目").foregroundStyle(.secondary).padding()
                    }
                }.padding(6)
            }.background(.background,in:RoundedRectangle(cornerRadius:12))
            if !model.authorized { permission }
            else {
                HStack {
                    Text("点菜单栏的向下箭头打开图标栏").foregroundStyle(.secondary)
                    Spacer()
                    Button("按箭头左侧分组") { model.importLayout() }.buttonStyle(.link)
                        .help("临时展开，按完整屏幕的图标位置重新选择应用")
                }.font(.callout)
            }
        }
    }
    private func group(_ title: String,_ items: [Entry]) -> some View {
        Group {
            Text(title).font(.caption.weight(.medium)).foregroundStyle(.secondary).padding(.horizontal,9).padding(.top,5)
            ForEach(items) { row($0) }
        }
    }
    private func row(_ item: Entry) -> some View {
        let picked = model.selected.contains(item.id)
        return Button { model.select(item.id) } label: {
            HStack(spacing:9) {
                AppGlyph(entry:item,side:25)
                Text(item.name).lineLimit(1)
                Spacer()
                Image(systemName:picked ? "checkmark.circle.fill" : "circle").font(.system(size:16))
                    .foregroundStyle(picked ? Color.accentColor : .secondary.opacity(0.45))
            }.padding(.horizontal,10).frame(height:35).background(Color.accentColor.opacity(picked ? 0.09 : 0),in:RoundedRectangle(cornerRadius:8))
                .contentShape(Rectangle())
        }.buttonStyle(.plain).help(item.id).accessibilityValue(picked ? "已选择":"未选择")
    }
    private var permission: some View {
        HStack(spacing:8) {
            Image(systemName:"hand.tap").foregroundStyle(.secondary)
            Text("允许辅助功能后，点图标可直接打开原菜单。").foregroundStyle(.secondary).font(.callout)
            Spacer()
            Button("前往授权") {
                let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String:true] as CFDictionary
                _ = AXIsProcessTrustedWithOptions(options)
                if let url = URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
                    NSWorkspace.shared.open(url)
                }
            }
        }
    }
    private var preferences: some View {
        Form {
            Section("打开方式") {
                LabeledContent("全局快捷键",value:model.hotkeyReady ? "⌃  ⌥  B" : "快捷键被占用")
                Toggle("悬停在箭头上时打开",isOn:$model.hover)
                Toggle("使用大图标",isOn:$model.large)
                Picker("鼠标离开后自动收起",selection:$model.delay) {
                    Text("从不").tag(0)
                    ForEach([1,3,5,10,20],id:\.self) { Text("\($0) 秒").tag($0) }
                }
                Toggle("登录时启动",isOn:Binding(get:{ model.login },set:{ model.setLogin($0) }))
            }
            Section("辅助功能") {
                if model.authorized { Label("已授权直接打开原生菜单",systemImage:"checkmark.circle.fill") }
                else { permission }
            }
            Section("使用提示") {
                Text("按住 ⌘ 将向下箭头拖到常用位置。右键点击箭头或在图标栏展开时按 ⌘, 打开设置。按住 ⌥ 右键点击可暂停折叠或退出。")
                Text("macOS 27 按应用折叠，同一应用的图标会一起收起。折叠时专注模式、实时活动等可能消失，打开通知中心前可暂停折叠。使用摄像头或麦克风时自动暂停。")
            }.foregroundStyle(.secondary).font(.callout)
        }.formStyle(.grouped).scrollContentBackground(.hidden)
    }
}
