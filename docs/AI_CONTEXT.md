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
