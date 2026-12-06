# Waystation Audio — Authoritative Library JSON Guide

Generated directly from the Swift source code in `Sources/WaystationAudioCore/` and `Sources/WaystationAudio/`. Every item is marked **confirmed in code**, **inferred**, or **unknown**.

---

## Mismatches & Findings (UI vs. Importer vs. DSP)

1. **All non-optional struct fields are required in JSON (confirmed in code)**: `SessionComposition`, `SessionStage`, `StimulusParameters`, `EnvelopeConfig`, `AmbientLayerConfig`, and `FrequencyRampConfig` use Swift's synthesized `Codable` without custom `init(from:)`. Omitting any non-optional key fails decoding even though Swift `init(...)` defines defaults.
2. **Codable bypasses `init()` clamping (confirmed in code)**: `SessionStage.init` clamps `durationSeconds >= 1.0` and `ambientGain` to `0...1`, `EnvelopeConfig.init` clamps `>= 0.0`, and `AmbientLayerConfig.init` clamps `gain` to `0...1`. `JSONDecoder` bypasses these initializers. Out-of-range values import without error; `StimulusParameters` is clamped at render time by `StimulusParameters.clamped(sampleRate:)` (`DSPRenderer.swift`), while `AmbientLayerConfig.gain` is **not clamped** in `DSPRenderer.renderOneSlot` (only the final stereo mix is hard-limited to `±0.98`).
3. **UI sliders are narrower than DSP limits (confirmed in code)**:
   - Binaural/Monaural `carrierHz` UI slider: `60...1200 Hz` (`ObservatoryView.swift`); DSP `clamped()` allows `20...nyquistSafe` (`max(2000, sampleRate * 0.45)` = `21,600 Hz` at 48 kHz).
   - Binaural/Monaural `beatHz` UI slider: `0.5...50 Hz`; AM/Isochronic UI slider: `0.5...40 Hz`; DSP `clamped()` allows `0.0...200.0 Hz`.
   - Pure Tone/AM/Isochronic `carrierHz` UI slider: `40...2000 Hz`; DSP `clamped()` allows `20...nyquistSafe`.
   - Sweep start/end UI sliders: `50...1500 Hz`; DSP `clamped()` allows `20...nyquistSafe`.
   - Session duration UI slider: `60...3600 s`; JSON `stages[].durationSeconds` has no upper limit.
4. **No array import or `PresetItem` wrapper import (confirmed in code)**: `PersistenceStore.importCompositionJSON(from:)` decodes a single `SessionComposition.self` object. Passing a JSON array `[...]` or a `PresetItem` object fails decoding.
5. **`transitionDurationSeconds` is stored metadata only (confirmed in code)**: `SessionStage.transitionDurationSeconds` is decoded, but `SessionConductor.advanceComposition(_:)` does not read it; stage transitions use `DSPRenderer.configureSmoothers(for:)`'s fixed `25 ms` (`0.025 * sampleRate`) parameter glide.
6. **`sweepDurationSeconds` vs. `stage.durationSeconds` (confirmed in code)**: `DSPRenderer.render` advances `frequencySweep` using `stimulus.sweepDurationSeconds`, independent of `SessionStage.durationSeconds`.

---

## a. File Structure, Storage, IDs & Versioning

- **Top-level JSON type (confirmed in code)**: A single `SessionComposition` JSON object (`PersistenceStore.swift:83-89`). Arrays and `PresetItem` wrappers are **not** accepted by **Import JSON**.
- **Accepted file extension (confirmed in code)**: `.json` (`UTType.json` via `NSOpenPanel.allowedContentTypes = [.json]` in `LibraryView.swift:160`).
- **Disk storage (confirmed in code)**:
  - `LibraryView.importJSON()` wraps the decoded `SessionComposition` into a `PresetItem` and calls `PersistenceStore.saveUserPreset(_:)`.
  - User presets are saved as an array `[PresetItem]` in `~/Library/Application Support/WaystationAudio/user_presets.json` (`PersistenceStore.swift:33-34, 109-112`).
