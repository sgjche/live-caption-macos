<p align="center">
  <img src="docs/assets/app-icon.png" width="128" height="128" alt="Live Caption app icon showing source and translated subtitle planes meeting across a diagonal cut">
</p>

<h1 align="center">Live Caption</h1>

<p align="center"><strong>Screen subtitles, translated while you watch.</strong></p>

<p align="center">
  <a href="#build-from-source"><strong>Build the current technical preview</strong></a>
</p>

<p align="center">
  <img alt="macOS 14 or newer" src="https://img.shields.io/badge/macOS-14%2B-303238?logo=apple">
  <img alt="Apple silicon arm64" src="https://img.shields.io/badge/Apple%20silicon-arm64-3B8658">
  <img alt="Swift 5.10" src="https://img.shields.io/badge/Swift-5.10-F05138?logo=swift&logoColor=white">
  <a href="LICENSE"><img alt="MIT license" src="https://img.shields.io/badge/License-MIT-4C9A7D"></a>
</p>

![Live Caption main window and floating Japanese-to-English caption panel](docs/assets/hero.png)

Live Caption is a native macOS app that reads subtitles from a screen region with Apple Vision OCR, translates confirmed lines through a provider you choose, and displays the source and translation side by side in a movable, click-through panel. Japanese → English is the default; both languages are selectable.

> [!WARNING]
> v0.1.0 is an ad-hoc-signed, unnotarized technical preview. It is not Developer ID signed, Apple has not notarized or malware-checked it, and macOS will warn or block it on first launch. Download only from this repository, verify the checksum, and follow the supported **Open Anyway** flow below.

## Highlights

- Local screen capture and multilingual Vision OCR; screenshots are never sent to translation providers.
- Ollama, LM Studio, Groq, and custom OpenAI-compatible endpoints with selectable models.
- Noise reduction, adjustable OCR sampling, and confirmation controls for difficult video backgrounds.
- Bounded serial translation buffer for short subtitle bursts, with visible pending, failed, and skipped states.
- Optional context from the previous 0–3 confirmed source subtitles; only the current line is translated.
- Floating source/translation panel that can sit over fullscreen video, with adjustable text size and memory-only history.
- OCR-only operation when translation is unavailable.

## Latest source updates

The current `main` branch includes:

- **Groq Qwen 3.8:** `qwen/qwen3.8-27b` is the default when available, with `reasoning_effort: "none"` for fast translation. Saved Qwen 3.6 selections migrate automatically.
- **Caption placement fix:** drag the panel background or caption text to move it. Edges remain available for resizing, and Watching Mode stays click-through.

