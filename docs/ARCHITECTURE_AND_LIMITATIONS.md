# Waystation Audio — Architecture & Scientific Limitations

## 1. Real-Time Audio Architecture

Waystation Audio separates real-time signal synthesis from UI state, persistence, and session orchestration:

- **Audio Host (`AudioEngineService`)**: Uses native `AVAudioEngine` and `AVAudioSourceNode` running at the active Core Audio output device's native sample rate (44.1 kHz, 48 kHz, or higher) with no unnecessary resampling.
- **Hardware Routing (`AudioDeviceManager`)**: Enumerates macOS Core Audio output devices (`kAudioHardwarePropertyDevices`) and listens for route or default-device changes (`kAudioHardwarePropertyDefaultOutputDevice`, `AVAudioEngineConfigurationChange`) to rebuild the audio graph cleanly.
- **Zero-Allocation DSP (`DSPRenderer`, `OscillatorDSP`)**:
  - Runs inside the `AVAudioSourceNode` render callback with zero heap allocations, zero disk I/O, and zero SwiftUI/AppKit calls.
  - Parameter updates use `os_unfair_lock_trylock` on an immutable `RenderSnapshot`; if the UI thread is mid-write, the audio thread retains its previous snapshot for that buffer rather than blocking.
  - All frequency, gain, balance, and envelope transitions use per-sample linear `SmoothedParameter` ramps for click-free start, pause, resume, stop, and emergency stop.
  - User-imported ambient audio files are decoded off the audio thread into pre-allocated `PreloadedAudioBuffer` instances.
- **Telemetry (`StereoAnalysisRingBuffer`, `SpectrumAnalyzer`)**:
  - A pre-allocated lock-free ring buffer streams rendered stereo frames to the UI thread, where `Accelerate` (`vDSP_fft_zrip`) computes the FFT magnitude spectrum and dominant-frequency estimates.

## 2. Signal Generation & Harmonic Tradeoffs

- **Binaural Beats**: Independent phase-continuous left and right sine oscillators (`carrier ± beat/2` or explicit L/R frequencies). Requires stereo headphone separation so the beat is perceived centrally.
- **Monaural Beats**: Two sine oscillators summed (`0.5 * (L + R)`) identically into both channels prior to output. The acoustic interference beat exists in the summed waveform itself.
- **Amplitude Modulation & Isochronic Pulses**: A single carrier modulated by a sinusoidal envelope (AM) or a smooth raised-cosine Hann pulse window (Isochronic) to avoid spectral splatter and clicks.
- **Pure Tone Waveforms**: Sine, Triangle, Square, and Sawtooth. Triangle, Square, and Sawtooth use **PolyBLEP** (Polynomial Band-Limited Step) anti-aliasing to suppress foldover distortion near Nyquist while preserving their characteristic odd/even harmonic spectra.
- **Noise Generators**: Deterministic `xorshift64*` white noise, Paul Kellet 7-stage IIR pink noise (`-3 dB/octave`), and leaky-integrator Brownian noise (`-6 dB/octave`).

## 3. Epistemic & Safety Limitations

1. **No SPL Measurement**: Waystation Audio cannot measure your physical headphone sound-pressure level (dB SPL). Output gain defaults conservatively (`25%`); always verify a comfortable listening level before beginning a session.
2. **No Guaranteed States**: Frequencies and beat rates are not presented as guaranteed methods for inducing theta, delta, gamma, lucid dreaming, healing, or specific neurological states.
3. **Observational, Not Causal**: Subjective ratings and notes in the Field Journal are private personal observations and should not be interpreted as causal scientific proof.
4. **Visualization**: The Observatory's organic field and the Telemetry panel reflect actual acoustic signal parameters and FFT estimates—never brainwave measurements.

## 4. Building, Testing, and Running

- **Run Automated Tests**:
  ```bash
  ./scripts/run_tests.sh
  ```
- **Build Native `.app` Bundle**:
  ```bash
  ./scripts/build_app.sh
  open "build/Waystation Audio.app"
  ```
- **Xcode / SwiftPM**: `Package.swift` targets macOS 13.5+ (`WaystationAudioCore`, `WaystationAudio`, `WaystationAudioTests`). Note that on machines with only Apple Command Line Tools installed (no full Xcode.app), `swift build` exits with an `xcrun --show-sdk-platform-path` error; use `./scripts/build_app.sh` and `./scripts/run_tests.sh`, which invoke `swiftc` directly against `MacOSX.sdk`.