- **Category assignment (confirmed in code)**: `LibraryView.importJSON()` hardcodes `category: .user` and `isBuiltIn: false` (`LibraryView.swift:164-170`).
- **ID & timestamp handling (confirmed in code)**: `id`, `createdAt`, and `updatedAt` are required keys in the JSON, but `importCompositionJSON(from:)` overwrites `comp.id = UUID()` and `comp.updatedAt = Date()` on import (`PersistenceStore.swift:86-87`), and `LibraryView.importJSON()` assigns a fresh `PresetItem.id = UUID()`.
- **Duplicate handling (confirmed in code)**: Because a new `UUID` is generated on every import, importing the same file twice creates two distinct user presets with the same `name`.
- **Schema versioning (confirmed in code)**: There is **no** `schemaVersion` field in `SessionComposition` or `PresetItem`. Unknown keys are silently ignored by `JSONDecoder`; missing required keys or type/enum mismatches throw `DecodingError`.

---

## b. Complete Field Reference

All keys are **case-sensitive** (`SessionModels.swift`, `StimulusModels.swift`, `PersistenceStore.swift`).

### Root: `SessionComposition` (`SessionModels.swift:53-80`)

| Key | Type | Req/Opt | Default (Swift `init` only) | Allowed / Range | Units | Validation Behavior | Notes |
|---|---|---|---|---|---|---|---|
| `id` | String (UUID) | Required | `UUID()` | Valid UUID string | — | Rejected if invalid UUID or missing | Overwritten with new `UUID()` on import |
| `name` | String | Required | `"Untitled Composition"` | Any string | — | Rejected if missing/non-string | Displayed as Library preset title |
| `notes` | String | Required | `""` | Any string | — | Rejected if missing/non-string | Shown on Library card (`""` shows `"Imported JSON composition"`) |
| `createdAt` | String (ISO-8601) | Required | `Date()` | ISO-8601 date-time | — | Rejected if invalid ISO-8601 | `JSONDecoder.DateDecodingStrategy.iso8601` |
| `updatedAt` | String (ISO-8601) | Required | `Date()` | ISO-8601 date-time | — | Rejected if invalid ISO-8601 | Overwritten with current `Date()` on import |
| `stages` | Array of `SessionStage` | Required | `[SessionStage()]` | `>= 1` items recommended | — | Empty `[]` decodes, but `SessionConductor.startComposition` returns early if empty | Sequential playback stages |

### `SessionStage` (`SessionModels.swift:21-50`)

| Key | Type | Req/Opt | Default (Swift `init` only) | Allowed / Range | Units | Validation Behavior | Notes |
|---|---|---|---|---|---|---|---|
| `id` | String (UUID) | Required | `UUID()` | Valid UUID string | — | Rejected if invalid UUID or missing | Stage identifier |
| `name` | String | Required | `"Stage"` | Any string | — | Rejected if missing | Shown in Observatory header while playing |
| `durationSeconds` | Number (Double) | Required | `300.0` | `>= 1.0` (`init`); any Double (`Codable`) | seconds | Not clamped on decode | Stage advances when `stageElapsedSeconds >= durationSeconds` |
| `stimulus` | `StimulusParameters` | Required | `StimulusParameters()` | Object | — | Rejected if missing/invalid | Core stimulus for this stage |
| `ambientLayers` | Array of `AmbientLayerConfig` | Required | `[]` | `0...8` active layers | — | Layers beyond index 7 are ignored (`prefix(8)`) | Rendered independently of stimulus |
| `ambientGain` | Number (Double) | Required | `0.25` | `0.0...1.0` | linear | Clamped to `0.0...1.0` in `DSPRenderer` | Stage ambient master gain |
| `frequencyRamp` | `FrequencyRampConfig` or `null` | **Optional** | `nil` | Object or `null` | — | May be omitted | Linearly ramps `carrierHz` and `beatHz` over stage |
| `transitionDurationSeconds` | Number (Double) | Required | `5.0` | `>= 0.0` | seconds | Stored only; not used by `SessionConductor` | `DSPRenderer` uses 25 ms parameter smoother |

