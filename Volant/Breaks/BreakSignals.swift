import AppKit
import CoreAudio
import CoreGraphics
import CoreMediaIO
import Darwin
import Foundation

/// Reads the system state Breaks need, without permission prompts: how long since the last
/// keyboard or pointer event, whether another app is recording from the microphone, and which
/// apps those are, so the Breaks status can say why a break waits. Nothing here opens a device or
/// reads a window or what the owner typed, and nothing read is logged or stored.
enum BreakSignals {
    /// Seconds since the last input event of any kind in this login session. It reads the event
    /// source's idle counter, not events themselves, so it needs no Input Monitoring or
    /// Accessibility grant inside the sandbox.
    static func idleSeconds() -> TimeInterval {
        guard let anyEvent = CGEventType(rawValue: ~0) else { return 0 }
        return CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: anyEvent)
    }

    /// Whether the owner seems to be in a call: another process is recording from the microphone.
    /// A camera alone doesn't count, since FaceTime and other apps run it for a preview with no
    /// call. Where macOS can't say which processes record (before macOS 14, or when the list
    /// can't be read) any running microphone or camera counts, as before.
    static func inCall() -> Bool {
        guard let recording = microphoneProcesses() else { return microphoneInUse() || cameraInUse() }
        return !recording.isEmpty
    }

    /// The names of the apps recording from the microphone, for the Breaks status, or none when
    /// macOS can't say. Read on use and kept only by the caller's view; never logged or stored.
    static func microphoneApps() -> [String] {
        var names: [String] = []
        for pid in microphoneProcesses() ?? [] {
            let name = displayName(of: pid)
            if !names.contains(name) { names.append(name) }
        }
        return names
    }

    /// Process identifiers recording from any microphone, without Volant itself (its own
    /// dictation), or nil before macOS 14 or when CoreAudio's process list can't be read. Reads
    /// CoreAudio's process objects only; no audio is opened.
    static func microphoneProcesses() -> [pid_t]? {
        guard #available(macOS 14.0, *) else { return nil }
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyProcessObjectList, mScope: kAudioObjectPropertyScopeGlobal,
                                                 mElement: kAudioObjectPropertyElementMain)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size) == noErr else { return nil }
        var processes = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard size == 0 || AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &processes) == noErr else { return nil }
        let own = ProcessInfo.processInfo.processIdentifier
        return processes.compactMap { process in
            guard uint32Property(kAudioProcessPropertyIsRunningInput, of: process) == 1,
                  let pid = pidProperty(of: process), pid != own else { return nil }
            return pid
        }
    }

    /// The name people know a recording process by: the app's name, FaceTime for the daemon that
    /// carries FaceTime and phone calls, or the process name for other background processes.
    static func displayName(of pid: pid_t) -> String {
        if let app = NSRunningApplication(processIdentifier: pid), let name = app.localizedName { return name }
        var buffer = [CChar](repeating: 0, count: 256)
        let length = proc_name(pid, &buffer, UInt32(buffer.count))
        let name = length > 0 ? String(cString: buffer) : ""
        return displayName(forProcessNamed: name)
    }

    /// The display name for a background process's name.
    static func displayName(forProcessNamed name: String) -> String {
        switch name {
        case "avconferenced": return "FaceTime"
        case "": return String(localized: "Another app", comment: "Breaks status: a process recording from the microphone whose name can't be read")
        default: return name
        }
    }

    private static func uint32Property(_ selector: AudioObjectPropertySelector, of object: AudioObjectID) -> UInt32? {
        var address = AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var value: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        return AudioObjectGetPropertyData(object, &address, 0, nil, &size, &value) == noErr ? value : nil
    }

    @available(macOS 14.0, *)
    private static func pidProperty(of process: AudioObjectID) -> pid_t? {
        var address = AudioObjectPropertyAddress(mSelector: kAudioProcessPropertyPID, mScope: kAudioObjectPropertyScopeGlobal,
                                                 mElement: kAudioObjectPropertyElementMain)
        var pid: pid_t = 0
        var size = UInt32(MemoryLayout<pid_t>.size)
        return AudioObjectGetPropertyData(process, &address, 0, nil, &size, &pid) == noErr ? pid : nil
    }

    /// Whether any audio input device is running somewhere. Reads device properties only; no
    /// audio is opened, so it needs no microphone grant.
    static func microphoneInUse() -> Bool {
        audioDevices().contains { device in
            hasInputStreams(device) && audioRunningSomewhere(device)
        }
    }

    /// Whether any camera is running somewhere. Reads device properties only; no stream is
    /// opened, so it needs no camera grant.
    static func cameraInUse() -> Bool {
        cameraDevices().contains(where: cameraRunningSomewhere)
    }

    /// The system's audio device identifiers, or none when they can't be read.
    static func audioDevices() -> [AudioObjectID] {
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDevices, mScope: kAudioObjectPropertyScopeGlobal,
                                                 mElement: kAudioObjectPropertyElementMain)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size) == noErr, size > 0 else { return [] }
        var devices = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &devices) == noErr else { return [] }
        return devices
    }

    /// Whether an audio device has input streams, so it is a microphone rather than a speaker.
    static func hasInputStreams(_ device: AudioObjectID) -> Bool {
        var address = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyStreams, mScope: kAudioObjectPropertyScopeInput,
                                                 mElement: kAudioObjectPropertyElementMain)
        var size: UInt32 = 0
        return AudioObjectGetPropertyDataSize(device, &address, 0, nil, &size) == noErr && size > 0
    }

    /// Whether any process is running the audio device.
    private static func audioRunningSomewhere(_ device: AudioObjectID) -> Bool {
        var address = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyDeviceIsRunningSomewhere, mScope: kAudioObjectPropertyScopeGlobal,
                                                 mElement: kAudioObjectPropertyElementMain)
        var running: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        return AudioObjectGetPropertyData(device, &address, 0, nil, &size, &running) == noErr && running != 0
    }

    /// The system's camera identifiers, or none when they can't be read.
    static func cameraDevices() -> [CMIOObjectID] {
        var address = CMIOObjectPropertyAddress(mSelector: CMIOObjectPropertySelector(kCMIOHardwarePropertyDevices),
                                                mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal),
                                                mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain))
        var size: UInt32 = 0
        guard CMIOObjectGetPropertyDataSize(CMIOObjectID(kCMIOObjectSystemObject), &address, 0, nil, &size) == 0, size > 0 else { return [] }
        var devices = [CMIOObjectID](repeating: 0, count: Int(size) / MemoryLayout<CMIOObjectID>.size)
        var used: UInt32 = 0
        guard CMIOObjectGetPropertyData(CMIOObjectID(kCMIOObjectSystemObject), &address, 0, nil, size, &used, &devices) == 0 else { return [] }
        return Array(devices.prefix(Int(used) / MemoryLayout<CMIOObjectID>.size))
    }

    /// Whether any process is running the camera.
    private static func cameraRunningSomewhere(_ device: CMIOObjectID) -> Bool {
        var address = CMIOObjectPropertyAddress(mSelector: CMIOObjectPropertySelector(kCMIODevicePropertyDeviceIsRunningSomewhere),
                                                mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeWildcard),
                                                mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementWildcard))
        var running: UInt32 = 0
        var used: UInt32 = 0
        return CMIOObjectGetPropertyData(device, &address, 0, nil, UInt32(MemoryLayout<UInt32>.size), &used, &running) == 0 && running != 0
    }
}
