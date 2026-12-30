import CoreGraphics
import Foundation

let running: Set<String> = ["self","music","chat","com.apple.MenuBarAgent"]
func plan(_ list: Set<String>) -> Plan? {
    Policy.makePlan(selection:list,running:running,own:"self")
}
precondition(plan([]) == nil)
precondition(plan(["self","missing","com.apple.MenuBarAgent","system.2","system.8"]) == nil)
let a = plan(["music","chat","system.6"])!
let b = plan(["music","system.6"])!
precondition(a.applications.contains("self") && !a.applications.contains("chat"))
precondition(b.applications.contains("chat") && !b.applications.contains("music"))
precondition(b.system == [0,1,2,3,4,5,7,8])

let host = "example.voice"
let agent = host + ".menu-bar"
let menuOwners = MenuBarOwners([(host,agent), (host,agent), ("chat","chat.renderer"),
                            ("music","another.menu-bar"), ("com.apple.test","com.apple.test.menubar")])
let saved: Set<String> = [host,"chat"]
let targets = menuOwners.targets(saved)
precondition(targets == [agent,"chat"] && menuOwners.isOwner(agent))
precondition(menuOwners.targets(saved.union([agent])) == targets && menuOwners.preferences(targets) == saved)
precondition(menuOwners.target("music") == "music" && menuOwners.target("com.apple.test") == "com.apple.test")
precondition(MenuBarOwners([(host,host+".menubar")]).target(host) == host+".menubar")
precondition(MenuBarOwners([(host,agent),(host,host+".menubar")]).target(host) == host)
precondition(MenuBarOwners().targets(menuOwners.preferences(targets)) == saved)
let active = running.union([host,agent,"chat.renderer"])
let hidden = Policy.makePlan(selection:targets,running:active,own:"self")!
let showing = Policy.makePlan(selection:targets,running:active,own:"self",revealing:agent)!
precondition(!hidden.applications.contains(agent) && hidden.applications.contains("chat.renderer"))
precondition(Set(showing.applications) == Set(hidden.applications).union([agent]) && !showing.applications.contains("chat"))
precondition(Policy.accessTargets(targets,own:"self",installed:{ _ in true }) == [agent,"chat"])
print("PASS: embedded menu ownership, saved selections, scoped access and isolated reveal")
var dropped = [Int]()
let lease = Lease<Int> { dropped.append($0) }
var callbacks = [(Int?,Error?) -> Void]()
var results = [String?]()
func request(_ p: Plan) {
    lease.request(p,start:{ callbacks.append($0) },finished:{ results.append($0) })
}
request(a); request(a)
precondition(callbacks.count == 1 && !lease.isApplied)
callbacks[0](10,nil)
precondition(lease.isApplied)
request(b)
precondition(dropped.isEmpty && !lease.isApplied)
callbacks[1](11,nil)
precondition(dropped == [10])
request(a); lease.reset()
callbacks[2](12,nil)
precondition(dropped == [10,11,12] && results.count == 2 && lease.target == nil)
request(b); request(a)
callbacks[4](13,nil); callbacks[3](14,nil)
precondition(dropped.last == 14 && lease.target == a && lease.isApplied)
request(b); callbacks[5](nil,NSError(domain:"test",code:2))
precondition(lease.isApplied && lease.target == a && results.last! == "test 2" && !dropped.contains(13))
lease.reset()
precondition(!lease.isApplied && lease.target == nil && dropped.last == 13)
request(a); callbacks.last!(nil,nil)
precondition(!lease.isApplied && lease.target == nil)
print("PASS: protected items, selective reveal, replacement, cancellation, stale callbacks and recovery")

// Starting a meeting must leave the current visibility lease untouched.
let idle = DeviceActivity()
let mic = DeviceActivity(microphone:true)
let camera = DeviceActivity(camera:true)
let both = DeviceActivity(microphone:true,camera:true)
var devices = mic
var updates: [DeviceActivity] = []
let indicator = ActivityIndicator(interval:0.02) { devices }
indicator.changed = { updates.append($0) }
func runLoop(_ seconds: TimeInterval) {
    RunLoop.main.run(until: Date().addingTimeInterval(seconds))
}
request(a)
callbacks.last!(15,nil)
indicator.refresh()
precondition(indicator.monitoring && indicator.current.label == "麦克风使用中")
indicator.refresh()
devices = both
indicator.refresh()
precondition(indicator.current.label == "麦克风和摄像头使用中")
devices = camera
runLoop(0.10)
precondition(indicator.current.label == "摄像头使用中" && indicator.monitoring)
precondition(lease.isApplied && lease.target == a && !dropped.contains(15))
// Explicit pause stays paused even if a stop notification is lost.
lease.reset()
devices = idle
runLoop(0.10)
precondition(!indicator.monitoring && indicator.current.label.isEmpty && lease.target == nil)
precondition(updates == [mic,both,camera,idle])
devices = mic
indicator.refresh()
indicator.stop()
precondition(!indicator.monitoring && updates.last == mic)
print("PASS: uninterrupted folding, separate device indicators, missed stop and manual pause")