### `FrequencyRampConfig` (`SessionModels.swift:4-18`)

| Key | Type | Req/Opt | Default | Allowed / Range | Units | Validation Behavior | Notes |
|---|---|---|---|---|---|---|---|
| `isEnabled` | Boolean | Required | `false` | `true` / `false` | — | Rejected if missing | Enables linear ramp across `stage.durationSeconds` |
| `targetCarrierHz` | Number | Required | `220.0` | `20.0...nyquistSafe` | Hz | Clamped at render time | Forces `binauralInputMode = .carrierAndBeat` during ramp |
| `targetBeatHz` | Number | Required | `8.0` | `0.0...200.0` | Hz | Clamped at render time | Linearly interpolated from `stage.stimulus.beatHz` |

### `StimulusParameters` (`StimulusModels.swift:140-298`)

| Key | Type | Req/Opt | Default (Swift `init` only) | Allowed / Range | Units | Validation Behavior | Notes |
|---|---|---|---|---|---|---|---|
| `kind` | String (`StimulusKind`) | Required | `"binaural"` | See Section c | — | Rejected if unknown | Primary stimulus type |
| `binauralInputMode` | String (`BinauralInputMode`) | Required | `"carrierAndBeat"` | `"carrierAndBeat"`, `"independentChannels"` | — | Rejected if unknown | Applies to `binaural` and `monaural` |
| `carrierHz` | Number | Required | `200.0` | `20.0...nyquistSafe` | Hz | Clamped in `DSPRenderer` | Used by `binaural`/`monaural` (`carrierAndBeat`), `pureTone`, `amplitudeModulated`, `isochronic` |
| `beatHz` | Number | Required | `6.0` | `0.0...200.0` | Hz | Clamped in `DSPRenderer` | Beat rate (`binaural`/`monaural`) or mod/pulse rate (`amplitudeModulated`/`isochronic`) |
| `leftHz` | Number | Required | `197.0` | `20.0...nyquistSafe` | Hz | Clamped in `DSPRenderer` | Used only when `binauralInputMode == "independentChannels"` |
| `rightHz` | Number | Required | `203.0` | `20.0...nyquistSafe` | Hz | Clamped in `DSPRenderer` | Used only when `binauralInputMode == "independentChannels"` |
| `waveform` | String (`PureWaveform`) | Required | `"sine"` | `"sine"`, `"triangle"`, `"square"`, `"sawtooth"` | — | Rejected if unknown | Used by `pureTone`, `amplitudeModulated`, `isochronic`, `frequencySweep` |
| `noiseColor` | String (`NoiseColor`) | Required | `"pink"` | `"white"`, `"pink"`, `"brownian"` | — | Rejected if unknown | Used when `kind == "noise"` |
| `modulationDepth` | Number | Required | `0.75` | `0.0...1.0` | ratio | Clamped in `DSPRenderer` | Used by `amplitudeModulated` |
| `pulseDutyCycle` | Number | Required | `0.5` | `0.1...0.9` | ratio | Clamped in `DSPRenderer` | Used by `isochronic` |
| `sweepStartHz` | Number | Required | `180.0` | `20.0...nyquistSafe` | Hz | Clamped in `DSPRenderer` | Used by `frequencySweep` |
| `sweepEndHz` | Number | Required | `240.0` | `20.0...nyquistSafe` | Hz | Clamped in `DSPRenderer` | Used by `frequencySweep` |
| `sweepDurationSeconds` | Number | Required | `60.0` | `>= 1.0` | seconds | Clamped `max(1.0, ...)` | Duration of sweep glide |
| `channelBalance` | Number | Required | `0.0` | `-1.0...1.0` | pan | Clamped in `DSPRenderer` | `-1.0` = full left, `0.0` = center, `+1.0` = full right |
| `stimulusGain` | Number | Required | `0.35` | `0.0...1.0` | linear | Clamped in `DSPRenderer` | Core stimulus amplitude |
| `envelope` | `EnvelopeConfig` | Required | `{"fadeInSeconds":2,"fadeOutSeconds":3}` | Object | — | Rejected if missing | Stage/session fade-in & fade-out |

