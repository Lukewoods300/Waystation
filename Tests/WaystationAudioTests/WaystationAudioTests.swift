import Foundation
import AVFoundation
import WaystationAudioCore

#if canImport(XCTest)
import XCTest
#endif

/// Shared test assertions that run both under XCTest (Xcode) and standalone CommandLineTools test runner.
public enum WaystationTestSuite {
    public struct Failure: Error, CustomStringConvertible {
        public let description: String
    }

    private static func check(_ condition: Bool, _ message: String) throws {
        if !condition {
            throw Failure(description: message)
        }
    }

    public static func allTests() -> [(String, () throws -> Void)] {
        [
            ("testBinauralLeftRightAndBeatFrequencies", testBinauralLeftRightAndBeatFrequencies),
            ("testBinauralIndependentChannelsMode", testBinauralIndependentChannelsMode),
            ("testPureToneWaveformsAndFrequencies", testPureToneWaveformsAndFrequencies),
            ("testMonauralVsBinauralChannelDistinction", testMonauralVsBinauralChannelDistinction),
            ("testAmplitudeModulationAndIsochronic", testAmplitudeModulationAndIsochronic),
            ("testNoiseGeneratorsBounded", testNoiseGeneratorsBounded),
            ("testPhaseContinuityAcrossFrequencyChange", testPhaseContinuityAcrossFrequencyChange),
            ("testNoClippingAndGainScaling", testNoClippingAndGainScaling),
            ("testSmoothFadeInAndStop", testSmoothFadeInAndStop),
            ("testSampleRate44100Support", testSampleRate44100Support),
            ("testInvalidParameterClampingAndWarnings", testInvalidParameterClampingAndWarnings),
            ("testSessionCompositionTimingAndPersistence", testSessionCompositionTimingAndPersistence),
            ("testSignalValidatorWAVExport", testSignalValidatorWAVExport),
            ("testAmbientLayersAndBackupArchive", testAmbientLayersAndBackupArchive),
            ("testRenderDeterminismNullAndBudget", testRenderDeterminismNullAndBudget),
            ("testLibraryJSONExamplesImportAndValidation", testLibraryJSONExamplesImportAndValidation)
        ]
    }

    public static func testBinauralLeftRightAndBeatFrequencies() throws {
        let stim = StimulusParameters(
            kind: .binaural,
            binauralInputMode: .carrierAndBeat,
            carrierHz: 200.0,
            beatHz: 10.0,
            stimulusGain: 0.5
        )
        try check(abs(stim.resolvedLeftHz - 195.0) < 1e-6, "Expected left 195 Hz")
        try check(abs(stim.resolvedRightHz - 205.0) < 1e-6, "Expected right 205 Hz")
        try check(abs(stim.resolvedBeatHz - 10.0) < 1e-6, "Expected beat 10 Hz")

        let report = try SignalValidator.renderAndValidate(stimulus: stim, outputGain: 0.5, sampleRate: 48000.0, durationSeconds: 1.5)
        try check(abs(report.measuredLeftHz - 195.0) < 1.5, "Measured left \(report.measuredLeftHz) Hz != 195 Hz")
        try check(abs(report.measuredRightHz - 205.0) < 1.5, "Measured right \(report.measuredRightHz) Hz != 205 Hz")
        try check(abs(report.measuredBeatHz - 10.0) < 2.0, "Measured beat \(report.measuredBeatHz) Hz != 10 Hz")
        try check(!report.clippingDetected, "Unexpected clipping in binaural test")
    }

    public static func testBinauralIndependentChannelsMode() throws {
        let stim = StimulusParameters(
            kind: .binaural,
            binauralInputMode: .independentChannels,
            leftHz: 210.0,
            rightHz: 222.0,
            stimulusGain: 0.4
        )
        try check(abs(stim.resolvedLeftHz - 210.0) < 1e-6, "Left should be 210 Hz")
        try check(abs(stim.resolvedRightHz - 222.0) < 1e-6, "Right should be 222 Hz")
        try check(abs(stim.resolvedBeatHz - 12.0) < 1e-6, "Beat should be 12 Hz")
        try check(abs(stim.resolvedCarrierHz - 216.0) < 1e-6, "Carrier mean should be 216 Hz")
    }

