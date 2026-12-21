import CoreGraphics
import Foundation

let running: Set<String> = ["self","music","chat","com.apple.MenuBarAgent"]
func plan(_ list: Set<String>, _ capture: Bool = false) -> Plan? {
    Policy.makePlan(selection:list,running:running,own:"self",capturing:capture)
}
precondition(plan([]) == nil)
precondition(plan(["self","missing","com.apple.MenuBarAgent","system.2","system.8"]) == nil)
precondition(plan(["music","system.6"],true) == nil)
let a = plan(["music","chat","system.6"])!
let b = plan(["music","system.6"])!
precondition(a.applications.contains("self") && !a.applications.contains("chat"))
precondition(b.applications.contains("chat") && !b.applications.contains("music"))
precondition(b.system == [0,1,2,3,4,5,7,8])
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
precondition(!lease.isApplied && lease.target == nil && results.last! == "test 2" && dropped.last == 13)
print("PASS: protected items, capture pause, selective reveal, replacement, cancellation, stale callbacks and recovery")

// Simulate a lost "input stopped" callback. A running mic must never be
// hidden by a timeout, and explicit pause must cancel recovery.
let recovery = CaptureRecovery(interval: 0.02)
var recording = true
var reads = 0
var resumes = 0
func arm() {
    recovery.start(isActive: { reads += 1; return recording }, resume: { resumes += 1 })
}
func runLoop(_ seconds: TimeInterval) {
    RunLoop.main.run(until: Date().addingTimeInterval(seconds))
}
arm()
arm()
runLoop(0.14)
precondition(reads > 0 && recovery.monitoring && resumes == 0)
recording = false
runLoop(0.14)
precondition(!recovery.monitoring && resumes == 1)
let after = reads
arm()
recovery.stop()
runLoop(0.08)
precondition(resumes == 1 && reads == after)
arm()
runLoop(0.12)
precondition(!recovery.monitoring && resumes == 2)
print("PASS: capture stop without a notification, no early resume, manual cancellation, rearming")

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
