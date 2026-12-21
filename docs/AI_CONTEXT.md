# Waystation — AI Context

## Product definition
Waystation is a native macOS binaural audio generator. Session definitions are declarative JSON data; the Swift application and core library interpret them and generate audio.

## Platform and toolchain contract
- Package platform: macOS 13 (`Package.swift`).
- Keep source compatible with the macOS 13 baseline.
- Project-maintenance constraint: Xcode 15.2 and Swift 5.9.x are the supported ceiling. Do not require Swift 5.10+, Swift 6, or newer SDK-only APIs.
- Avoid Observation/`@Observable` and SwiftData/macOS 14 APIs.
- Before changing package settings, verify `swift-tools-version`, target platform, installed compiler, and CI configuration.

## Architecture model
The package manifest defines:
- `WaystationAudioCore` library target at `Sources/WaystationAudioCore`.
- `WaystationAudio` executable target at `Sources/WaystationAudio`, depending on the core library.
- `WaystationAudioTests` test target at `Tests/WaystationAudioTests`, depending on the core library.
- Audio framework links are declared in `Package.swift`. Treat that manifest as the source of truth for target membership and dependencies.

Read the relevant source before assuming specific type names, ownership, or call flow. Trace the session-definition loader, session conductor/orchestrator, DSP/audio engine, and SwiftUI views from actual call sites.

## Design and runtime invariants
1. Session content should remain data-driven rather than hardcoded into UI or DSP paths.
2. Keep real-time audio rendering isolated from UI and file/network I/O.
3. Avoid allocations, blocking operations, and unpredictable work in audio render callbacks.
4. Make start/stop and interruption behavior explicit; release audio resources and cancel tasks cleanly.
5. Preserve user-facing accessibility and reduced-motion behavior where present.
6. Treat visual update frequency as a performance concern. Avoid continuously invalidating hidden or stopped views without a demonstrated need.
7. Do not alter audio signal characteristics, session timing, or persistence format without explicit task scope and tests.

## Repository navigation
- `Package.swift` — package manifest, platform, targets, and linked frameworks.
- `Sources/WaystationAudioCore/` — core library target.
- `Sources/WaystationAudio/` — executable application target.
- `Tests/WaystationAudioTests/` — core test target.
- `docs/` — user and architecture documentation; confirm exact filenames before linking.

## Validation
- `swift test` — run the package test target.
- `swift build` — compile package targets.
- Record `swift --version`, Xcode version, and macOS version for compatibility-sensitive work.
- A successful build does not prove audio output quality, device compatibility, or absence of UI performance regressions. State what was and was not exercised.

## Agent task protocol
Before editing, identify the relevant target, source files, data flow, platform API availability, and real-time constraints. After editing, report build/test evidence, toolchain versions, audio behavior not exercised, and any compatibility risk.

## Implementation map (verified repository paths)

Status labels: **VERIFIED** means the path exists in the inspected branch. The table describes file/target boundaries; inspect declarations and call sites before assuming specific type ownership.

| Layer | Paths | Agent guidance |
|---|---|---|
| Package and target graph | `Package.swift` | Authoritative target/platform/dependency manifest. Preserve macOS 13 and the declared Swift tools version. |
| App entry | `Sources/WaystationAudio/App/WaystationAudioApp.swift` | Trace app composition, environment setup, and lifecycle ownership. |
| UI | `Sources/WaystationAudio/Views/` | Includes LibraryView, MainWorkspaceView, ObservatoryView, SettingsView, TechnicalPanelView, and OrganicFieldCanvas. Keep view invalidation and rendering out of real-time audio paths. |
| Audio device/engine | `Sources/WaystationAudioCore/Audio/AudioDeviceManager.swift`, `AudioEngineService.swift` | Trace device selection, engine start/stop, interruptions, and resource cleanup. |
| DSP | `Sources/WaystationAudioCore/DSP/` | OscillatorDSP, DSPRenderer, SignalValidator, SpectrumAnalyzer, LockFreeRingBuffer. Preserve deterministic signal behavior and real-time constraints. |
| Models | `Sources/WaystationAudioCore/Models/` | AppSettings, SessionModels, StimulusModels. Treat Codable/session schema changes as compatibility-sensitive. |
| Services | `Sources/WaystationAudioCore/Services/` | PersistenceStore, SessionConductor, StarterPresets. Trace load/decode → session state → DSP configuration and save paths. |
| Tests | `Tests/WaystationAudioTests/WaystationAudioTests.swift` | Confirm coverage before relying on a test as proof of a specific invariant. |
| Session docs/schema | `docs/LIBRARY_JSON_GUIDE.md`, `docs/library-item.schema.json`, `docs/examples/` | Keep examples, schema, decoder behavior, and migration/default behavior aligned. |
| Architecture docs | `docs/ARCHITECTURE_AND_LIMITATIONS.md` | Update when subsystem boundaries, runtime constraints, or known limitations change. |

### Main runtime path to trace

Session JSON/examples → persistence/loading and model decoding → SessionConductor/orchestration → audio engine/device layer → DSP renderer/oscillators → output. UI views observe and control application/session state; they must not perform blocking work in render callbacks.

### Change-impact map

| Change | Inspect together |
|---|---|
| Session schema or presets | `SessionModels.swift`, `StimulusModels.swift`, `PersistenceStore.swift`, JSON schema, guide, examples, tests |
| Playback lifecycle | `SessionConductor.swift`, `AudioEngineService.swift`, `AudioDeviceManager.swift`, app lifecycle, tests |
| Signal/DSP behavior | `DSPRenderer.swift`, `OscillatorDSP.swift`, `SignalValidator.swift`, ring buffer/analyzer as relevant, tests |
| UI performance/visuals | affected view(s), state publishers/observation path, session/audio services; measure before claiming improvement |
| Platform/build compatibility | `Package.swift`, affected APIs, supported Xcode/Swift version |

### Session contract

The JSON guide and schema are the human/machine-readable starting points. Do not assume the schema fully captures runtime decoder defaults, optional fields, legacy compatibility, or validation. Compare all four: schema, guide, real examples, and Swift decoding/encoding implementation before changing the format.