    public static func testPureToneWaveformsAndFrequencies() throws {
        for wf in PureWaveform.allCases {
            let stim = StimulusParameters(kind: .pureTone, carrierHz: 330.0, waveform: wf, stimulusGain: 0.4)
            let report = try SignalValidator.renderAndValidate(stimulus: stim, outputGain: 0.5, sampleRate: 48000.0, durationSeconds: 1.0)
            try check(abs(report.measuredLeftHz - 330.0) < 2.0, "Waveform \(wf.rawValue) measured \(report.measuredLeftHz) Hz != 330 Hz")
            try check(report.peakLeft <= 0.98 && report.peakRight <= 0.98, "Peak exceeded 0.98 for \(wf.rawValue)")
            try check(report.rmsLeft > 0.05, "RMS too low for \(wf.rawValue)")
        }
    }

    public static func testMonauralVsBinauralChannelDistinction() throws {
        let sr = 48000.0
        let renderer = DSPRenderer(sampleRate: sr)
        let monaural = StimulusParameters(kind: .monaural, binauralInputMode: .carrierAndBeat, carrierHz: 200, beatHz: 8, stimulusGain: 0.5)
        renderer.applySnapshot(RenderSnapshot(stimulus: monaural, outputGain: 0.5, isPlaying: true, targetEnvelopeGain: 1.0, envelopeRampSeconds: 0.005, generation: 1))

        var left = [Float](repeating: 0, count: 1024)
        var right = [Float](repeating: 0, count: 1024)
        left.withUnsafeMutableBufferPointer { lPtr in
            right.withUnsafeMutableBufferPointer { rPtr in
                renderer.render(frameCount: 1024, leftOut: lPtr.baseAddress!, rightOut: rPtr.baseAddress!)
            }
        }
        var maxDiff: Float = 0
        for i in 0..<1024 {
            maxDiff = max(maxDiff, abs(left[i] - right[i]))
        }
        try check(maxDiff < 1e-5, "Monaural beat must produce identical L/R signals, got diff \(maxDiff)")
    }

    public static func testAmplitudeModulationAndIsochronic() throws {
        for kind in [StimulusKind.amplitudeModulated, StimulusKind.isochronic] {
            let stim = StimulusParameters(kind: kind, carrierHz: 250.0, beatHz: 5.0, stimulusGain: 0.5)
            let report = try SignalValidator.renderAndValidate(stimulus: stim, outputGain: 0.5, sampleRate: 48000.0, durationSeconds: 1.0)
            try check(report.rmsLeft > 0.02, "\(kind.rawValue) produced near-zero RMS")
            try check(!report.clippingDetected, "\(kind.rawValue) clipped unexpectedly")
        }
    }

    public static func testNoiseGeneratorsBounded() throws {
        for color in NoiseColor.allCases {
            let stim = StimulusParameters(kind: .noise, noiseColor: color, stimulusGain: 0.5)
            let report = try SignalValidator.renderAndValidate(stimulus: stim, outputGain: 0.5, sampleRate: 48000.0, durationSeconds: 0.5)
            try check(report.rmsLeft > 0.01 && report.peakLeft <= 0.98, "Noise \(color.rawValue) out of bounds")
        }
    }

    public static func testPhaseContinuityAcrossFrequencyChange() throws {
        let sr = 48000.0
        let renderer = DSPRenderer(sampleRate: sr)
        let stim1 = StimulusParameters(kind: .pureTone, carrierHz: 200.0, stimulusGain: 0.5)
        renderer.applySnapshot(RenderSnapshot(stimulus: stim1, outputGain: 1.0, isPlaying: true, targetEnvelopeGain: 1.0, envelopeRampSeconds: 0.005, generation: 1))

        var block1L = [Float](repeating: 0, count: 2048)
        var block1R = [Float](repeating: 0, count: 2048)
        block1L.withUnsafeMutableBufferPointer { lPtr in
            block1R.withUnsafeMutableBufferPointer { rPtr in
                renderer.render(frameCount: 2048, leftOut: lPtr.baseAddress!, rightOut: rPtr.baseAddress!)
            }
        }

        let stim2 = StimulusParameters(kind: .pureTone, carrierHz: 400.0, stimulusGain: 0.5)
        renderer.applySnapshot(RenderSnapshot(stimulus: stim2, outputGain: 1.0, isPlaying: true, targetEnvelopeGain: 1.0, envelopeRampSeconds: 0.005, generation: 2))

        var block2L = [Float](repeating: 0, count: 2048)
        var block2R = [Float](repeating: 0, count: 2048)
        block2L.withUnsafeMutableBufferPointer { lPtr in
            block2R.withUnsafeMutableBufferPointer { rPtr in
                renderer.render(frameCount: 2048, leftOut: lPtr.baseAddress!, rightOut: rPtr.baseAddress!)
            }
        }

        // Check boundary sample jump is smooth (no phase reset click)
        let boundaryJump = abs(block2L[0] - block1L[2047])
        try check(boundaryJump < 0.05, "Phase discontinuity detected at frequency change: jump \(boundaryJump)")
    }