let displays = [CGRect(x:0,y:0,width:1512,height:982),CGRect(x:1512,y:-46,width:1920,height:1080)]
func window(_ number: Int,_ pid: Int32,_ layer: Int = 101,_ x: CGFloat = 915,_ y: CGFloat = 34) -> PopupWindow {
    PopupWindow(number:number,pid:pid,layer:layer,frame:CGRect(x:x,y:y,width:230,height:140))
}
let foldedApps: Set<String> = ["music","chat","system.6"]
for key in foldedApps {
    let visible = plan(foldedApps.subtracting([key]))!
    precondition(visible.applications.contains("music") == (key == "music"))
    precondition(visible.applications.contains("chat") == (key == "chat"))
    precondition(visible.system.contains(6) == (key == "system.6"))
}
precondition(plan(Set(["music"]).subtracting(["music"])) == nil)
// Only the running bundle location counts. A similarly named folder and
// nested helpers in the user's Library are not system Applications.
for path in ["/Users/me/Applications/Tool.app", "/Applications Backup/Tool.app",
             "/Users/me/Library/Application Support/Tool/Menu.app", "/Volumes/Disk/Tool.app"] {
    precondition(Reveal.isPathRestricted(id:"tool",paths:[path]))
}
precondition(!Reveal.isPathRestricted(id:"tool",paths:["/Applications/Tools/A.app/Contents/Helpers/B.app"]))
precondition(!Reveal.isPathRestricted(id:"system.6",paths:["/tmp/App"]))
precondition(!Reveal.isPathRestricted(id:"com.apple.Spotlight",paths:["/System/Library/CoreServices/Spotlight.app"]))
precondition(!Reveal.isPathRestricted(id:"tool",paths:[]))
precondition(Reveal.isPathRestricted(id:"tool",paths:["/Applications/A.app","/Users/me/Applications/A.app"]))
// Location is diagnostic only. A click can never remove a second
// app or a selected system item from the hidden set.
for id in foldedApps {
    for current in [running, running.union(["newApp"])] {
        let shown = Policy.makePlan(selection:foldedApps,running:current,own:"self",revealing:id)
        let expected = Policy.makePlan(selection:foldedApps.subtracting([id]),running:current,own:"self")
        precondition(shown != nil && shown == expected)
    }
}
let pair: Set<String> = ["tool","vpn"]
let single = Policy.makePlan(selection:pair,running:pair,own:"self",revealing:"tool")!
precondition(single.applications.contains("tool") && !single.applications.contains("vpn"))
precondition(Policy.makePlan(selection:pair,running:pair,own:"self",revealing:"unknown") ==
             Policy.makePlan(selection:pair,running:pair,own:"self"))
let secondary = CGRect(x:1700,y:-42,width:32,height:24)
precondition(Reveal.isMenuFrame(secondary,on:displays[1]))
precondition(!Reveal.isMenuFrame(secondary,on:displays[0]))
precondition(!Reveal.isMenuFrame(.zero,on:displays[0]))
precondition(!Reveal.isMenuFrame(CGRect(x:400,y:100,width:20,height:20),on:displays[0]))
precondition(!Reveal.isMenuFrame(CGRect(x:-500,y:0,width:20,height:20),on:displays[0]))
print("PASS: external apps, selective reveal across workspace changes, restore, display bounds")
var noMenu = PopupSession(before:[],now:5,manual:false)
precondition(!noMenu.shouldHide([],owners:[],displays:displays,now:10.9,pressed:false))
precondition(noMenu.shouldHide([],owners:[],displays:displays,now:11,pressed:false))
print("PASS: temporary visibility, single-item release and no-popup grace period")
let baseline = window(1,42)
let related = window(2,43,101,1900,-41)
let other = window(3,72)
let owners: Set<Int32> = [42,43]
var session = PopupSession(before:[baseline], now:0,manual:false)
func hide(_ t:Double, _ windows:[PopupWindow], pressed:Bool=false) -> Bool {
    session.shouldHide(windows,owners:owners,displays:displays,now:t,pressed:pressed)
}
precondition(!hide(0.1,[related,baseline]))
precondition(!hide(4,[related,other]))
precondition(!hide(4.2,[other]))
precondition(!hide(4.8,[other],pressed:true))
precondition(hide(5,[other,baseline]))
session = PopupSession(before:[],now:0,manual:true)
precondition(!hide(9,[]))
precondition(hide(10,[other,window(4,42,0,920,320)]))
session = PopupSession(before:[baseline],now:0,manual:false)
precondition(!hide(2.2,[window(1,42,101,920)]))
precondition(hide(2.8,[]))
print("PASS: target menus, helpers, second display, unrelated windows, manual wait and dismissal")
let proxy = LiveBadge.parse("Clash Verge 2.6.0\n系统代理: off\nTUN: on\n订阅: private")!
precondition(proxy.text == "TUN" && !proxy.detail.contains("private"))
precondition(LiveBadge.parse("系统代理：开启\nTUN: off")?.text == "代理")
precondition(LiveBadge.parse("90%")?.text == "90%")
precondition(LiveBadge.parse("101%") == nil)
precondition(LiveBadge.parse("CPU 1.5 MB/s")?.text == "1.5MB")
precondition(LiveBadge.parse("PixPin v3.7.4") == nil)
print("PASS: badge filtering, battery, speed, proxy, TUN and unknown statuses")
