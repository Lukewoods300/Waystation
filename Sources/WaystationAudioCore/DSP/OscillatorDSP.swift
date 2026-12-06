import Foundation

/// Zero-allocation phase-continuous oscillator & PolyBLEP anti-aliased waveform generator.
public struct PhaseOscillator {
    public private(set) var phase: Double = 0.0 // Normalized [0.0, 1.0)
    private var triangleIntegrator: Double = 0.0

    public init(initialPhase: Double = 0.0) {
        self.phase = initialPhase.truncatingRemainder(dividingBy: 1.0)
        if self.phase < 0.0 { self.phase += 1.0 }
    }

    public mutating func reset() {
        phase = 0.0
        triangleIntegrator = 0.0
    }

    @inline(__always)
    public mutating func advance(frequencyHz: Double, sampleRate: Double) -> Double {
        let dt = max(0.0, min(0.49, frequencyHz / max(1.0, sampleRate)))
        phase += dt
        if phase >= 1.0 {
            phase -= floor(phase)
        }
        return dt
    }

    @inline(__always)
    public mutating func nextSine(frequencyHz: Double, sampleRate: Double) -> Double {
        _ = advance(frequencyHz: frequencyHz, sampleRate: sampleRate)
        return sin(phase * 2.0 * Double.pi)
    }

    /// PolyBLEP residual for band-limiting discontinuities.
    @inline(__always)
    private func polyBLEP(t: Double, dt: Double) -> Double {
        if dt <= 0.0 { return 0.0 }
        if t < dt {
            let x = t / dt
            return x + x - x * x - 1.0
        } else if t > 1.0 - dt {
            let x = (t - 1.0) / dt
            return x * x + x + x + 1.0
        }
        return 0.0
    }

    @inline(__always)
    public mutating func nextSawtooth(frequencyHz: Double, sampleRate: Double) -> Double {
        let dt = advance(frequencyHz: frequencyHz, sampleRate: sampleRate)
        var value = 2.0 * phase - 1.0
        value -= polyBLEP(t: phase, dt: dt)
        return value
    }

    @inline(__always)
    public mutating func nextSquare(frequencyHz: Double, sampleRate: Double) -> Double {
        let dt = advance(frequencyHz: frequencyHz, sampleRate: sampleRate)
        var value = phase < 0.5 ? 1.0 : -1.0
        value += polyBLEP(t: phase, dt: dt)
        let shifted = (phase + 0.5).truncatingRemainder(dividingBy: 1.0)
        value -= polyBLEP(t: shifted, dt: dt)
        return value
    }

    @inline(__always)
    public mutating func nextTriangle(frequencyHz: Double, sampleRate: Double) -> Double {
        let dt = advance(frequencyHz: frequencyHz, sampleRate: sampleRate)
        var sq = phase < 0.5 ? 1.0 : -1.0
        sq += polyBLEP(t: phase, dt: dt)
        let shifted = (phase + 0.5).truncatingRemainder(dividingBy: 1.0)
        sq -= polyBLEP(t: shifted, dt: dt)
        // Leaky integration of band-limited square yields band-limited triangle
        triangleIntegrator = dt * sq + (1.0 - dt) * triangleIntegrator
        let normalized = triangleIntegrator * 4.0
        return max(-1.0, min(1.0, normalized))
    }

    @inline(__always)
    public mutating func nextSample(waveform: PureWaveform, frequencyHz: Double, sampleRate: Double) -> Double {
        switch waveform {
        case .sine:
            return nextSine(frequencyHz: frequencyHz, sampleRate: sampleRate)
        case .triangle:
            return nextTriangle(frequencyHz: frequencyHz, sampleRate: sampleRate)
        case .square:
            return nextSquare(frequencyHz: frequencyHz, sampleRate: sampleRate)
        case .sawtooth:
            return nextSawtooth(frequencyHz: frequencyHz, sampleRate: sampleRate)
        }
    }
}

/// Zero-allocation deterministic noise generator supporting White, Pink, and Brownian spectra.
public struct NoiseGenerator {
    private var state: UInt64
    // Paul Kellet pink noise filter state
    private var b0: Double = 0.0
    private var b1: Double = 0.0
    private var b2: Double = 0.0
    private var b3: Double = 0.0
    private var b4: Double = 0.0
    private var b5: Double = 0.0
    private var b6: Double = 0.0
    // Brownian integrator state
    private var brownState: Double = 0.0

    public init(seed: UInt64 = 0x5EED_CAFE_BABE_1234) {
        self.state = seed == 0 ? 0x123456789ABCDEF : seed
    }

    @inline(__always)
    public mutating func nextUniformBipolar() -> Double {
        state ^= state >> 12
        state ^= state << 25
        state ^= state >> 27
        let val = state &* 0x2545F4914F6CDD1D
        // Map upper 53 bits to [-1.0, 1.0]
        let unit = Double(val >> 11) / Double(1 << 53)
        return unit * 2.0 - 1.0
    }

    @inline(__always)
    public mutating func nextSample(color: NoiseColor) -> Double {
        let white = nextUniformBipolar()
        switch color {
        case .white:
            return white * 0.5
        case .pink:
            b0 = 0.99886 * b0 + white * 0.0555179
            b1 = 0.99332 * b1 + white * 0.0750759
            b2 = 0.96900 * b2 + white * 0.1538520
            b3 = 0.86650 * b3 + white * 0.3104856
            b4 = 0.55000 * b4 + white * 0.5329522
            b5 = -0.7616 * b5 - white * 0.0168980
            let pink = b0 + b1 + b2 + b3 + b4 + b5 + b6 + white * 0.5362
            b6 = white * 0.115926
            return max(-1.0, min(1.0, pink * 0.11))
        case .brownian:
            brownState = (brownState + 0.02 * white) / 1.02
            return max(-1.0, min(1.0, brownState * 3.2))
        }
    }
}

/// Per-sample linear ramp smoother to eliminate clicks and zipper noise.
public struct SmoothedParameter {
    public private(set) var current: Double
    public private(set) var target: Double
    private var step: Double = 0.0
    private var samplesRemaining: Int = 0

    public init(initialValue: Double) {
        self.current = initialValue
        self.target = initialValue
    }

    public mutating func setTarget(_ newTarget: Double, rampSamples: Int) {
        target = newTarget
        if rampSamples <= 1 {
            current = newTarget
            step = 0.0
            samplesRemaining = 0
        } else {
            samplesRemaining = rampSamples
            step = (newTarget - current) / Double(rampSamples)
        }
    }

    public mutating func snap(to value: Double) {
        current = value
        target = value
        step = 0.0
        samplesRemaining = 0
    }

    @inline(__always)
    public mutating func next() -> Double {
        if samplesRemaining > 0 {
            current += step
            samplesRemaining -= 1
            if samplesRemaining == 0 {
                current = target
            }
        }
        return current
    }
}
