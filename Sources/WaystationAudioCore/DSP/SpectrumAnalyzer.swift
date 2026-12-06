import Foundation
import Accelerate

/// Real-time vDSP FFT spectrum analyzer operating on samples from `StereoAnalysisRingBuffer`.
/// Always runs on the UI/analysis thread, never on the real-time audio thread.
public final class SpectrumAnalyzer {
    public let fftSize: Int
    private let log2n: vDSP_Length
    private let fftSetup: FFTSetup
    private var window: [Float]
    private var realIn: [Float]
    private var imagIn: [Float]
    private var realOut: [Float]
    private var imagOut: [Float]
    private var magnitudes: [Float]

    public init(fftSize: Int = 2048) {
        let validSize = max(256, 1 << Int(log2(Double(fftSize))))
        self.fftSize = validSize
        self.log2n = vDSP_Length(log2(Double(validSize)))
        self.fftSetup = vDSP_create_fftsetup(self.log2n, FFTRadix(kFFTRadix2))!
        self.window = [Float](repeating: 0, count: validSize)
        vDSP_hann_window(&self.window, vDSP_Length(validSize), Int32(vDSP_HANN_NORM))
        self.realIn = [Float](repeating: 0, count: validSize / 2)
        self.imagIn = [Float](repeating: 0, count: validSize / 2)
        self.realOut = [Float](repeating: 0, count: validSize)
        self.imagOut = [Float](repeating: 0, count: validSize)
        self.magnitudes = [Float](repeating: 0, count: validSize / 2)
    }

    deinit {
        vDSP_destroy_fftsetup(fftSetup)
    }

    /// Computes normalized dB magnitudes [0.0 ... 1.0] for bins 0..<(fftSize/2).
    public func computeSpectrum(samples: [Float]) -> [Float] {
        guard samples.count >= fftSize else {
            return [Float](repeating: 0, count: fftSize / 2)
        }
        let start = samples.count - fftSize
        var windowed = [Float](repeating: 0, count: fftSize)
        for i in 0..<fftSize {
            windowed[i] = samples[start + i] * window[i]
        }

        // Real-to-complex FFT using split complex
        let halfN = fftSize / 2
        realIn.withUnsafeMutableBufferPointer { rPtr in
            imagIn.withUnsafeMutableBufferPointer { iPtr in
                var split = DSPSplitComplex(realp: rPtr.baseAddress!, imagp: iPtr.baseAddress!)
                windowed.withUnsafeBufferPointer { wPtr in
                    wPtr.baseAddress!.withMemoryRebound(to: DSPComplex.self, capacity: halfN) { cPtr in
                        vDSP_ctoz(cPtr, 2, &split, 1, vDSP_Length(halfN))
                    }
                }
                vDSP_fft_zrip(fftSetup, &split, 1, log2n, FFTDirection(FFT_FORWARD))

                // Scale & compute magnitudes
                var scale = 1.0 / Float(fftSize)
                vDSP_vsmul(split.realp, 1, &scale, split.realp, 1, vDSP_Length(halfN))
                vDSP_vsmul(split.imagp, 1, &scale, split.imagp, 1, vDSP_Length(halfN))
                split.imagp[0] = 0.0 // Nyquist packed in imagp[0]
                vDSP_zvabs(&split, 1, &magnitudes, 1, vDSP_Length(halfN))
            }
        }

        // Convert to normalized 0..1 dB scale (-80 dB to 0 dB)
        var normalized = [Float](repeating: 0, count: halfN)
        for i in 0..<halfN {
            let mag = max(magnitudes[i], 1e-6)
            let db = 20.0 * log10f(mag)
            normalized[i] = max(0.0, min(1.0, (db + 80.0) / 80.0))
        }
        return normalized
    }

    /// Estimates the dominant frequency in Hz from a buffer of mono samples using parabolic-interpolated FFT.
    public func estimateDominantFrequency(samples: [Float], sampleRate: Double) -> Double {
        guard samples.count >= fftSize else { return 0.0 }
        let start = samples.count - fftSize
        var windowed = [Float](repeating: 0, count: fftSize)
        for i in 0..<fftSize {
            windowed[i] = samples[start + i] * window[i]
        }

        let halfN = fftSize / 2
        var mags = [Float](repeating: 0, count: halfN)
        realIn.withUnsafeMutableBufferPointer { rPtr in
            imagIn.withUnsafeMutableBufferPointer { iPtr in
                var split = DSPSplitComplex(realp: rPtr.baseAddress!, imagp: iPtr.baseAddress!)
                windowed.withUnsafeBufferPointer { wPtr in
                    wPtr.baseAddress!.withMemoryRebound(to: DSPComplex.self, capacity: halfN) { cPtr in
                        vDSP_ctoz(cPtr, 2, &split, 1, vDSP_Length(halfN))
                    }
                }
                vDSP_fft_zrip(fftSetup, &split, 1, log2n, FFTDirection(FFT_FORWARD))
                split.imagp[0] = 0.0
                vDSP_zvabs(&split, 1, &mags, 1, vDSP_Length(halfN))
            }
        }

        var maxVal: Float = 0.0
        var maxIdx: vDSP_Length = 0
        // Skip DC bin 0
        mags.withUnsafeBufferPointer { ptr in
            vDSP_maxvi(ptr.baseAddress! + 1, 1, &maxVal, &maxIdx, vDSP_Length(halfN - 1))
        }
        let peakBin = Int(maxIdx) + 1
        var fractionalOffset = 0.0
        if peakBin > 1 && peakBin < halfN - 1 {
            let alpha = Double(mags[peakBin - 1])
            let beta = Double(mags[peakBin])
            let gamma = Double(mags[peakBin + 1])
            let denom = alpha - 2.0 * beta + gamma
            if abs(denom) > 1e-9 {
                fractionalOffset = 0.5 * (alpha - gamma) / denom
            }
        }
        return (Double(peakBin) + fractionalOffset) * (sampleRate / Double(fftSize))
    }
}
