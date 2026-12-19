import CoreAudio
import Foundation
import Testing
@testable import OpenNOW

/// The UID → device resolution the picker, the Settings mic test and the capture device all share.
/// A hosted runner reports no input device, so cases needing a real UID are skipped, not failed.
@Suite struct OPNCoreAudioDeviceLookupTests {
    private enum InputDeviceGate {
        static let isAvailable = !OPNCoreAudioDeviceLookup.allInputDevices().isEmpty
        static let skipReason = "Needs a real CoreAudio input device; a hosted runner reports none."
    }

    private enum OutputDeviceGate {
        static let isAvailable = !OPNCoreAudioDeviceLookup.allOutputDevices().isEmpty
        static let skipReason = "Needs a real CoreAudio output device; a hosted runner reports none."
    }

    private func inputDevices() throws -> [AudioDeviceID] {
        let devices = OPNCoreAudioDeviceLookup.allInputDevices()
        try #require(!devices.isEmpty, "a CoreAudio input device")
        return devices
    }

    private func inputDeviceUID(_ device: AudioDeviceID) throws -> String {
        try #require(OPNCoreAudioDeviceLookup.uid(of: device), "a UID for device \(device)")
    }

    @Test func anUnusableUIDResolvesToTheSystemDefaultInput() {
        let fallback = OPNCoreAudioDeviceLookup.defaultInputDevice()
        #expect(OPNCoreAudioDeviceLookup.resolvedInputDevice(matching: nil) == fallback)
        #expect(OPNCoreAudioDeviceLookup.resolvedInputDevice(matching: "") == fallback)
        #expect(OPNCoreAudioDeviceLookup.resolvedInputDevice(matching: "no-such-microphone-\(UUID().uuidString)") == fallback)
        #expect(OPNCoreAudioDeviceLookup.inputDevice(matching: "") == nil)
        #expect(OPNCoreAudioDeviceLookup.inputDevice(matching: "no-such-microphone") == nil)
        #expect(OPNCoreAudioDeviceLookup.uid(of: AudioDeviceID(kAudioObjectUnknown)) == nil)
    }

    @Test(.enabled(if: InputDeviceGate.isAvailable, Comment(rawValue: InputDeviceGate.skipReason)))
    func aPresentUIDResolvesToItsOwnDevice() throws {
        let device = try inputDevices()[0]
        let uid = try inputDeviceUID(device)
        #expect(!uid.isEmpty)
        #expect(OPNCoreAudioDeviceLookup.resolvedInputDevice(matching: uid) == device)
        #expect(OPNCoreAudioDeviceLookup.inputDevice(matching: uid) == device)
    }

    @Test func everyEnumeratedDeviceIsInputCapable() {
        for device in OPNCoreAudioDeviceLookup.allInputDevices() {
            #expect(device != AudioDeviceID(kAudioObjectUnknown))
            #expect(OPNCoreAudioDeviceLookup.uid(of: device) != nil, "device \(device) has no UID")
        }
    }

    // MARK: - Output devices

    @Test func anUnusableOutputUIDResolvesToTheSystemDefaultOutput() {
        let fallback = OPNCoreAudioDeviceLookup.defaultOutputDevice()
        #expect(OPNCoreAudioDeviceLookup.resolvedOutputDevice(matching: nil) == fallback)
        #expect(OPNCoreAudioDeviceLookup.resolvedOutputDevice(matching: "") == fallback)
        #expect(OPNCoreAudioDeviceLookup.resolvedOutputDevice(matching: "no-such-speaker-\(UUID().uuidString)") == fallback)
        #expect(OPNCoreAudioDeviceLookup.outputDevice(matching: "") == nil)
        #expect(OPNCoreAudioDeviceLookup.outputDevice(matching: "no-such-speaker") == nil)
    }

    @Test(.enabled(if: OutputDeviceGate.isAvailable, Comment(rawValue: OutputDeviceGate.skipReason)))
    func aPresentOutputUIDResolvesToItsOwnDevice() throws {
        let device = try #require(OPNCoreAudioDeviceLookup.allOutputDevices().first, "a CoreAudio output device")
        let uid = try #require(OPNCoreAudioDeviceLookup.uid(of: device), "a UID for device \(device)")
        #expect(!uid.isEmpty)
        #expect(OPNCoreAudioDeviceLookup.resolvedOutputDevice(matching: uid) == device)
        #expect(OPNCoreAudioDeviceLookup.outputDevice(matching: uid) == device)
    }

    /// The picker's rows and the device's resolution have to agree: every enumerated output device
    /// carries a UID, and the two directions of the lookup use the same set.
    @Test func everyEnumeratedOutputDeviceIsOutputCapable() {
        for device in OPNCoreAudioDeviceLookup.allOutputDevices() {
            #expect(device != AudioDeviceID(kAudioObjectUnknown))
            #expect(OPNCoreAudioDeviceLookup.uid(of: device) != nil, "device \(device) has no UID")
        }
    }