These updates are available when [building from source](#build-from-source). The existing v0.1.0 draft predates these fixes and has not been published.

## Screenshots

| Setup and translation | Active capture area |
| --- | --- |
| ![Main setup window with OCR, language, provider, and translation-buffer controls](docs/assets/main-window.png) | ![A subtle capture frame around self-created Japanese demo subtitles](docs/assets/capture-frame.png) |
| Floating captions | Provider and appearance settings |
| ![Floating panel with Japanese source text on the left and English translation on the right](docs/assets/floating-panel.png) | ![Live Caption provider, source-context, history, and appearance settings](docs/assets/settings.png) |

## Quick start

A public binary release has not been published yet. Build the current app from source:

```bash
git clone https://github.com/sgjche/live-caption-macos.git
cd live-caption-macos
./script/build_and_run.sh
```

1. Grant Screen Recording permission. Quit and reopen Live Caption if macOS asks.
2. Select the subtitle area and choose source and target languages.
3. For Groq, save your API token in Settings, click **Test Connection**, and use **Qwen 3.8 27B**. Reasoning is disabled automatically for this model. See [Provider setup](docs/PROVIDERS.md) for local and custom providers.
4. Start captions. Use **Place Caption Panel** to drag the caption background or text and resize from an edge; switch to **Watching Mode** for click-through captions.

See [BUILDING.md](docs/BUILDING.md) for toolchain requirements. When binary releases are published, download only from [official GitHub Releases](https://github.com/sgjche/live-caption-macos/releases), verify the archive checksum, and follow [INSTALL.md](docs/INSTALL.md) for the supported Gatekeeper **Open Anyway** flow.

Never globally disable Gatekeeper, and do not use `sudo spctl --master-disable` or blanket quarantine-removal commands.

## Provider matrix

| Provider | Location | Default endpoint | Token | Models |
| --- | --- | --- | --- | --- |
| Ollama | Local | `http://127.0.0.1:11434/v1` | Optional | Select any loaded chat/instruct model |
| LM Studio | Local | `http://127.0.0.1:1234/v1` | Optional | Select any loaded chat/instruct model |
| Groq | Cloud | `https://api.groq.com/openai/v1` | Required | Select from the account’s available models; defaults to `qwen/qwen3.8-27b` when available |
| Custom | You decide | `http://127.0.0.1:8000/v1` | Optional | OpenAI-compatible `/models` and `/chat/completions` |

Live Caption does not install, start, download, load, or unload models. Ollama requests disable reasoning for speed. Groq’s default Qwen model also receives `reasoning_effort: "none"`; other Groq/custom/LM Studio requests omit that field for compatibility. Details are in [PROVIDERS.md](docs/PROVIDERS.md).

## Privacy at a glance

- Screen capture, OCR, stabilization, filtering, and caption history stay on the Mac.
- A translation request contains the current confirmed source subtitle and, if enabled, up to three previous confirmed source subtitles as context. It contains no screenshot and no previous English translation.
- Local provider traffic stays at the endpoint you configure. Groq and non-local custom endpoints receive the source text over the network.
- Optional bearer tokens are stored in macOS Keychain, keyed by normalized provider endpoint.
- Captions and translations are memory-only; they are not written to history files or logs.

Read the full [privacy model](docs/PRIVACY.md) before configuring a cloud or remote endpoint.

## Performance guidance

Live Caption always performs screen capture and Vision OCR locally, even when translation uses Groq. For a 16 GB Apple-silicon Mac, begin with Accurate OCR, 4–6 FPS, two confirmation frames, a three-caption translation buffer, and two lines of source context. Raise sampling to catch very brief subtitles; lower it if UI responsiveness or battery use matters. A local model that translates slower than subtitles arrive will eventually overflow any bounded queue, so skipped captions are reported instead of hidden.

## Current limitations

- macOS 14+ and Apple silicon only for this preview.
- Horizontal subtitles in a fixed rectangle on one selected display; display changes require reselection.
- Protected/DRM video can block capture. Vertical Japanese layouts are not claimed as supported.
- OCR can still briefly recognize prominent background text; confirmation and noise reduction trade false positives against missed short subtitles.
- Translation quality, latency, model availability, and provider data handling depend on the selected service/model.
- v0.1.0 is not Developer ID signed or notarized, so first launch requires the documented Gatekeeper override.

## Documentation

- [Install and upgrade](docs/INSTALL.md)
- [Use capture, OCR, context, buffers, and floating captions](docs/USAGE.md)
- [Configure Ollama, LM Studio, Groq, or a custom endpoint](docs/PROVIDERS.md)
- [Understand data handling and privacy](docs/PRIVACY.md)
- [Troubleshoot permissions, OCR, lag, and providers](docs/TROUBLESHOOTING.md)
- [Build from source](docs/BUILDING.md)
- [Run the release acceptance checklist](docs/RELEASE_CHECKLIST.md)

## Build from source

```bash
git clone https://github.com/sgjche/live-caption-macos.git
cd live-caption-macos
./script/build_and_run.sh
```

The project is a SwiftPM macOS executable. The script runs deterministic checks, assembles `dist/Live Caption.app`, applies the project’s stable ad-hoc identity, verifies the bundle, and launches it. Release artifacts are built with:

```bash
./script/build_release.sh --version 0.1.0 --build-number 1
```

See [BUILDING.md](docs/BUILDING.md) before distributing a build.

## Contributing and roadmap

Bug reports, focused fixes, documentation improvements, provider compatibility checks, and accessibility work are welcome. Read [CONTRIBUTING.md](CONTRIBUTING.md) and do not attach copyrighted video, private captions, tokens, or provider responses containing sensitive text.

The near-term roadmap is to validate the technical preview on more Macs, harden capture/display edge cases, and add Developer ID signing and notarization. Intel, audio transcription, the App Store, DMG packaging, and streaming translation are not part of v0.1.0.

## License and independence

Live Caption is available under the [MIT License](LICENSE).

Live Caption is an independent open-source project and is not affiliated with, endorsed by, or sponsored by Apple Inc. Apple, macOS, and related marks are trademarks of Apple Inc.