### `EnvelopeConfig` (`StimulusModels.swift:129-137`)

| Key | Type | Req/Opt | Default | Allowed / Range | Units | Validation Behavior | Notes |
|---|---|---|---|---|---|---|---|
| `fadeInSeconds` | Number | Required | `2.0` | `>= 0.0` | seconds | `AudioEngineService.start` clamps `max(0.02, ...)` | Applied on `start()` |
| `fadeOutSeconds` | Number | Required | `3.0` | `>= 0.0` | seconds | `AudioEngineService.stop` clamps `max(0.02, ...)` | Applied on `stop()` |

### `AmbientLayerConfig` (`StimulusModels.swift:319-336`)

| Key | Type | Req/Opt | Default | Allowed / Range | Units | Validation Behavior | Notes |
|---|---|---|---|---|---|---|---|
| `id` | String (UUID) | Required | `UUID()` | Valid UUID string | — | Rejected if invalid UUID | Layer identifier |
| `kind` | `AmbientLayerKind` | Required | — | See Section c & f | — | Rejected if unknown | Swift synthesized enum JSON |
| `gain` | Number | Required | `0.25` | `0.0...1.0` | linear | `init()` clamps `0...1`; **not clamped** on decode or in `DSPRenderer` | Keep within `0.0...1.0` |
| `isEnabled` | Boolean | Required | `true` | `true` / `false` | — | Rejected if missing | Mute/unmute toggle |

---

## c. Complete Enumerations (Exact Raw Strings)

Confirmed in `StimulusModels.swift` and `SessionModels.swift`:

- **`StimulusKind`** (`StimulusModels.swift:9-18`):
  `"binaural"`, `"pureTone"`, `"monaural"`, `"amplitudeModulated"`, `"isochronic"`, `"noise"`, `"frequencySweep"`, `"silence"`
- **`BinauralInputMode`** (`StimulusModels.swift:114-117`):
  `"carrierAndBeat"`, `"independentChannels"`
- **`PureWaveform`** (`StimulusModels.swift:57-62`):
  `"sine"`, `"triangle"`, `"square"`, `"sawtooth"`
- **`NoiseColor`** (`StimulusModels.swift:89-93`):
  `"white"`, `"pink"`, `"brownian"`
- **`PresetCategory`** (`SessionModels.swift:82-89`, used internally in `PresetItem`, not in imported `SessionComposition` JSON):
  `"binaural"`, `"pureTone"`, `"ambient"`, `"sweep"`, `"experimental"`, `"user"`
- **Sweep curve / Transition curve**:
  - Frequency sweep is strictly **linear** (`sweepStartHz + (sweepEndHz - sweepStartHz) * t` in `DSPRenderer.swift:241`). There is no sweep-shape enum.
  - Stage transitions use a fixed **25 ms linear parameter smoother** (`SmoothedParameter` in `OscillatorDSP.swift` & `DSPRenderer.swift:348`). There is no transition-curve enum.
- **`AmbientLayerKind`** (`StimulusModels.swift:301-305`, Swift synthesized `Codable` enum):
  - `{"noiseBed": {"_0": "<NoiseColor>"}}`
  - `{"synthesizedDrone": {"baseHz": <Double>, "detuneCents": <Double>}}`
  - `{"audioFile": {"id": "<UUID>", "name": "<String>", "path": "<String>"}}`

---

## d. Hard Limits Table

