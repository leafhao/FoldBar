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
precondition(callbacks.count == 1)
callbacks[0](10,nil)
request(b)
precondition(dropped.isEmpty)
callbacks[1](11,nil)
precondition(dropped == [10])
request(a); lease.reset()
callbacks[2](12,nil)
precondition(dropped == [10,11,12] && results.count == 2 && lease.target == nil)
request(b); request(a)
callbacks[4](13,nil); callbacks[3](14,nil)
precondition(dropped.last == 14 && lease.target == a)
request(b); callbacks[5](nil,NSError(domain:"test",code:2))
precondition(lease.target == nil && results.last! == "test 2" && dropped.last == 13)
print("PASS: protected items, capture pause, selective reveal, replacement, cancellation, stale callbacks and recovery")
