# Agent Instructions

## Mission
Maintain Waystation as a native macOS audio application/library driven by declarative session definitions. Preserve audio correctness, session-data integrity, performance, accessibility, and the project's supported toolchain.

## Required reading
1. Read `README.md` and `Package.swift`.
2. Read `docs/AI_CONTEXT.md` for platform/toolchain constraints and subsystem guidance.
3. Inspect the actual source and test files involved before editing. Verify current branch and package settings rather than assuming another branch's state.

## Non-negotiable constraints
- Maintain the macOS 13 deployment target and Swift tools compatibility declared by the package unless explicitly authorized to change them.
- Avoid APIs unavailable on the supported macOS baseline. Do not introduce Swift 6-only language features, Swift 5.10+ package requirements, Observation/`@Observable`, or macOS 14-only frameworks/APIs.
- Keep session definitions declarative and backward-compatible. Validate decoding, defaults, and migration behavior before changing schemas.
- Treat audio-thread work as real-time-sensitive: avoid blocking I/O, allocation-heavy work, locks, and UI work in render callbacks.
- Preserve deterministic DSP behavior and test coverage for frequency, channel, timing, and lifecycle behavior.
- Do not add dependencies or change audio output semantics as incidental cleanup.
- Do not claim performance improvements without measurements under a stated workload.

## Working procedure
1. Trace session data from definition/loading through conductor/state to DSP/output.
2. Separate UI state, session orchestration, and real-time audio responsibilities.
3. Inspect lifecycle and cancellation paths, especially start/stop, app background/hidden states, and resource cleanup.
4. Add/update focused tests for DSP and session behavior.
5. Run `swift test` and, when appropriate, `swift build` using the supported Xcode/Swift toolchain.
6. Report toolchain, OS, commands, results, and any untested device/audio behavior.

## Safety
Do not access or transmit microphone/audio content, user session files, or machine-specific data unless the task explicitly requires it. Do not add analytics or network services without approval.
