import Foundation

struct Plan: Equatable {
    let applications: [String]
    let system: [Int]
}

enum Policy {
    static let systemItems = [0:"电池", 1:"蓝牙", 3:"显示器", 4:"输入法", 5:"声音", 6:"Wi-Fi", 7:"屏幕镜像"]
    static let protected: Set<String> = ["com.apple.MenuBarAgent", "com.apple.controlcenter", "com.apple.systemuiserver"]
    static func makePlan(selection: Set<String>, running: Set<String>, own: String, capturing: Bool) -> Plan? {
        guard !capturing else { return nil }
        let apps = selection.intersection(running).subtracting(protected).subtracting([own])
        let system = Set(systemItems.keys.filter { selection.contains("system.\($0)") })
        guard !apps.isEmpty || !system.isEmpty else { return nil }
        return Plan(applications: running.union(protected).union([own]).subtracting(apps).sorted(),
                    system: (0...8).filter { !system.contains($0) })
    }
}

// An expansion or replacement always wins over an earlier, asynchronous activation.
final class Lease<Handle> {
    private var generation = 0
    private var active: Handle?
    private(set) var target: Plan?
    private let release: (Handle) -> Void
    init(release: @escaping (Handle) -> Void) { self.release = release }
    func reset() {
        generation += 1
        target = nil
        if let active { release(active) }
        active = nil
    }
    func request(_ plan: Plan, start: (@escaping (Handle?, Error?) -> Void) -> Void,
                 finished: @escaping (String?) -> Void) {
        guard target != plan else { return }
        target = plan
        generation += 1
        let attempt = generation
        let finish: (Handle?, Error?) -> Void = { [self] handle, error in
            guard generation == attempt else {
                if let handle { release(handle) }
                return
            }
            generation += 1
            guard let handle else {
                reset()
                finished(error.map { "\(($0 as NSError).domain) \(($0 as NSError).code)" } ?? "请求超时")
                return
            }
            let previous = active
            active = handle
            if let previous { release(previous) }
            finished(nil)
        }
        start(finish)
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
            if self?.generation == attempt { finish(nil, nil) }
        }
    }
}