    /// A capture-only interface must not become a row the output picker offers, and vice versa.
    @Test func theTwoEnumerationsAreDisjointWhereTheHardwareIsSingleDirection() throws {
        let inputOnly = Set(OPNCoreAudioDeviceLookup.allInputDevices())
            .subtracting(OPNCoreAudioDeviceLookup.allOutputDevices())
        let outputOnly = Set(OPNCoreAudioDeviceLookup.allOutputDevices())
            .subtracting(OPNCoreAudioDeviceLookup.allInputDevices())
        // Either side may be empty on a given Mac; the assertion is that an input-only device does
        // not resolve as an output device, which is the failure a shared enumeration would cause.
        for device in inputOnly {
            let uid = try #require(OPNCoreAudioDeviceLookup.uid(of: device))
            #expect(OPNCoreAudioDeviceLookup.outputDevice(matching: uid) == nil)
        }
        for device in outputOnly {
            let uid = try #require(OPNCoreAudioDeviceLookup.uid(of: device))
            #expect(OPNCoreAudioDeviceLookup.inputDevice(matching: uid) == nil)
        }
    }

    @Test(.enabled(if: OutputDeviceGate.isAvailable, Comment(rawValue: OutputDeviceGate.skipReason)))
    func thePlayoutDeviceResolvesASavedUID() throws {
        let device = try #require(OPNCoreAudioDeviceLookup.allOutputDevices().first, "a CoreAudio output device")
        let uid = try #require(OPNCoreAudioDeviceLookup.uid(of: device))
        let audioDevice = NvstCoreAudioDevice(playoutChannelCount: 2, capturesMicrophone: false, preferredOutputDeviceUID: uid)
        #expect(audioDevice.outputDeviceState.uniqueID == uid)
        #expect(!audioDevice.outputDeviceState.isFallback)
        #expect(audioDevice.outputDeviceState.isOutputUsable)
    }

    @Test(.enabled(if: OutputDeviceGate.isAvailable, Comment(rawValue: OutputDeviceGate.skipReason)))
    func thePlayoutDeviceReportsFallbackForAMissingUID() {
        let gone = NvstCoreAudioDevice(playoutChannelCount: 2, capturesMicrophone: false, preferredOutputDeviceUID: "no-such-speaker-\(UUID().uuidString)")
        #expect(gone.outputDeviceState.isFallback)
        #expect(gone.outputDeviceState.uniqueID == OPNCoreAudioDeviceLookup.uid(of: OPNCoreAudioDeviceLookup.defaultOutputDevice()))

        let automatic = NvstCoreAudioDevice(playoutChannelCount: 2, capturesMicrophone: false)
        #expect(!automatic.outputDeviceState.isFallback, "an empty UID is Default Device, not a fallback")
    }

    /// A fallback is a resolution result, never a write to the saved device: replugging it has to
    /// return playback to the user's choice.
    @Test(.enabled(if: OutputDeviceGate.isAvailable, Comment(rawValue: OutputDeviceGate.skipReason)))
    func anOutputFallbackIsClearedWhenTheSavedDeviceIsSelected() throws {
        let device = try #require(OPNCoreAudioDeviceLookup.allOutputDevices().first, "a CoreAudio output device")
        let uid = try #require(OPNCoreAudioDeviceLookup.uid(of: device))
        let audioDevice = NvstCoreAudioDevice(playoutChannelCount: 2, capturesMicrophone: false, preferredOutputDeviceUID: "no-such-speaker-\(UUID().uuidString)")
        #expect(audioDevice.outputDeviceState.isFallback)

        audioDevice.setPreferredOutputDevice(uid: uid)
        audioDevice.drainAudioQueue()
        #expect(!audioDevice.outputDeviceState.isFallback)
        #expect(audioDevice.outputDeviceState.uniqueID == uid)

        audioDevice.setPreferredOutputDevice(uid: nil)
        audioDevice.drainAudioQueue()
        #expect(!audioDevice.outputDeviceState.isFallback, "Default Device is a choice, not a fallback")
    }

    /// Resolution is the tested behaviour, so no AudioUnit is opened: that needs a microphone the
    /// runner may not have, and it raises the macOS permission prompt.
    @Test(.enabled(if: InputDeviceGate.isAvailable, Comment(rawValue: InputDeviceGate.skipReason)))
    func theCaptureDeviceResolvesASavedUID() throws {
        let uid = try inputDeviceUID(inputDevices()[0])
        let device = NvstCoreAudioDevice(preferredInputDeviceUID: uid)
        #expect(device.captureDeviceState.uniqueID == uid)
        #expect(!device.captureDeviceState.isFallback)
    }

