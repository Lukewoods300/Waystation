# Waystation

**A binaural audio generator for macOS, driven by a JSON session library.**

<!-- Screenshot: save as docs/screenshot.png, then uncomment the next line -->
<!-- ![Waystation](docs/screenshot.png) -->

Waystation generates binaural beat sessions from declarative JSON definitions — carrier frequencies, beat offsets, session structure — instead of hardcoding them. Architecture and limitation notes live in the docs; example definitions are ready to run.

## Features

- Declarative JSON session library — define sessions as data, not code
- Swift audio engine with a dedicated test target
- Documented architecture and known limitations

## Build and test

```bash
swift build
swift test
```

## Docs

See [docs/](docs/) for architecture, limitations, and the library JSON guide. Example definitions live in `docs/examples/`.

Personal project, in active use.