| Parameter | Min | Max | Where Enforced | Notes |
|---|---|---|---|---|
| `carrierHz` | `20.0` Hz | `max(2000.0, sampleRate * 0.45)` Hz | Playback (`StimulusParameters.clamped`) | `21,600 Hz` at 48 kHz; UI slider is `60...1200` (binaural/monaural) or `40...2000` (pureTone/AM/iso) |
| `beatHz` | `0.0` Hz | `200.0` Hz | Playback (`StimulusParameters.clamped`) | UI slider is `0.5...50` (binaural/monaural) or `0.5...40` (AM/iso) |
| `leftHz` / `rightHz` | `20.0` Hz | `max(2000.0, sampleRate * 0.45)` Hz | Playback (`StimulusParameters.clamped`) | UI slider is `60...1200` |
| `modulationDepth` | `0.0` | `1.0` | Playback (`StimulusParameters.clamped`) | Not exposed as a slider in Observatory UI |
| `pulseDutyCycle` | `0.1` | `0.9` | Playback (`StimulusParameters.clamped`) | Not exposed as a slider in Observatory UI |
| `sweepStartHz` / `sweepEndHz` | `20.0` Hz | `max(2000.0, sampleRate * 0.45)` Hz | Playback (`StimulusParameters.clamped`) | UI slider is `50...1500` |
| `sweepDurationSeconds` | `1.0` s | unbounded | Playback (`StimulusParameters.clamped`) | — |
| `channelBalance` | `-1.0` | `+1.0` | Playback (`StimulusParameters.clamped`) | UI slider `-1.0...1.0` |
| `stimulusGain` | `0.0` | `1.0` | Playback (`StimulusParameters.clamped`) | UI warning if `> 0.75` |
| `ambientGain` (stage) | `0.0` | `1.0` | Playback (`DSPRenderer.configureSmoothers`) | — |
| `ambientLayers[].gain` | `0.0` | `1.0` | Swift `init()` only (**not** on JSON decode) | Keep `0.0...1.0` in JSON |
| `synthesizedDrone.baseHz` | `20.0` Hz | `sampleRate * 0.25` Hz | Playback (`DSPRenderer.renderOneSlot`) | `12,000 Hz` at 48 kHz |
| `durationSeconds` (stage) | `1.0` s (`init`) | unbounded | `SessionStage.init` only | `ObservatoryView` duration slider is `60...3600` s |
| `fadeInSeconds` / `fadeOutSeconds` | `0.02` s | unbounded | Playback (`AudioEngineService.start/stop`) | Prevents click on start/stop |
| Master `outputGain` | `0.0` | `1.0` | Playback (`DSPRenderer.configureSmoothers`) | Startup default `0.25` (`AppSettings`) |

---

## e. Composition & Multi-Stage Items

- `SessionComposition.totalDurationSeconds` is the exact sum of `stages.reduce(0.0) { $0 + $1.durationSeconds }` (`SessionModels.swift:77-79`). There is no separate `totalDuration` key in JSON.
- `SessionConductor` starts at `stages[0]` and advances sequentially when `stageElapsedSeconds >= stage.durationSeconds` (`SessionConductor.swift:169-197`).
- If `frequencyRamp` has `isEnabled: true`, `SessionConductor` linearly interpolates `carrierHz` and `beatHz` from `stage.stimulus` to `frequencyRamp.targetCarrierHz` / `targetBeatHz` over `stage.durationSeconds` (updating at 4 Hz).
- **Duration mismatch**: Because `totalDurationSeconds` is computed from `stages`, there is no composition-vs-stage duration mismatch. However, if `kind == "frequencySweep"`, `stimulus.sweepDurationSeconds` is independent of `stage.durationSeconds`.

---

## f. Ambient Layers

Up to **8** layers (`layers.prefix(8)`) are rendered in `DSPRenderer.swift`.

1. **Noise Bed**:
   ```json
   { "id": "...", "kind": { "noiseBed": { "_0": "pink" } }, "gain": 0.25, "isEnabled": true }
   ```
   Generates white (`0 dB/oct`), pink (`-3 dB/oct`, Paul Kellet 7-stage IIR), or Brownian (`-6 dB/oct`, leaky integrator).
2. **Synthesized Drone**:
   ```json
   { "id": "...", "kind": { "synthesizedDrone": { "baseHz": 110.0, "detuneCents": 4.0 } }, "gain": 0.20, "isEnabled": true }
   ```
   Sums 3 sine oscillators (`DSPRenderer.swift:398-406`): fundamental (`baseHz`), fifth (`baseHz * 1.5 * detuneRatio` × `0.45`), and octave (`baseHz * 2.0 / detuneRatio` × `0.25`), where `detuneRatio = pow(2.0, detuneCents / 1200.0)`, scaled by `0.45 * gain`. **No LFO and no filter** are present.
