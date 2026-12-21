import AppKit
import AudioToolbox
import CoreAudio
import CoreWLAN
import IOKit.ps

enum LiveStatus {
    private static func battery() -> LiveBadge? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
        for source in sources {
            guard let d = IOPSGetPowerSourceDescription(info,source)?.takeUnretainedValue() as? [String:Any],
                  d[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
                  let charge = d[kIOPSCurrentCapacityKey] as? Int,
                  let capacity = d[kIOPSMaxCapacityKey] as? Int, capacity > 0 else { continue }
            let percent = "\(charge * 100 / capacity)%"
            return LiveBadge(percent, (d[kIOPSIsChargingKey] as? Bool == true ? "充电中 " : "电量 ") + percent)
        }
        return nil
    }
    private static func sound() -> LiveBadge? {
        func read<T>(_ id: AudioObjectID,_ selector: AudioObjectPropertySelector,
                     _ scope: AudioObjectPropertyScope, _ initial: T) -> T? {
            var address = AudioObjectPropertyAddress(mSelector:selector,mScope:scope,mElement:kAudioObjectPropertyElementMain)
            var size = UInt32(MemoryLayout<T>.size)
            var value = initial
            let result = withUnsafeMutableBytes(of:&value) { bytes in
                AudioObjectGetPropertyData(id,&address,0,nil,&size,bytes.baseAddress!)
            }
            return result == noErr ? value : nil
        }
        guard let device = read(AudioObjectID(kAudioObjectSystemObject), kAudioHardwarePropertyDefaultOutputDevice,kAudioObjectPropertyScopeGlobal,UInt32(0)) else { return nil }
        let output = kAudioDevicePropertyScopeOutput
        if read(device,kAudioDevicePropertyMute,output,UInt32(0)) == 1 { return LiveBadge("静音","输出已静音",active:false) }
        for channel in [kAudioDevicePropertyVolumeScalar,kAudioHardwareServiceDeviceProperty_VirtualMainVolume] {
            if let volume = read(device,channel,output,Float32(0)), (0...1).contains(volume) {
                let percent = "\(Int((volume * 100).rounded()))%"
                return LiveBadge(percent, "输出音量 " + percent)
            }
        }
        return nil
    }
    static func read(_ ids: [String]) -> [String:LiveBadge] {
        var result: [String:LiveBadge] = [:]
        for id in ids {
            switch id {
            case "system.0","io.github.leafhao.WattDeck": result[id] = battery()
            case "system.5": result[id] = sound()
            case "system.6":
                if let wifi = CWWiFiClient.shared().interface() {
                    let on = wifi.powerOn()
                    result[id] = LiveBadge(on ? "开" : "关",on ? "Wi-Fi 已开启" : "Wi-Fi 已关闭",active:on)
                }
            default:
                result[id] = MenuReader.badge(id)
            }
        }
        return result
    }
}
