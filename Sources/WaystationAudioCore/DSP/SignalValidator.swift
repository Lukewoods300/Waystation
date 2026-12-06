import Foundation
import AVFoundation

public struct SignalValidationReport: Equatable {
    public let sampleRate: Double
    public let durationSeconds: Double
    public let measuredLeftHz: Double
    public let measuredRightHz: Double
    public let measuredBeatHz: Double
    public let peakLeft: Float
    public let peakRight: Float
    public let rmsLeft: Float
    public let rmsRight: Float
    public let clippingDetected: Bool
    public let wavFileURL: URL?

    public init(
        sampleRate: Double,
        durationSeconds: Double,
        measuredLeftHz: Double,
        measuredRightHz: Double,
        measuredBeatHz: Double,
        peakLeft: Float,
        peakRight: Float,
        rmsLeft: Float,
        rmsRight: Float,
        clippingDetected: Bool,
        wavFileURL: URL?
    ) {
        self.sampleRate = sampleRate
        self.durationSeconds = durationSeconds
        self.measuredLeftHz = measuredLeftHz
        self.measuredRightHz = measuredRightHz
        self.measuredBeatHz = measuredBeatHz
        self.peakLeft = peakLeft
        self.peakRight = peakRight
        self.rmsLeft = rmsLeft
        self.rmsRight = rmsRight
        self.clippingDetected = clippingDetected
        self.wavFileURL = wavFileURL
    }
}

/// Offline signal validation engine that renders via `DSPRenderer` and optionally writes a WAV file
/// for external inspection and automated numerical verification.
public enum SignalValidator {
    public static func renderAndValidate(
        stimulus: StimulusParameters,
        outputGain: Double = 0.5,
        sampleRate: Double = 48000.0,
        durationSeconds: Double = 2.0,
        exportWAVTo url: URL? = nil
    ) throws -> SignalValidationReport {
        let renderer = DSPRenderer(sampleRate: sampleRate)
        let totalFrames = max(4096, Int(durationSeconds * sampleRate))
        var stim = stimulus
        stim.envelope = EnvelopeConfig(fadeInSeconds: 0.01, fadeOutSeconds: 0.01)

        var snapshot = RenderSnapshot(
            stimulus: stim,
            outputGain: outputGain,
            ambientMasterGain: 0.0,
            isPlaying: true,
            targetEnvelopeGain: 1.0,
            envelopeRampSeconds: 0.01,
            generation: 1
        )
        renderer.applySnapshot(snapshot)

        var left = [Float](repeating: 0, count: totalFrames)
        var right = [Float](repeating: 0, count: totalFrames)

        let blockSize = 512
        var offset = 0
        left.withUnsafeMutableBufferPointer { lPtr in
            right.withUnsafeMutableBufferPointer { rPtr in
                while offset < totalFrames {
                    let count = min(blockSize, totalFrames - offset)
                    renderer.render(
                        frameCount: count,
                        leftOut: lPtr.baseAddress! + offset,
                        rightOut: rPtr.baseAddress! + offset
                    )
                    offset += count
                }
            }
        }

        snapshot.isPlaying = false
        snapshot.targetEnvelopeGain = 0.0

        // Analyze steady-state middle segment (skip initial 50ms ramp)
        let skip = min(totalFrames / 4, Int(0.05 * sampleRate))
        let steadyLeft = Array(left[skip..<totalFrames])
        let steadyRight = Array(right[skip..<totalFrames])

        let fftSize = min(8192, 1 << Int(log2(Double(steadyLeft.count))))
        let analyzer = SpectrumAnalyzer(fftSize: max(512, fftSize))
        let measuredL = stim.kind == .silence || stim.kind == .noise ? 0.0 : analyzer.estimateDominantFrequency(samples: steadyLeft, sampleRate: sampleRate)
        let measuredR = stim.kind == .silence || stim.kind == .noise ? 0.0 : analyzer.estimateDominantFrequency(samples: steadyRight, sampleRate: sampleRate)

        var peakL: Float = 0.0
        var peakR: Float = 0.0
        var sumL: Double = 0.0
        var sumR: Double = 0.0
        for i in 0..<steadyLeft.count {
            let l = steadyLeft[i]
            let r = steadyRight[i]
            peakL = max(peakL, abs(l))
            peakR = max(peakR, abs(r))
            sumL += Double(l * l)
            sumR += Double(r * r)
        }
        let rmsL = Float(sqrt(sumL / Double(max(1, steadyLeft.count))))
        let rmsR = Float(sqrt(sumR / Double(max(1, steadyRight.count))))

        if let outURL = url {
            try writeWAV(left: left, right: right, sampleRate: sampleRate, to: outURL)
        }

        return SignalValidationReport(
            sampleRate: sampleRate,
            durationSeconds: durationSeconds,
            measuredLeftHz: measuredL,
            measuredRightHz: measuredR,
            measuredBeatHz: abs(measuredR - measuredL),
            peakLeft: peakL,
            peakRight: peakR,
            rmsLeft: rmsL,
            rmsRight: rmsR,
            clippingDetected: renderer.clippingDetected,
            wavFileURL: url
        )
    }

    public static func writeWAV(left: [Float], right: [Float], sampleRate: Double, to url: URL) throws {
        let frameCount = min(left.count, right.count)
        guard let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(frameCount)) else {
            throw NSError(domain: "WaystationAudio", code: 100, userInfo: [NSLocalizedDescriptionKey: "Failed to allocate PCM buffer for WAV export."])
        }
        buffer.frameLength = AVAudioFrameCount(frameCount)
        if let ch0 = buffer.floatChannelData?[0], let ch1 = buffer.floatChannelData?[1] {
            for i in 0..<frameCount {
                ch0[i] = left[i]
                ch1[i] = right[i]
            }
        }
        let file = try AVAudioFile(forWriting: url, settings: format.settings)
        try file.write(from: buffer)
    }
}