3. **Local Audio Recording**:
   ```json
   { "id": "...", "kind": { "audioFile": { "id": "...", "name": "rain.wav", "path": "/abs/path/rain.wav" } }, "gain": 0.30, "isEnabled": true }
   ```
   - Uses a plain filesystem `path` string (not a security-scoped bookmark, not embedded audio).
   - Supported formats: anything readable by `AVAudioFile(forReading:)` (WAV, AIFF, CAF, MP3, M4A/AAC, FLAC on macOS 13.5+).
   - Loops seamlessly with linear sample-rate interpolation (`AudioEngineService.preloadAudioFile` decodes into memory off the audio thread).
   - **Sandboxing/Permissions**: Waystation Audio is currently built without App Sandbox (`build_app.sh`), so readable paths under `/Users/...` load directly if `FileManager.default.fileExists(atPath: path)` is true. Missing files silently render silence (`RenderAmbientSlotType.empty`).

---

## g. Derived-Value Rules (`StimulusModels.swift:195-254`)

- When `kind` is `"binaural"` or `"monaural"`:
  - If `binauralInputMode == "carrierAndBeat"` (**wins over `leftHz`/`rightHz`**):
    - `resolvedLeftHz = max(1.0, carrierHz - beatHz * 0.5)`
    - `resolvedRightHz = max(1.0, carrierHz + beatHz * 0.5)`
  - If `binauralInputMode == "independentChannels"` (**wins over `carrierHz`/`beatHz`**):
    - `resolvedLeftHz = max(1.0, leftHz)`
    - `resolvedRightHz = max(1.0, rightHz)`
  - UI-displayed values:
    - `resolvedBeatHz = abs(resolvedRightHz - resolvedLeftHz)`
    - `resolvedCarrierHz = (resolvedLeftHz + resolvedRightHz) * 0.5`
- When `kind` is `"pureTone"`, `"amplitudeModulated"`, or `"isochronic"`:
  - `resolvedLeftHz = resolvedRightHz = resolvedCarrierHz = max(1.0, carrierHz)`
  - `resolvedBeatHz = (kind == .pureTone) ? 0.0 : max(0.0, beatHz)`

---

## h. Error Behavior & Debugging

- **Rejected files**: `LibraryView.importJSON()` catches any `Error` from `PersistenceStore.importCompositionJSON(from:)` and displays `"Import failed: \(error.localizedDescription)"`.
  - Top-level array (`13_invalid_array_wrapper.json`) → `DecodingError.typeMismatch` ("Expected to decode Dictionary<String, Any> but found an array instead.")
  - Missing required keys (`14_invalid_missing_required_key.json`) → `DecodingError.keyNotFound`
  - Unknown enum raw string (`15_invalid_unknown_enum.json`) → `DecodingError.dataCorrupted` ("Cannot initialize StimulusKind from invalid String value ...")
- **Partial imports**: Not possible; `JSONDecoder` is all-or-nothing per file.
- **Debugging a file that imports but sounds wrong**:
  1. Check `binauralInputMode` — if `"carrierAndBeat"`, `leftHz`/`rightHz` are ignored; if `"independentChannels"`, `carrierHz`/`beatHz` are ignored.
  2. Check `stimulusGain` and `ambientGain` — if `0.0`, that bus is silent.
  3. Check `ambientLayers[].isEnabled` — `false` mutes the layer.
  4. Enable **Telemetry** in Observatory to verify FFT peak frequencies and L/R RMS levels.

---

## i. Safety-Related Constraints in Code

