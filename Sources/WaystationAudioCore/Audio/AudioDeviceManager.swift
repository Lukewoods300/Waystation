import Foundation
import CoreAudio
import AudioToolbox

public struct AudioOutputDevice: Identifiable, Equatable, Hashable {
    public let deviceID: AudioDeviceID
    public let uid: String
    public let name: String
    public let sampleRate: Double
    public let outputChannels: Int
    public let isDefault: Bool

    public var id: String { uid }
}

/// Core Audio hardware device enumerator and route-change monitor for macOS.
public final class AudioDeviceManager: ObservableObject {
    @Published public private(set) var outputDevices: [AudioOutputDevice] = []
    @Published public private(set) var defaultDeviceUID: String?

    public var onRouteChanged: (() -> Void)?

    private var listenerInstalled = false

    public init() {
        refreshDevices()
        installHardwareListeners()
    }

    deinit {
        removeHardwareListeners()
    }

    public func refreshDevices() {
        let defaultID = getDefaultOutputDeviceID()
        var devices: [AudioOutputDevice] = []

        var propAddress = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )

        var dataSize: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &propAddress, 0, nil, &dataSize) == noErr else {
            return
        }

        let count = Int(dataSize) / MemoryLayout<AudioDeviceID>.size
        var deviceIDs = [AudioDeviceID](repeating: 0, count: count)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &propAddress, 0, nil, &dataSize, &deviceIDs) == noErr else {
            return
        }

        for id in deviceIDs {
            let outChannels = getOutputChannelCount(deviceID: id)
            guard outChannels > 0 else { continue }
            let name = getDeviceStringProperty(deviceID: id, selector: kAudioDevicePropertyDeviceNameCFString) ?? "Audio Device \(id)"
            let uid = getDeviceStringProperty(deviceID: id, selector: kAudioDevicePropertyDeviceUID) ?? "\(id)"
            let sr = getNominalSampleRate(deviceID: id)
            devices.append(AudioOutputDevice(
                deviceID: id,
                uid: uid,
                name: name,
                sampleRate: sr,
                outputChannels: outChannels,
                isDefault: id == defaultID
            ))
        }

        DispatchQueue.main.async {
            self.outputDevices = devices
            self.defaultDeviceUID = devices.first(where: { $0.isDefault })?.uid
        }
    }

    public func deviceID(forUID uid: String) -> AudioDeviceID? {
        outputDevices.first(where: { $0.uid == uid })?.deviceID
    }

    public func getDefaultOutputDeviceID() -> AudioDeviceID {
        var deviceID = AudioDeviceID(0)
        var dataSize = UInt32(MemoryLayout<AudioDeviceID>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &dataSize, &deviceID)
        return deviceID
    }

    public func getNominalSampleRate(deviceID: AudioDeviceID) -> Double {
        var sr: Float64 = 48000.0
        var dataSize = UInt32(MemoryLayout<Float64>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyNominalSampleRate,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        AudioObjectGetPropertyData(deviceID, &address, 0, nil, &dataSize, &sr)
        return sr > 0 ? sr : 48000.0
    }

    private func getOutputChannelCount(deviceID: AudioDeviceID) -> Int {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyStreamConfiguration,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        var dataSize: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(deviceID, &address, 0, nil, &dataSize) == noErr, dataSize > 0 else {
            return 0
        }
        let rawBuffer = UnsafeMutableRawPointer.allocate(byteCount: Int(dataSize), alignment: MemoryLayout<AudioBufferList>.alignment)
        defer { rawBuffer.deallocate() }
        let bufferList = rawBuffer.assumingMemoryBound(to: AudioBufferList.self)
        guard AudioObjectGetPropertyData(deviceID, &address, 0, nil, &dataSize, bufferList) == noErr else {
            return 0
        }
        let buffers = UnsafeMutableAudioBufferListPointer(bufferList)
        return buffers.reduce(0) { $0 + Int($1.mNumberChannels) }
    }

    private func getDeviceStringProperty(deviceID: AudioDeviceID, selector: AudioObjectPropertySelector) -> String? {
        var address = AudioObjectPropertyAddress(
            mSelector: selector,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var cfStr: CFString = "" as CFString
        var dataSize = UInt32(MemoryLayout<CFString>.size)
        let status = withUnsafeMutablePointer(to: &cfStr) { ptr in
            AudioObjectGetPropertyData(deviceID, &address, 0, nil, &dataSize, ptr)
        }
        guard status == noErr else { return nil }
        return cfStr as String
    }

    private func installHardwareListeners() {
        guard !listenerInstalled else { return }
        listenerInstalled = true
        var devicesAddr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var defaultAddr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let selfPtr = Unmanaged.passUnretained(self).toOpaque()
        AudioObjectAddPropertyListener(AudioObjectID(kAudioObjectSystemObject), &devicesAddr, hardwarePropertyListener, selfPtr)
        AudioObjectAddPropertyListener(AudioObjectID(kAudioObjectSystemObject), &defaultAddr, hardwarePropertyListener, selfPtr)
    }

    private func removeHardwareListeners() {
        guard listenerInstalled else { return }
        listenerInstalled = false
        var devicesAddr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var defaultAddr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let selfPtr = Unmanaged.passUnretained(self).toOpaque()
        AudioObjectRemovePropertyListener(AudioObjectID(kAudioObjectSystemObject), &devicesAddr, hardwarePropertyListener, selfPtr)
        AudioObjectRemovePropertyListener(AudioObjectID(kAudioObjectSystemObject), &defaultAddr, hardwarePropertyListener, selfPtr)
    }
}

private func hardwarePropertyListener(
    _ inObjectID: AudioObjectID,
    _ inNumberAddresses: UInt32,
    _ inAddresses: UnsafePointer<AudioObjectPropertyAddress>,
    _ inClientData: UnsafeMutableRawPointer?
) -> OSStatus {
    guard let clientData = inClientData else { return noErr }
    let manager = Unmanaged<AudioDeviceManager>.fromOpaque(clientData).takeUnretainedValue()
    DispatchQueue.main.async {
        manager.refreshDevices()
        manager.onRouteChanged?()
    }
    return noErr
}
