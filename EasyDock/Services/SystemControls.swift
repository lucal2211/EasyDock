import AppKit
import CoreAudio
import AudioToolbox

// MARK: - Volume (Core Audio)

enum Volume {
    static var defaultOutputDevice: AudioDeviceID? {
        var device = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultOutputDevice,
                                                 mScope: kAudioObjectPropertyScopeGlobal,
                                                 mElement: kAudioObjectPropertyElementMain)
        let status = AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &device)
        return status == noErr && device != 0 ? device : nil
    }

    private static func address(_ selector: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector,
                                   mScope: kAudioDevicePropertyScopeOutput,
                                   mElement: kAudioObjectPropertyElementMain)
    }

    /// False e.g. for HDMI outputs, where macOS can't change the volume.
    static var isSettable: Bool {
        guard let device = defaultOutputDevice else { return false }
        var address = address(kAudioHardwareServiceDeviceProperty_VirtualMainVolume)
        var settable: DarwinBoolean = false
        guard AudioObjectHasProperty(device, &address),
              AudioObjectIsPropertySettable(device, &address, &settable) == noErr else { return false }
        return settable.boolValue
    }

    static var level: Float {
        get {
            guard let device = defaultOutputDevice else { return 0 }
            var value = Float32(0)
            var size = UInt32(MemoryLayout<Float32>.size)
            var address = address(kAudioHardwareServiceDeviceProperty_VirtualMainVolume)
            AudioObjectGetPropertyData(device, &address, 0, nil, &size, &value)
            return value
        }
        set {
            guard let device = defaultOutputDevice else { return }
            var value = Float32(min(max(newValue, 0), 1))
            var address = address(kAudioHardwareServiceDeviceProperty_VirtualMainVolume)
            AudioObjectSetPropertyData(device, &address, 0, nil, UInt32(MemoryLayout<Float32>.size), &value)
        }
    }

    static var isMuted: Bool {
        get {
            guard let device = defaultOutputDevice else { return false }
            var value = UInt32(0)
            var size = UInt32(MemoryLayout<UInt32>.size)
            var address = address(kAudioDevicePropertyMute)
            AudioObjectGetPropertyData(device, &address, 0, nil, &size, &value)
            return value != 0
        }
        set {
            guard let device = defaultOutputDevice else { return }
            var value = UInt32(newValue ? 1 : 0)
            var address = address(kAudioDevicePropertyMute)
            AudioObjectSetPropertyData(device, &address, 0, nil, UInt32(MemoryLayout<UInt32>.size), &value)
        }
    }
}

// MARK: - Brightness (private DisplayServices, built-in display)

enum Brightness {
    private typealias GetFunction = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
    private typealias SetFunction = @convention(c) (CGDirectDisplayID, Float) -> Int32

    private static let handle = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_NOW)
    private static let getFunction: GetFunction? = dlsym(handle, "DisplayServicesGetBrightness")
        .map { unsafeBitCast($0, to: GetFunction.self) }
    private static let setFunction: SetFunction? = dlsym(handle, "DisplayServicesSetBrightness")
        .map { unsafeBitCast($0, to: SetFunction.self) }

    private static var builtInDisplay: CGDirectDisplayID? {
        var count: UInt32 = 0
        CGGetOnlineDisplayList(0, nil, &count)
        var displays = [CGDirectDisplayID](repeating: 0, count: Int(count))
        CGGetOnlineDisplayList(count, &displays, &count)
        return displays.first { CGDisplayIsBuiltin($0) != 0 }
    }

    static var isAvailable: Bool { getFunction != nil && setFunction != nil && builtInDisplay != nil }

    static var level: Float {
        get {
            guard let getFunction, let display = builtInDisplay else { return 0 }
            var value: Float = 0
            _ = getFunction(display, &value)
            return value
        }
        set {
            guard let setFunction, let display = builtInDisplay else { return }
            _ = setFunction(display, min(max(newValue, 0), 1))
        }
    }
}

// MARK: - Media key tap