    public static func testNoClippingAndGainScaling() throws {
        let stimLow = StimulusParameters(kind: .pureTone, carrierHz: 220.0, stimulusGain: 0.25)
        let stimHigh = StimulusParameters(kind: .pureTone, carrierHz: 220.0, stimulusGain: 0.50)
        let rLow = try SignalValidator.renderAndValidate(stimulus: stimLow, outputGain: 0.5, sampleRate: 48000.0, durationSeconds: 0.5)
        let rHigh = try SignalValidator.renderAndValidate(stimulus: stimHigh, outputGain: 0.5, sampleRate: 48000.0, durationSeconds: 0.5)
        let ratio = rHigh.rmsLeft / max(1e-6, rLow.rmsLeft)
        try check(abs(ratio - 2.0) < 0.1, "Expected 2x amplitude scaling, got \(ratio)")
        try check(!rHigh.clippingDetected, "Unexpected clipping")
    }

    public static func testSmoothFadeInAndStop() throws {
        let sr = 48000.0
        let renderer = DSPRenderer(sampleRate: sr)
        let stim = StimulusParameters(kind: .pureTone, carrierHz: 220.0, stimulusGain: 0.6)
        renderer.applySnapshot(RenderSnapshot(stimulus: stim, outputGain: 0.8, isPlaying: true, targetEnvelopeGain: 1.0, envelopeRampSeconds: 0.05, generation: 1))

        var bufL = [Float](repeating: 0, count: 4096)
        var bufR = [Float](repeating: 0, count: 4096)
        bufL.withUnsafeMutableBufferPointer { lPtr in
            bufR.withUnsafeMutableBufferPointer { rPtr in
                renderer.render(frameCount: 4096, leftOut: lPtr.baseAddress!, rightOut: rPtr.baseAddress!)
            }
        }
        // First sample must start near zero (click-free)
        try check(abs(bufL[0]) < 0.01, "Fade-in did not start near zero: \(bufL[0])")

        // Trigger stop fade-out
        renderer.applySnapshot(RenderSnapshot(stimulus: stim, outputGain: 0.8, isPlaying: false, targetEnvelopeGain: 0.0, envelopeRampSeconds: 0.02, generation: 2))
        bufL.withUnsafeMutableBufferPointer { lPtr in
            bufR.withUnsafeMutableBufferPointer { rPtr in
                renderer.render(frameCount: 4096, leftOut: lPtr.baseAddress!, rightOut: rPtr.baseAddress!)
            }
        }
        try check(abs(bufL[4095]) < 1e-4, "Fade-out did not reach silence: \(bufL[4095])")
    }

    public static func testSampleRate44100Support() throws {
        let stim = StimulusParameters(kind: .binaural, carrierHz: 200.0, beatHz: 6.0, stimulusGain: 0.4)
        let report = try SignalValidator.renderAndValidate(stimulus: stim, outputGain: 0.5, sampleRate: 44100.0, durationSeconds: 1.0)
        try check(abs(report.measuredLeftHz - 197.0) < 2.0, "44.1 kHz left frequency mismatch: \(report.measuredLeftHz)")
        try check(abs(report.measuredRightHz - 203.0) < 2.0, "44.1 kHz right frequency mismatch: \(report.measuredRightHz)")
    }

    public static func testInvalidParameterClampingAndWarnings() throws {
        let extreme = StimulusParameters(
            kind: .binaural,
            carrierHz: -50.0,
            beatHz: 500.0,
            stimulusGain: 2.5
        )
        let clamped = extreme.clamped(sampleRate: 48000.0)
        try check(clamped.carrierHz >= 20.0, "Negative carrier not clamped")
        try check(clamped.beatHz <= 200.0, "Beat Hz not clamped")
        try check(clamped.stimulusGain <= 1.0, "Gain not clamped")
        try check(!extreme.validationWarnings.isEmpty, "Expected validation warnings for extreme parameters")
    }

    public static func testSessionCompositionTimingAndPersistence() throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("WaystationTest_\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let store = PersistenceStore(baseDirectory: tempDir)
        let preset = StarterPresets.contemplativeFourStageArc()
        try check(abs(preset.composition.totalDurationSeconds - 1800.0) < 1e-6, "Expected 1800s total duration")

        let exportURL = tempDir.appendingPathComponent("exported_comp.json")
        try store.exportCompositionJSON(preset.composition, to: exportURL)
        let imported = try store.importCompositionJSON(from: exportURL)
        try check(imported.name == preset.composition.name, "Imported composition name mismatch")
        try check(imported.stages.count == preset.composition.stages.count, "Imported stage count mismatch")
    }

