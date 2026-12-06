import Foundation

/// Curated neutral starter presets named strictly after their acoustic parameters and structure.
public enum StarterPresets {
    public static func all() -> [PresetItem] {
        [
            pureTone220(),
            gentleBinaural6Hz(),
            pinkNoiseBed(),
            slowCarrierSweep(),
            contemplativeFourStageArc()
        ]
    }

    public static func pureTone220() -> PresetItem {
        let stim = StimulusParameters(
            kind: .pureTone,
            carrierHz: 220.0,
            waveform: .sine,
            stimulusGain: 0.30
        )
        let comp = SessionComposition(
            name: "Pure Sine 220 Hz",
            notes: "Reference continuous sine tone at 220 Hz (A3) with gentle fade-in and fade-out.",
            stages: [
                SessionStage(name: "Steady 220 Hz Sine", durationSeconds: 600, stimulus: stim)
            ]
        )
        return PresetItem(
            name: comp.name,
            category: .pureTone,
            description: "Single-frequency sine reference without upper harmonics.",
            composition: comp,
            isBuiltIn: true
        )
    }

    public static func gentleBinaural6Hz() -> PresetItem {
        let stim = StimulusParameters(
            kind: .binaural,
            binauralInputMode: .carrierAndBeat,
            carrierHz: 200.0,
            beatHz: 6.0,
            leftHz: 197.0,
            rightHz: 203.0,
            stimulusGain: 0.32
        )
        let comp = SessionComposition(
            name: "Gentle Binaural Beat (200 Hz / 6 Hz)",
            notes: "197 Hz left, 203 Hz right (6 Hz stereo difference). Requires headphones.",
            stages: [
                SessionStage(name: "200 Hz Carrier / 6 Hz Beat", durationSeconds: 900, stimulus: stim)
            ]
        )
        return PresetItem(
            name: comp.name,
            category: .binaural,
            description: "Steady 200 Hz carrier with a 6 Hz interaural frequency difference.",
            composition: comp,
            isBuiltIn: true
        )
    }

    public static func pinkNoiseBed() -> PresetItem {
        let stim = StimulusParameters(
            kind: .noise,
            noiseColor: .pink,
            stimulusGain: 0.28
        )
        let comp = SessionComposition(
            name: "Pink Noise Bed",
            notes: "Equal-energy-per-octave (-3 dB/octave) stochastic background.",
            stages: [
                SessionStage(name: "Continuous Pink Noise", durationSeconds: 1200, stimulus: stim)
            ]
        )
        return PresetItem(
            name: comp.name,
            category: .ambient,
            description: "Balanced -3 dB/octave broadband noise for masking or quiet focus.",
            composition: comp,
            isBuiltIn: true
        )
    }

    public static func slowCarrierSweep() -> PresetItem {
        let stim = StimulusParameters(
            kind: .frequencySweep,
            waveform: .sine,
            sweepStartHz: 180.0,
            sweepEndHz: 240.0,
            sweepDurationSeconds: 600.0,
            stimulusGain: 0.30
        )
        let comp = SessionComposition(
            name: "Slow Frequency Sweep (180–240 Hz)",
            notes: "Phase-continuous 10-minute sine glide from 180 Hz to 240 Hz.",
            stages: [
                SessionStage(name: "180 → 240 Hz Glide", durationSeconds: 600, stimulus: stim)
            ]
        )
        return PresetItem(
            name: comp.name,
            category: .sweep,
            description: "Gradual 10-minute linear frequency sweep.",
            composition: comp,
            isBuiltIn: true
        )
    }

    public static func contemplativeFourStageArc() -> PresetItem {
        let introAmbient = [
            AmbientLayerConfig(kind: .noiseBed(.pink), gain: 0.22),
            AmbientLayerConfig(kind: .synthesizedDrone(baseHz: 110.0, detuneCents: 4.0), gain: 0.18)
        ]
        let stage1 = SessionStage(
            name: "1. Introductory Ambient",
            durationSeconds: 300,
            stimulus: StimulusParameters(kind: .silence, stimulusGain: 0.0),
            ambientLayers: introAmbient,
            ambientGain: 0.35,
            transitionDurationSeconds: 8.0
        )
        let stage2 = SessionStage(
            name: "2. Steady Binaural (210 Hz / 8 Hz)",
            durationSeconds: 600,
            stimulus: StimulusParameters(kind: .binaural, carrierHz: 210.0, beatHz: 8.0, stimulusGain: 0.30),
            ambientLayers: introAmbient,
            ambientGain: 0.22,
            transitionDurationSeconds: 10.0
        )
        let stage3 = SessionStage(
            name: "3. Gradual Transition (8 Hz → 4 Hz)",
            durationSeconds: 600,
            stimulus: StimulusParameters(kind: .binaural, carrierHz: 210.0, beatHz: 8.0, stimulusGain: 0.28),
            ambientLayers: [AmbientLayerConfig(kind: .noiseBed(.brownian), gain: 0.22)],
            ambientGain: 0.24,
            frequencyRamp: FrequencyRampConfig(isEnabled: true, targetCarrierHz: 190.0, targetBeatHz: 4.0),
            transitionDurationSeconds: 10.0
        )
        let stage4 = SessionStage(
            name: "4. Quiet Ambient Ending",
            durationSeconds: 300,
            stimulus: StimulusParameters(kind: .silence, stimulusGain: 0.0),
            ambientLayers: [AmbientLayerConfig(kind: .noiseBed(.brownian), gain: 0.18)],
            ambientGain: 0.20,
            transitionDurationSeconds: 12.0
        )
        let comp = SessionComposition(
            name: "Four-Stage Listening Arc (30 min)",
            notes: "Compositional example: 5m ambient intro, 10m steady binaural, 10m frequency ramp, 5m quiet ambient ending.",
            stages: [stage1, stage2, stage3, stage4]
        )
        return PresetItem(
            name: comp.name,
            category: .binaural,
            description: "Structured 30-minute four-stage composition with smooth transitions.",
            composition: comp,
            isBuiltIn: true
        )
    }
}
