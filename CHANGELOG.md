# Changelog

All notable changes to Live Caption are documented here. The project follows [Semantic Versioning](https://semver.org/).

## [Unreleased]

### Fixed

- Caption placement now handles background and text dragging without activating the panel; native edge resizing and watching-mode click-through are preserved.

### Changed

- Moved CI and draft-release workflows to the supported macOS 15 Apple-silicon runner; the app still targets macOS 14.

- Groq now defaults to `qwen/qwen3.8-27b` with reasoning explicitly disabled for fast translation. Saved Qwen 3.6 selections migrate to Qwen 3.8; other model choices are preserved.
- Reworked the app icon and product surfaces around a paired source-and-translation mark with a restrained jade accent.

### Planned

- Broader two-Mac release-candidate validation and soak testing.
- Developer ID signing and notarization for a warning-free general-audience install.

## [0.1.0] - 2026-07-18

### Added

- Region-based ScreenCaptureKit capture with a subtle active-area frame.
- Multilingual Vision OCR, subtitle stabilization, background-text reduction, sampling controls, and adjustable confirmation.
- Ollama, LM Studio, Groq, and custom OpenAI-compatible translation with selectable languages and models.
- Serial bounded translation buffer, explicit skipped-caption reporting, and optional source-only context.
- Movable, resizable, click-through floating captions with source and translation columns, text-size controls, and memory-only history.
- Keychain-backed provider tokens, product documentation, CI, reproducible arm64 release packaging, and ad-hoc signature verification.

### Distribution notes

- Requires macOS 14 or newer on Apple silicon.
- The preview ZIP is ad-hoc signed and unnotarized. Follow [INSTALL.md](docs/INSTALL.md) for checksum and Gatekeeper instructions.

[Unreleased]: https://github.com/sgjche/live-caption-macos/compare/v0.1.0...HEAD
[0.1.0]: https://github.com/sgjche/live-caption-macos/releases/tag/v0.1.0