    public static func testSignalValidatorWAVExport() throws {
        let wavURL = FileManager.default.temporaryDirectory.appendingPathComponent("waystation_signal_test.wav")
        defer { try? FileManager.default.removeItem(at: wavURL) }

        let stim = StimulusParameters(kind: .binaural, carrierHz: 200.0, beatHz: 8.0, stimulusGain: 0.4)
        let report = try SignalValidator.renderAndValidate(stimulus: stim, outputGain: 0.5, sampleRate: 48000.0, durationSeconds: 0.5, exportWAVTo: wavURL)
        try check(FileManager.default.fileExists(atPath: wavURL.path), "WAV file was not created")

        let file = try AVAudioFile(forReading: wavURL)
        try check(file.length > 20000, "WAV file frame count too small: \(file.length)")
        try check(abs(file.fileFormat.sampleRate - 48000.0) < 1.0, "WAV sample rate mismatch")
        try check(report.wavFileURL == wavURL, "Report WAV URL mismatch")
    }

    public static func testAmbientLayersAndBackupArchive() throws {
        // 1. Verify ambient layers render independently even when core stimulus is silence
        let renderer = DSPRenderer(sampleRate: 48000.0)
        let silenceStim = StimulusParameters(kind: .silence, stimulusGain: 0.0)
        let slots = (
            RenderAmbientSlot(type: .noiseBed(.pink), gain: 0.3, isEnabled: true),
            RenderAmbientSlot(type: .synthesizedDrone(baseHz: 110.0, detuneCents: 4.0), gain: 0.3, isEnabled: true),
            RenderAmbientSlot(), RenderAmbientSlot(),
            RenderAmbientSlot(), RenderAmbientSlot(), RenderAmbientSlot(), RenderAmbientSlot()
        )
        renderer.applySnapshot(RenderSnapshot(
            stimulus: silenceStim,
            outputGain: 0.5,
            ambientMasterGain: 0.5,
            isPlaying: true,
            targetEnvelopeGain: 1.0,
            envelopeRampSeconds: 0.005,
            ambientSlots: slots,
            generation: 1
        ))
        var left = [Float](repeating: 0, count: 2048)
        var right = [Float](repeating: 0, count: 2048)
        left.withUnsafeMutableBufferPointer { lPtr in
            right.withUnsafeMutableBufferPointer { rPtr in
                renderer.render(frameCount: 2048, leftOut: lPtr.baseAddress!, rightOut: rPtr.baseAddress!)
            }
        }
        try check(renderer.lastRMSLeft > 0.005, "Ambient layers did not produce audio")
        try check(!renderer.clippingDetected, "Ambient layers clipped unexpectedly")

        // 2. Verify user preset + settings backup archive round-trip
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("WaystationBackupTest_\(UUID().uuidString)")
        let restoreDir = FileManager.default.temporaryDirectory.appendingPathComponent("WaystationRestoreTest_\(UUID().uuidString)")
        defer {
            try? FileManager.default.removeItem(at: tempDir)
            try? FileManager.default.removeItem(at: restoreDir)
        }
        let store = PersistenceStore(baseDirectory: tempDir)
        let customPreset = PresetItem(
            name: "Custom 210 Hz",
            category: .user,
            description: "Imported test preset",
            composition: SessionComposition(name: "Custom 210 Hz", stages: [SessionStage(name: "Tone", durationSeconds: 120)]),
            isBuiltIn: false
        )
        store.saveUserPreset(customPreset)
        let backupURL = tempDir.appendingPathComponent("backup.json")
        try store.exportBackupArchive(to: backupURL)

        let restored = PersistenceStore(baseDirectory: restoreDir)
        try restored.importBackupArchive(from: backupURL)
        try check(restored.presets.contains(where: { $0.name == "Custom 210 Hz" && !$0.isBuiltIn }), "Backup restore user preset missing")
    }

