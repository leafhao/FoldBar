import AppKit

@main
struct AccessTests {
    static func main() {
        let selection: Set<String> = ["self", "system.6", "com.apple.MenuBarAgent", "com.apple.controlcenter",
                                      "missing", "com.example.a", "com.example.b", "com.example.c"]
        let targets = Policy.accessTargets(selection, own:"self") { $0 != "missing" }
        precondition(targets == ["com.example.a", "com.example.b", "com.example.c"])
        guard #available(macOS 27.3, *) else { return }
        var access = MenuAccess(targets:targets, allowed:["com.example.b"])
        let options = access.requestOptions(for:targets)! as NSDictionary
        let key = kAXTrustedCheckOptionTargetBundleIdentifier as String
        precondition(options[key] as? [String] == ["com.example.a","com.example.c"])
        precondition(options[kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String] as? Bool == true)
        precondition(options.count == 2)
        access.allowed = targets
        precondition(access.requestOptions(for:targets) == nil && MenuAccess().requestOptions(for:targets) == nil)
        access.allowed.remove("com.example.a")
        precondition((access.requestOptions(for:targets)! as NSDictionary)[key] as? [String] == ["com.example.a"])
        let batch = AccessRequest(displayed:["com.example.a"])
        func open(_ active:Bool = true,_ opened:Bool = false) -> Bool {
            batch.shouldOpenSettings(current:access,active:active,alreadyOpened:opened)
        }
        precondition(open() && !open(false) && !open(true,true))
        access.allowed.remove("com.example.c")
        let scoped = access.requestOptions(for:batch.displayed)! as NSDictionary
        precondition(scoped[key] as? [String] == ["com.example.a"])
        let multi = AccessRequest(displayed:access.missing)
        access.allowed.insert("com.example.a")
        precondition(!multi.shouldOpenSettings(current:access,active:true,alreadyOpened:false))
        precondition(access.requestOptions(for:batch.displayed) == nil && !open())
        precondition(!AccessRequest(displayed:[]).shouldOpenSettings(current:access,active:true,alreadyOpened:false))
        print("PASS: settings fallback, progress, dismissal and displayed targets")
        print("PASS: scoped batch, partial grant, revocation, empty list and excluded targets")
    }
}