- **Startup Output Gain**: `AppSettings.defaultOutputGain = 0.25` (25%). JSON files **cannot** override `outputGain` (master gain is controlled by the Observatory slider / Settings).
- **Hard Peak Limiter (`DSPRenderer.swift:318-323`)**: Every output sample is hard-clamped to `[-0.98, +0.98]`, and `clippingDetected` is latched if pre-clamp `abs(mix) > 0.999`.
- **Click-Free Ramps**: `fadeInSeconds` / `fadeOutSeconds` are clamped to `>= 0.02 s` on `start`/`stop`, and live parameter edits glide over `25 ms`.
- **SPL Disclaimer**: Waystation Audio cannot measure physical headphone dB SPL; `ObservatoryView` warns when `stimulusGain > 0.75`.

---

## j. Worked Examples

All 15 example files live in `docs/examples/` and are verified by `WaystationTestSuite.testLibraryJSONExamplesImportAndValidation` in `Tests/WaystationAudioTests/WaystationAudioTests.swift`:

- **Valid (12)**: `01_minimal.json`, `02_full_feature.json`, `03_stimulus_binaural.json`, `04_stimulus_monaural.json`, `05_stimulus_pure_tone.json`, `06_stimulus_amplitude_modulated.json`, `07_stimulus_isochronic.json`, `08_stimulus_noise.json`, `09_stimulus_frequency_sweep.json`, `10_stimulus_silence.json`, `11_multi_stage_composition.json`, `12_ambient_layers.json`.
- **Deliberately Invalid (3)**:
  - `13_invalid_array_wrapper.json` → fails with `DecodingError.typeMismatch` (top-level arrays are unsupported).
  - `14_invalid_missing_required_key.json` → fails with `DecodingError.keyNotFound`.
  - `15_invalid_unknown_enum.json` → fails with `DecodingError.dataCorrupted`.

---

## LLM Authoring Prompt

Copy and paste the block below into any AI assistant to generate valid Waystation Audio Library JSON files:

