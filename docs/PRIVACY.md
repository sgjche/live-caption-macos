# Privacy

This document describes Live Caption’s application behavior. It does not replace the privacy policies of translation providers or model servers you configure.

## Data that stays on the Mac

Live Caption performs these operations locally:

- ScreenCaptureKit capture of the selected screen rectangle.
- Vision OCR, confidence/spatial filtering, stabilization, and duplicate suppression.
- Display of diagnostic OCR, confirmed source text, translation timeline, floating captions, queue metrics, and temporary history.
- Storage of non-secret preferences such as languages, endpoints, models, OCR tuning, buffer/context sizes, panel position, and appearance.

Captured frames are processed in memory. Live Caption does not save screenshots, subtitle recordings, OCR transcripts, translations, or caption-history files. Completed-caption history is memory-only and disappears when the app quits.

The current version has no remote analytics or always-on telemetry service. Deterministic checks and runtime status reporting do not intentionally log subtitle contents. An opt-in developer soak-test launcher can write a local numeric CSV containing CPU, memory, main-actor scheduling delay, capture state, OCR/translation latency, queue depth, and skipped-caption counts. It is inactive during normal launches and does not record subtitle text, translations, tokens, endpoints, model names, screenshots, or caption history.

## Data sent to a translation provider

Translation is optional. For each confirmed subtitle, the configured endpoint receives:

- the current confirmed source subtitle;
- up to three previous confirmed source subtitles when source context is enabled;
- source and target language names/identifiers in the translation instruction;
- the selected model ID; and
- an optional bearer token in the HTTP Authorization header.

The request does not contain screenshots, individual diagnostic OCR frames, previous English translations, floating-panel history, or unrelated application preferences.

Earlier source lines are explicitly labeled context-only. They may still be processed or retained by the selected server according to its implementation and policy.

## Local and cloud providers

- Ollama and LM Studio defaults use loopback (`127.0.0.1`), so request traffic stays on the Mac unless you change the endpoint or server behavior.
- Groq is a cloud service. Confirmed source text and enabled source context leave the Mac.
- A custom endpoint can be local, LAN-hosted, or public. You are responsible for its transport security, operator, logs, and retention.

Use HTTPS for every endpoint outside the local Mac. Review the provider’s privacy/retention terms before translating confidential subtitles.

## Tokens and preferences

Bearer tokens are stored in macOS Keychain under a service associated with Live Caption and an account derived from the normalized provider endpoint. They are not stored in UserDefaults or committed project files. You can clear the current endpoint’s token in Settings.

UserDefaults stores configuration but not caption contents. macOS itself manages Screen Recording permission in its Transparency, Consent, and Control database.

## Screen Recording scope

macOS grants Screen Recording at the app level. Live Caption asks you to select a rectangle and processes that crop. Its own control window, capture outline, and caption panel are excluded from the capture stream. The app refuses to start when safe self-exclusion cannot be established.

Live Caption does not request microphone access and does not perform audio transcription.

## Reporting a privacy issue

Do not post potentially exposed captions or tokens publicly. Use the private process in [SECURITY.md](../SECURITY.md) for unintended disclosure or credential-handling issues.