    @Test(.enabled(if: InputDeviceGate.isAvailable, Comment(rawValue: InputDeviceGate.skipReason)))
    func theCaptureDeviceReportsFallbackForAMissingUID() throws {
        let gone = NvstCoreAudioDevice(preferredInputDeviceUID: "no-such-microphone-\(UUID().uuidString)")
        #expect(gone.captureDeviceState.isFallback)
        let defaultUID = OPNCoreAudioDeviceLookup.uid(of: OPNCoreAudioDeviceLookup.defaultInputDevice())
        #expect(gone.captureDeviceState.uniqueID == defaultUID)

        let automatic = NvstCoreAudioDevice()
        #expect(!automatic.captureDeviceState.isFallback, "an empty UID is Default Device, not a fallback")
    }

    /// A fallback is a resolution result, never a write to the saved device: replugging it has to
    /// return capture to the user's choice.
    @Test(.enabled(if: InputDeviceGate.isAvailable, Comment(rawValue: InputDeviceGate.skipReason)))
    func aFallbackIsClearedWhenTheSavedDeviceIsSelected() async throws {
        let uid = try inputDeviceUID(inputDevices()[0])
        let device = NvstCoreAudioDevice(preferredInputDeviceUID: "no-such-microphone-\(UUID().uuidString)")
        #expect(device.captureDeviceState.isFallback)

        device.setPreferredInputDevice(uid: uid)
        device.drainAudioQueue()
        #expect(!device.captureDeviceState.isFallback)
        #expect(device.captureDeviceState.uniqueID == uid)

        device.setPreferredInputDevice(uid: nil)
        device.drainAudioQueue()
        #expect(!device.captureDeviceState.isFallback, "Default Device is a choice, not a fallback")
    }

    /// A swap rebuilds capture and only capture: the send pipeline and its RTP sequence are pinned in
    /// `NvstAudioSendPipelineTests`, and playout must not be torn down with the microphone.
    @Test(.enabled(if: OPNCoreAudioDeviceLookup.allInputDevices().contains { $0 != OPNCoreAudioDeviceLookup.defaultInputDevice() },
                   Comment(rawValue: "Needs a non-default CoreAudio input device to swap capture onto.")))
    func aDeviceSwapRebuildsCaptureWithoutTouchingPlayout() throws {
        let nonDefault = try #require(
            inputDevices().first { $0 != OPNCoreAudioDeviceLookup.defaultInputDevice() },
            "a non-default CoreAudio input device"
        )
        let uid = try inputDeviceUID(nonDefault)
        let device = NvstCoreAudioDevice(preferredInputDeviceUID: nil)
        let before = device.captureDeviceRebuildEvidence
        let playoutBefore = (device.isPlayoutRunning, device.outputSampleRate, device.outputChannels)

        device.setPreferredInputDevice(uid: uid)
        device.drainAudioQueue()
        #expect(device.captureDeviceState.uniqueID == uid)
        #expect(device.captureDeviceRebuildEvidence.rebuilds == before.rebuilds + 1)

        // Selecting the device already in use is not a swap: nothing to rebuild.
        device.setPreferredInputDevice(uid: uid)
        #expect(device.captureDeviceRebuildEvidence.rebuilds == before.rebuilds + 1)

        #expect(device.isPlayoutRunning == playoutBefore.0)
        #expect(device.outputSampleRate == playoutBefore.1)
        #expect(device.outputChannels == playoutBefore.2)
    }

    /// One physical plug fires several notifications, and each rebuild recreates an AudioUnit, so the
    /// burst has to collapse into one evaluation and must not rebuild when nothing resolved differently.
    @Test(.enabled(if: OPNCoreAudioDeviceLookup.allInputDevices().count > 1,
                   Comment(rawValue: "Needs two input devices to move capture between them.")))
    func aBurstOfDeviceNotificationsCollapsesIntoOneEvaluation() async throws {
        let devices = try inputDevices()
        let uid = try inputDeviceUID(devices[0])
        let device = NvstCoreAudioDevice(preferredInputDeviceUID: uid)
        let afterSelection = device.captureDeviceRebuildEvidence
        #expect(afterSelection.evaluations == 0, "selecting at construction is not an environment evaluation")

        for _ in 0..<8 { device.handleInputDeviceEnvironmentChange() }
        try await Task.sleep(for: .milliseconds(600))
        let evidence = device.captureDeviceRebuildEvidence
        #expect(evidence.evaluations == 1, "eight notifications ran \(evidence.evaluations) evaluations")
        #expect(evidence.rebuilds == afterSelection.rebuilds, "an unchanged environment must not rebuild")

        // A genuine change does rebuild, once per move.
        let otherDevice = try #require(devices.first { OPNCoreAudioDeviceLookup.uid(of: $0) != uid }, "a second input device")
        device.setPreferredInputDevice(uid: try inputDeviceUID(otherDevice))
        #expect(device.captureDeviceRebuildEvidence.rebuilds == afterSelection.rebuilds + 1)
    }
}