    public static func testRenderDeterminismNullAndBudget() throws {
        // Verify deterministic bit-identical rendering across all starter presets and render budget headroom
        for preset in StarterPresets.all() {
            let stage = preset.composition.stages.first ?? SessionStage()
            let r1 = DSPRenderer(sampleRate: 48000.0)
            let r2 = DSPRenderer(sampleRate: 48000.0)
            let snap = RenderSnapshot(
                stimulus: stage.stimulus,
                outputGain: 0.35,
                ambientMasterGain: stage.ambientGain,
                isPlaying: true,
                targetEnvelopeGain: 1.0,
                envelopeRampSeconds: 0.01,
                generation: 1
            )
            r1.applySnapshot(snap)
            r2.applySnapshot(snap)

            let frames = 4096
            var l1 = [Float](repeating: 0, count: frames)
            var r1b = [Float](repeating: 0, count: frames)
            var l2 = [Float](repeating: 0, count: frames)
            var r2b = [Float](repeating: 0, count: frames)
            l1.withUnsafeMutableBufferPointer { lp1 in
                r1b.withUnsafeMutableBufferPointer { rp1 in
                    r1.render(frameCount: frames, leftOut: lp1.baseAddress!, rightOut: rp1.baseAddress!)
                }
            }
            l2.withUnsafeMutableBufferPointer { lp2 in
                r2b.withUnsafeMutableBufferPointer { rp2 in
                    r2.render(frameCount: frames, leftOut: lp2.baseAddress!, rightOut: rp2.baseAddress!)
                }
            }
            var maxDiff: Float = 0
            for i in 0..<frames {
                maxDiff = max(maxDiff, max(abs(l1[i] - l2[i]), abs(r1b[i] - r2b[i])))
            }
            try check(maxDiff <= 1e-6, "Non-deterministic render diff \(maxDiff) for \(preset.name)")
            try check(r1.overrunCount == 0, "Render overrun detected for \(preset.name)")
        }
    }

    public static func testLibraryJSONExamplesImportAndValidation() throws {
        let cwd = FileManager.default.currentDirectoryPath
        let examplesDir = URL(fileURLWithPath: cwd).appendingPathComponent("docs/examples")
        let files = try FileManager.default.contentsOfDirectory(at: examplesDir, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "json" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
        try check(files.count == 15, "Expected 15 example JSON files in docs/examples, found \(files.count)")

        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("WaystationExamplesTest_\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: tempDir) }
        let store = PersistenceStore(baseDirectory: tempDir)

        for fileURL in files {
            let name = fileURL.lastPathComponent
            if name.contains("_invalid_") {
                var didThrow = false
                do {
                    _ = try store.importCompositionJSON(from: fileURL)
                } catch {
                    didThrow = true
                    if name.hasPrefix("13_") {
                        guard case DecodingError.typeMismatch = error else {
                            throw Failure(description: "Expected DecodingError.typeMismatch for \(name), got \(error)")
                        }
                    } else if name.hasPrefix("14_") {
                        guard case DecodingError.keyNotFound = error else {
                            throw Failure(description: "Expected DecodingError.keyNotFound for \(name), got \(error)")
                        }
                    } else if name.hasPrefix("15_") {
                        guard case DecodingError.dataCorrupted = error else {
                            throw Failure(description: "Expected DecodingError.dataCorrupted for \(name), got \(error)")
                        }
                    }
                }
                try check(didThrow, "Invalid example \(name) unexpectedly succeeded import")
            } else {
                let comp = try store.importCompositionJSON(from: fileURL)
                try check(!comp.name.isEmpty, "Valid example \(name) had empty name")
                try check(!comp.stages.isEmpty, "Valid example \(name) had no stages")
            }
        }
    }
}

#if canImport(XCTest)
final class WaystationAudioXCTests: XCTestCase {
    func testAllWaystationAudioSuites() throws {
        for (name, testFn) in WaystationTestSuite.allTests() {
            try testFn()
            print("PASS: \(name)")
        }
    }

    func testRenderPerformanceMeasure() {
        let renderer = DSPRenderer(sampleRate: 48000.0)
        renderer.applySnapshot(RenderSnapshot(
            stimulus: StimulusParameters(kind: .binaural, carrierHz: 200, beatHz: 6, stimulusGain: 0.35),
            outputGain: 0.35,
            isPlaying: true,
            targetEnvelopeGain: 1.0,
            envelopeRampSeconds: 0.01,
            generation: 1
        ))
        var left = [Float](repeating: 0, count: 512)
        var right = [Float](repeating: 0, count: 512)
        measure {
            left.withUnsafeMutableBufferPointer { lPtr in
                right.withUnsafeMutableBufferPointer { rPtr in
                    for _ in 0..<100 {
                        renderer.render(frameCount: 512, leftOut: lPtr.baseAddress!, rightOut: rPtr.baseAddress!)
                    }
                }
            }
        }
    }
}
#endif
