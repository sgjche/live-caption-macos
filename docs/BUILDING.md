# Build Live Caption

## Requirements

- Apple-silicon Mac running macOS 14 or newer.
- A matched current Xcode Command Line Tools or Xcode Swift toolchain.
- Git and standard macOS command-line tools (`codesign`, `ditto`, `plutil`, `shasum`).
- No third-party Swift packages.

The project is a SwiftPM macOS executable, not an Xcode project. The checked-in compatibility wrapper handles a narrow same-major/minor SDK/compiler patch mismatch seen on one development Mac; a matched toolchain remains preferable.

## Development build

```bash
./script/build_and_run.sh
```

This runs deterministic checks, builds the app, assembles `dist/Live Caption.app`, strips metadata that can corrupt signing, applies the project’s stable ad-hoc designated requirement, verifies the signature, and launches the app.

Other modes:

```bash
./script/build_and_run.sh --verify
./script/build_and_run.sh --debug
./script/build_and_run.sh --logs
./script/build_and_run.sh --telemetry
```

Run the opt-in, privacy-safe two-hour metrics recorder with:

```bash
./script/run_soak_test.sh --app "/Applications/Live Caption.app"
```

See [SOAK_TESTING.md](SOAK_TESTING.md) for the numeric CSV schema, short-run options, and acceptance procedure.

Run deterministic checks without launching the GUI:

```bash
./script/run_checks.sh debug
./script/run_checks.sh release
```

For caption-window changes, also run the native panel regression checks in a normal logged-in macOS session after building:

```bash
./script/run_caption_panel_checks.sh
```

An optional first argument selects the SwiftPM build's bin directory. This suite sends in-process AppKit events to the real panel controller and checks exact movement, frame persistence, drag cancellation, and watching-mode click-through. Confirm native edge resizing in the launched app as well.

The checks use protocol stubs and do not require Ollama, LM Studio, Groq, a token, or network access. Keychain checks require a normal user login session.

GitHub CI and draft-release builds use the supported Apple-silicon `macos-15` runner ([GitHub runner documentation](https://docs.github.com/en/actions/reference/runners/github-hosted-runners)). The SwiftPM deployment target and release checks still require macOS 14.0 in both the app metadata and Mach-O executable. Hosted CI runs on macOS 15; runtime smoke testing on macOS 14 remains a separate release-acceptance check.

## Release build

```bash
./script/build_release.sh --version 0.1.0 --build-number 1
```

The release script:

1. runs deterministic checks and a release SwiftPM build;
2. stages the bundle under `/private/tmp`, outside iCloud/File Provider;
3. injects version/build metadata and the `.icns` icon;
4. strips Finder metadata, ad-hoc signs with the stable requirement, and performs strict verification;
5. checks the arm64 executable and macOS 14 minimum;
6. creates a ZIP with `ditto`, extracts it to a second clean directory, and verifies again; and
7. writes the ZIP and SHA-256 file to `artifacts/`.

Gatekeeper rejection is expected because this tier is not Developer ID signed or notarized. A damaged signature is a hard failure.

## Project structure

```text
Package.swift
Resources/                 Info.plist, app icon, signing requirement
Sources/LiveCaption/       SwiftUI app, AppKit windows, capture/OCR services
Sources/LiveCaptionCore/   Provider, translation, filtering, persistence logic
Sources/*Checks/           Deterministic executable test suites
script/                    Build, check, soak-test, icon, signing, and release scripts
docs/                      User, provider, privacy, build, and test documentation
.github/                   CI, release workflow, and contribution templates
```

## Signing model

Development and v0.1.0 release builds use:

```text
designated => identifier "com.jc.LiveCaption"
```

with an ad-hoc signature. This creates a stable local designated requirement and detects post-package bundle changes, but it does not identify an Apple-verified developer. Do not describe this build as Developer ID signed or notarized.

Developer ID signing and Apple notarization are the recommended next distribution upgrade. That work will require a certificate, hardened runtime/entitlements review, notarization submission, stapling, and a revised release contract.

## Clean-checkout verification

Before tagging:

```bash
git status --short
./script/run_checks.sh release
./script/build_release.sh --version 0.1.0 --build-number 1
```

Then inspect the archive with `script/verify_release_artifact.sh`. The release must contain no tokens, caption history, captured video screenshots, `.DS_Store`, build caches, or Finder metadata.