```text
You are generating a Library JSON file for Waystation Audio (macOS).
Output ONLY raw valid JSON matching the exact SessionComposition structure below. Do NOT wrap in an array, do NOT wrap in PresetItem, and do NOT omit any required keys (Swift synthesized Codable requires every non-optional field).

RULES & LIMITS:
- Top-level object keys (all required): id (UUID), name (String), notes (String), createdAt (ISO-8601 e.g. "2026-12-06T00:00:00Z"), updatedAt (ISO-8601), stages (array of >=1 SessionStage).
- SessionStage keys (all required except frequencyRamp): id (UUID), name (String), durationSeconds (number >= 1.0), stimulus (object), ambientLayers (array, max 8), ambientGain (0.0..1.0), transitionDurationSeconds (number >= 0.0), frequencyRamp (optional: {"isEnabled": Bool, "targetCarrierHz": 20..21600, "targetBeatHz": 0..200}).
- StimulusParameters keys (all 16 required):
  - kind: "binaural" | "pureTone" | "monaural" | "amplitudeModulated" | "isochronic" | "noise" | "frequencySweep" | "silence"
  - binauralInputMode: "carrierAndBeat" | "independentChannels"
  - carrierHz: 20..21600 (recommended 80..1000 for binaural)
  - beatHz: 0..200 (recommended 0.5..40)
  - leftHz, rightHz: 20..21600
  - waveform: "sine" | "triangle" | "square" | "sawtooth"
  - noiseColor: "white" | "pink" | "brownian"
  - modulationDepth: 0.0..1.0
  - pulseDutyCycle: 0.1..0.9
  - sweepStartHz, sweepEndHz: 20..21600
  - sweepDurationSeconds: >= 1.0
  - channelBalance: -1.0..1.0
  - stimulusGain: 0.0..1.0 (keep <= 0.5 conservative)
  - envelope: {"fadeInSeconds": >=0, "fadeOutSeconds": >=0}
- AmbientLayerConfig keys (all required): id (UUID), gain (0.0..1.0), isEnabled (Bool), kind (one of):
  - {"noiseBed": {"_0": "white" | "pink" | "brownian"}}
  - {"synthesizedDrone": {"baseHz": >=20, "detuneCents": number}}
  - {"audioFile": {"id": UUID, "name": String, "path": AbsolutePathString}}

EXAMPLE 1 (Minimal 20-min 14 Hz Beta Binaural + Light Pink Noise):
{
  "id": "11111111-1111-4111-8111-111111111101",
  "name": "20m Focus 14 Hz + Pink Noise",
  "notes": "200 Hz carrier, 14 Hz binaural beat, light pink noise bed.",
  "createdAt": "2026-12-06T00:00:00Z",
  "updatedAt": "2026-12-06T00:00:00Z",
  "stages": [
    {
      "id": "22222222-2222-4222-8222-222222222201",
      "name": "14 Hz Focus",
      "durationSeconds": 1200,
      "stimulus": {
        "kind": "binaural",
        "binauralInputMode": "carrierAndBeat",
        "carrierHz": 200,
        "beatHz": 14,
        "leftHz": 193,
        "rightHz": 207,
        "waveform": "sine",
        "noiseColor": "pink",
        "modulationDepth": 0.75,
        "pulseDutyCycle": 0.5,
        "sweepStartHz": 180,
        "sweepEndHz": 240,
        "sweepDurationSeconds": 60,
        "channelBalance": 0,
        "stimulusGain": 0.30,
        "envelope": {"fadeInSeconds": 3, "fadeOutSeconds": 4}
      },
      "ambientLayers": [
        {"id": "33333333-3333-4333-8333-333333333301", "kind": {"noiseBed": {"_0": "pink"}}, "gain": 0.18, "isEnabled": true}
      ],
      "ambientGain": 0.20,
      "transitionDurationSeconds": 5
    }
  ]
}

EXAMPLE 2 (Multi-stage with Frequency Ramp & Drone):
{
  "id": "11111111-1111-4111-8111-111111111102",
  "name": "15m Settle & Ramp",
  "notes": "5m drone settle, 10m 8 Hz -> 5 Hz binaural ramp.",
  "createdAt": "2026-12-06T00:00:00Z",
  "updatedAt": "2026-12-06T00:00:00Z",
  "stages": [
    {
      "id": "22222222-2222-4222-8222-222222222202",
      "name": "Drone Settle",
      "durationSeconds": 300,
      "stimulus": {
        "kind": "silence", "binauralInputMode": "carrierAndBeat", "carrierHz": 200, "beatHz": 8,
        "leftHz": 196, "rightHz": 204, "waveform": "sine", "noiseColor": "pink",
        "modulationDepth": 0.75, "pulseDutyCycle": 0.5, "sweepStartHz": 180, "sweepEndHz": 240,
        "sweepDurationSeconds": 60, "channelBalance": 0, "stimulusGain": 0.0,
        "envelope": {"fadeInSeconds": 3, "fadeOutSeconds": 3}
      },
      "ambientLayers": [
        {"id": "33333333-3333-4333-8333-333333333302", "kind": {"synthesizedDrone": {"baseHz": 110, "detuneCents": 4}}, "gain": 0.2, "isEnabled": true}
      ],
      "ambientGain": 0.25,
      "transitionDurationSeconds": 5
    },
    {
      "id": "22222222-2222-4222-8222-222222222203",
      "name": "Ramped Binaural",
      "durationSeconds": 600,
      "stimulus": {
        "kind": "binaural", "binauralInputMode": "carrierAndBeat", "carrierHz": 200, "beatHz": 8,
        "leftHz": 196, "rightHz": 204, "waveform": "sine", "noiseColor": "pink",
        "modulationDepth": 0.75, "pulseDutyCycle": 0.5, "sweepStartHz": 180, "sweepEndHz": 240,
        "sweepDurationSeconds": 60, "channelBalance": 0, "stimulusGain": 0.30,
        "envelope": {"fadeInSeconds": 2, "fadeOutSeconds": 4}
      },
      "ambientLayers": [],
      "ambientGain": 0.0,
      "frequencyRamp": {"isEnabled": true, "targetCarrierHz": 190, "targetBeatHz": 5},
      "transitionDurationSeconds": 5
    }
  ]
}
```
