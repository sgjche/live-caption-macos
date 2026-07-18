# Live OCR Caption App — Implementation Plan

Date: 2026-07-15

## 1. Goal

Build a native macOS app that watches a user-selected rectangle containing
visible subtitles, recognizes the selected source language locally, translates
it into the selected target language through a user-run local model server, and
displays the result in a freely positionable floating caption panel.

The first release is a personal tool intended to run on several Apple-silicon
Macs with at least 16 GB unified memory and macOS 14 or newer.

## 2. Confirmed Product Decisions

- The source video can play in any app, including browsers and third-party
  players.
- The user selects a fixed rectangular region on one display. The region does
  not follow a moving or resized video window in version 1.
- Version 1 requires visible subtitles in a source language supported by
  Apple's Vision OCR on the current Mac.
- Apple Vision performs OCR locally. No screenshot is sent to the LLM.
- Ollama and LM Studio are supported as separately running local servers.
- Source and target languages are independently selectable, with Japanese to
  English as the default configuration.
- The translated caption is a separate, resizable floating panel that the user
  can place anywhere.
- The app has a normal Dock icon and a main control window.
- Translation should normally appear about 1–1.5 seconds after a subtitle
  becomes visually stable.
- Caption history is memory-only. Its maximum length is editable, including an
  option to disable it.
- Screenshots, recognized text, and translated history are not automatically
  written to disk.
- Preferences are stored locally on each Mac; no synchronization is required.
- Audio transcription, a built-in video player, cloud translation, automatic
  model installation, and persistent transcript export are out of scope.

## 3. Feasibility Gate

Before building the full app, implement a narrow technical spike that proves
the real input path on at least two target Macs.

The spike must:

1. Request and verify Screen Recording permission.
2. Capture a small display region with ScreenCaptureKit at 3–4 frames per
   second, with audio and the mouse pointer disabled.
3. Exclude every window owned by this app from the captured display.
4. Run a language-configured `VNRecognizeTextRequest` on the crop and show only
   the current recognized string and latency in the app UI; do not log subtitle
   contents or persist OCR history.
5. Test both Vision recognition levels against representative Japanese
   subtitles plus at least one additional supported script, and choose the
   lowest-cost level that is acceptably accurate.
6. Test a local file player, one browser video, full-screen playback, a Retina
   display, and an external display if available.
7. Record whether protected/DRM video produces a black or incomplete capture.
   The app must not attempt to bypass protected content.

Gate to continue: subtitles in the user's priority source languages from the
primary playback apps can be captured and recognized reliably enough for
translation. If this gate fails for a particular language or service, document
that combination as unsupported rather than building around an assumption.

## 4. Native App Architecture

Use Swift and SwiftUI for the application and main window. Use AppKit only at
the two platform edges that SwiftUI does not express cleanly: the screen-region
selection surface and the non-activating floating caption panel.

### Scene model

- `WindowGroup("Live Caption", id: "main")`: primary control window shown at
  launch.
- `Settings`: caption appearance, history limit, and advanced provider
  settings.
- AppKit-owned `NSPanel`: the long-lived floating caption overlay.
- A short-lived AppKit overlay per display while selecting the capture region.

### State ownership

- One root `@MainActor @Observable` application model owns user-visible session
  state and coordinates services.
- Capture, OCR, stabilization, and translation execute away from the main actor.
- One main-actor panel controller owns and reuses the `NSPanel`; SwiftUI views
  must not retain or recreate AppKit windows during normal view updates.
- `UserDefaults` / `@AppStorage` stores non-secret preferences: selected
  provider preset, endpoint, model ID, source and target language identifiers,
  history limit, caption appearance, panel frame, and capture rectangle
  metadata.
- Optional provider API tokens go in Keychain, not `UserDefaults`.
- Caption history and image buffers remain in memory only.

### Suggested source layout

```text
LiveCaption/
  App/
    LiveCaptionApp.swift
    AppModel.swift
    AppCommands.swift
  Models/
    AppSessionState.swift
    CaptureRegion.swift
    CaptionEntry.swift
    LanguageConfiguration.swift
    ProviderConfiguration.swift
  Services/
    ScreenPermissionService.swift
    ScreenCaptureService.swift
    OCRService.swift
    SubtitleStabilizer.swift
    TranslationProvider.swift
    OpenAICompatibleProvider.swift
    CaptionHistory.swift
  Views/
    MainWindow/
      MainControlView.swift
      CaptureSetupView.swift
      ProviderSetupView.swift
      SessionStatusView.swift
      HistoryView.swift
    Settings/
      CaptionSettingsView.swift
      ProviderSettingsView.swift
    Overlay/
      CaptionOverlayView.swift
  AppKit/
    CaptureRegionSelector.swift
    CaptionPanelController.swift
  Support/
    KeychainStore.swift
    CoordinateConverter.swift
    TextNormalization.swift
```

## 5. End-to-End Pipeline

```text
Selected display region
        ↓  3–4 fps, latest frame only
ScreenCaptureKit crop
        ↓
Vision OCR in selected source language
        ↓
Normalization + confidence filtering
        ↓
Two-frame/time stability gate + duplicate suppression
        ↓
Latest-only translation request
        ↓
Floating translated caption + bounded in-memory history
```

### 5.1 Region selection

- “Select Subtitle Area” opens a dimmed, full-display selection surface.
- The user drags a rectangle and confirms it; Escape cancels.
- Store the rectangle in display-local logical coordinates, together with the
  display ID and display geometry used when it was selected.
- If that display disappears or its geometry materially changes, pause and ask
  the user to reselect instead of guessing.
- Provide an ordinary app command and main-window button for quick reselection;
  a system-wide hotkey is not required in version 1.

### 5.2 Screen capture

- Resolve displays and applications with `SCShareableContent`.
- Capture the chosen display with an `SCContentFilter` that excludes the
  current application, preventing both the main UI and floating caption from
  feeding back into OCR.
- Apply the selected rectangle through `SCStreamConfiguration.sourceRect`.
- Use a small output resolution that preserves subtitle readability, no cursor,
  no audio, a shallow frame queue, and a 250–333 ms minimum frame interval.
- Keep only the newest frame. If OCR is busy, drop intermediate frames rather
  than building latency.

### 5.3 OCR and language selection

- Query Vision's supported recognition languages for the active request level
  and revision at runtime. Populate the source-language picker from that result
  rather than promising every language an LLM can translate.
- Store source and target languages as stable BCP 47 identifiers and display
  localized human-readable names in the UI.
- Configure the explicit selected source language rather than relying on
  Vision's default language bias. Automatic source-language detection is not
  required in version 1.
- Populate the target-language picker from an app-maintained language catalog.
  The selected local model is responsible for supporting that target language;
  the app should state this clearly because model-list APIs do not guarantee
  language capability metadata.
- Prevent a session from starting when source and target are identical, unless
  a future transcription-only mode is deliberately added.
- Begin with `.accurate` recognition for subtitle quality; use the feasibility
  spike to determine whether `.fast` is good enough on the target videos.
- Process only one OCR request at a time.
- Normalize Unicode, whitespace, repeated lines, and observation order while
  preserving language-specific punctuation and writing direction.
- Ignore blank and very-low-confidence observations.
- Add optional in-memory image upscaling or contrast preprocessing only if the
  spike demonstrates a measurable accuracy benefit.

### 5.4 Stabilization and deduplication

- Treat OCR output as a candidate, not immediately as a subtitle.
- Accept a subtitle after it agrees across two frames or remains effectively
  unchanged for a short stability window.
- Use conservative similarity matching to tolerate one-character OCR jitter,
  but do not merge genuinely different subtitles.
- Never translate the same stable source text twice in succession.
- Give each accepted subtitle a monotonically increasing sequence number.
- A newer accepted subtitle cancels or supersedes any older translation result;
  stale responses must never overwrite newer captions.
- Clear the floating caption only after several blank frames or a configurable
  hold interval, avoiding flicker during subtitle transitions.

### 5.5 Local translation providers

Implement one small OpenAI-compatible HTTP client and expose these presets:

| Preset | Default base URL |
| --- | --- |
| Ollama | `http://127.0.0.1:11434/v1` |
| LM Studio | `http://127.0.0.1:1234/v1` |
| Custom | User-entered OpenAI-compatible base URL |

The client needs only:

- `GET /v1/models` to populate the model picker.
- `POST /v1/chat/completions` for a non-streaming, short translation response.
- An optional bearer token for servers configured with authentication.
- Connection test, explicit timeouts, cancellation, and readable errors.

Use a concise instruction containing the selected source and target language
names and identifiers. Keep temperature low and cap output length. Do not parse
explanations out of an unbounded response; require the provider to return only
the translated caption in the selected target language. The first
implementation should send only the current stable subtitle. Prompt-style and
contextual translation tuning are post-validation tasks, not product settings
required for the first milestone.

The app connects to an existing server. It does not start the server, download
models, load/unload models, or choose a model on the user's behalf. The main UI
must clearly distinguish “server unavailable,” “no models,” “model selected,”
and “translation timed out.”

### 5.6 Floating caption panel

The caption overlay needs a narrow AppKit bridge because it must behave like a
video caption rather than an ordinary application window.

- Own one `NSPanel` through `CaptionPanelController`; SwiftUI remains the source
  of caption text and appearance state.
- Keep the panel visible when the main app is inactive and allow it to join all
  Spaces and appear as a full-screen auxiliary window.
- Make the panel transparent, titleless, resizable, and always above normal
  windows without stealing keyboard focus from the video player.
- Provide two modes:
  - **Placement mode:** visible border/handle and normal mouse interaction so
    the user can drag and resize it.
  - **Watching mode:** borderless and click-through so it cannot block player
    controls.
- Persist only the panel frame and appearance preferences.
- Default appearance: centered text, system font, high contrast, translucent
  dark background, adjustable font size, width, padding, and opacity.
- Render left-to-right and right-to-left target scripts correctly, with writing
  direction derived from the selected target language.
- Exclude all app-owned windows from capture so the panel can be placed over or
  near the selected source region without OCR feedback.

### 5.7 Main window

The main window is a control dashboard, not a video player. It should expose:

- Screen Recording permission status and recovery guidance.
- Capture region selection/reselection and an ephemeral crop preview.
- Ollama / LM Studio / Custom provider selector.
- Endpoint, optional token, connection test, and model picker.
- Source- and target-language pickers, with Japanese and English selected by
  default.
- Start, Pause, and Stop controls with one unambiguous session status.
- Current source OCR text and current translated result for diagnosis.
- Temporary caption history, capped by the editable history limit.
- A button to enter floating-panel placement mode.

Settings should include history length and caption appearance. Diagnostic or
performance controls should not be exposed until a real need is demonstrated.

## 6. Session State Machine

Use explicit states so permissions, provider failures, and stale work cannot
produce contradictory UI:

```text
needsPermission ──grant──▶ needsRegion
needsRegion ──select──▶ needsProvider
needsProvider ──connect/model──▶ ready
ready ──start──▶ running
running ──pause──▶ paused ──resume──▶ running
running/paused ──stop──▶ ready
any active state ──fatal capture error──▶ recoverableError
```

Provider timeouts are recoverable per-caption errors: keep capture running,
show the provider problem, discard stale work, and allow a connection test or
model change without restarting the app.

## 7. Milestones

### Milestone 0 — Capture/OCR feasibility spike

Deliver the gate described in section 3. Stop and reassess if the user's target
video sources or priority source languages cannot be captured and recognized
adequately.

### Milestone 1 — Native shell and state

- Create the multi-file Xcode macOS app targeting macOS 14.
- Add the main `WindowGroup`, Settings scene, app model, session state machine,
  and app-sandbox network-client entitlement.
- Add the project-local `script/build_and_run.sh` and
  `.codex/environments/environment.toml` run-button bootstrap.
- Implement Screen Recording permission status and onboarding.
- Add unit-test targets and deterministic service protocols.

Exit criterion: the app launches as a Dock app, reports permission truthfully,
and moves through non-running states without capture or translation.

### Milestone 2 — Region selection and efficient capture

- Build the display selector and drag-to-select overlay.
- Implement coordinate conversion and display-change invalidation.
- Start/stop the cropped ScreenCaptureKit stream.
- Exclude the app's own windows and show an in-memory preview.

Exit criterion: a stable crop from any selected display reaches the app at the
target frame rate with no frame backlog or self-capture.

### Milestone 3 — Multilingual OCR and subtitle stabilization

- Implement runtime OCR-language capability discovery, persisted source/target
  selection, and language-pair validation.
- Add Vision OCR, normalization, confidence filtering, stability, deduplication,
  blank-frame handling, and fixture tests.
- Instrument capture-to-OCR latency without logging subtitle contents by
  default.

Exit criterion: representative subtitle fixtures across the priority scripts
and live videos yield one stable source-text event per visible subtitle without
repeated events.

### Milestone 4 — Ollama and LM Studio translation

- Implement the provider protocol and OpenAI-compatible client.
- Add presets, model discovery, token storage, health checks, timeouts, and
  cancellation.
- Connect latest-only stable subtitle events and the selected language pair to
  translation.

Exit criterion: both providers pass the same contract tests and translate a
live stable subtitle without an older response replacing a newer one.

### Milestone 5 — Floating captions and history

- Implement the AppKit caption panel and SwiftUI caption content.
- Add placement/watching modes, full-screen Space behavior, multiple-display
  movement, appearance settings, and saved panel geometry.
- Add bounded, editable, memory-only history.

Exit criterion: the overlay remains readable above supported full-screen video,
does not activate or block the player in watching mode, never appears in OCR,
and history is discarded at process exit.

### Milestone 6 — Hardening and personal multi-Mac packaging

- Test permission denial/revocation, server shutdown, model changes, display
  removal, sleep/wake, app relaunch, and full-screen Space changes.
- Profile CPU, memory, and end-to-end latency separately from the LLM server.
- Produce a Release `.app`, document the Ollama and LM Studio setup, and choose
  a signing path suitable for the user's Macs. Developer ID signing/notarization
  is optional for personal use but is the cleanest copy-to-another-Mac path if
  an account is available.

Exit criterion: the same build completes the smoke-test checklist on at least
two target Macs.

## 8. Verification Strategy

### Unit tests

- Coordinate conversion across display origins, Retina scaling, and negative
  screen coordinates.
- Unicode normalization, multi-line observation ordering, and representative
  left-to-right, CJK, and right-to-left fixture handling.
- Source/target selection persistence, unsupported-source filtering, identical
  language-pair validation, and target writing direction.
- Two-frame stability, fuzzy jitter handling, duplicates, and blank-frame hold.
- Latest-sequence-wins behavior under deliberately reordered provider replies.
- History eviction for zero, one, and large configured limits.
- Provider request/response decoding and user-facing error mapping through a
  stubbed `URLProtocol`.
- Preference migration and Keychain token lookup.

### Integration tests

- Screen permission granted, denied, and revoked.
- Own-window exclusion while the floating panel overlaps the capture rectangle.
- Ollama and LM Studio model listing and translation against real local servers.
- Full-screen video, multiple Spaces, and movement of the caption panel between
  displays.
- Pause/resume/stop with OCR or translation currently in flight.

### Manual acceptance scenarios

1. Start a video with visible subtitles in a selected supported source language.
2. Select the source and target languages, select the subtitle rectangle, and
   connect to an already-running local model.
3. Start captions and move the floating translated panel to another screen
   area.
4. Confirm each stable source subtitle produces at most one caption in the
   selected target language.
5. Confirm the panel stays usable over full-screen playback and does not capture
   itself.
6. Stop the app and confirm no screenshot or caption-history file exists.
7. Repeat on a second Apple-silicon Mac.

## 9. Initial Performance Targets

These are acceptance targets, not guarantees for every model:

- Capture rate: 3–4 fps with a latest-frame-only queue.
- No continuously growing frame or translation backlog.
- Warm capture-to-stable-OCR latency: less than 700 ms for typical subtitles.
- Warm stable-OCR-to-translation latency: normally less than 800 ms with a
  suitably small local model and language pair.
- Typical visible end-to-end latency: about 1–1.5 seconds.
- App memory remains bounded over a two-hour session; model-server memory is
  measured separately.
- Pausing stops capture and translation work rather than merely hiding output.

If translation misses the latency target, first test a smaller quantized model
and shorter context. Do not increase capture frequency to compensate for slow
generation.

## 10. Primary Risks and Controls

| Risk | Control |
| --- | --- |
| DRM/protected video is not capturable | Test in Milestone 0; document unsupported sources; never bypass protection. |
| A desired source language is supported by the LLM but not by Vision OCR | Build the source picker from Vision's runtime capabilities and document the boundary clearly. |
| A selected model translates a language pair poorly or not at all | Keep language selection independent of the provider, provide a quick test, and state that capability depends on the chosen model. |
| Stylized, outlined, vertical, or right-to-left subtitles are inaccurate | Test representative scripts; benchmark Vision levels; constrain the crop; optionally add in-memory preprocessing; document language/layout limitations found. |
| OCR jitter causes repeated translations | Stability gate, similarity threshold, duplicate suppression, and fixture tests. |
| Local model is too slow for live captions | Latest-only requests, cancellation, short prompts, output cap, and guidance to use a smaller quantized model. |
| Old translation overwrites new subtitle | Sequence numbers and latest-result validation at the UI boundary. |
| Floating panel captures itself | Exclude the current app from `SCContentFilter`; verify with overlap tests. |
| Click-through panel cannot be repositioned | Explicit placement mode followed by click-through watching mode. |
| Display layout changes invalidate coordinates | Store display identity/geometry and require reselection after incompatible changes. |
| Screen Recording permission creates confusing startup | Explicit permission state, guided request, recovery instructions, and restart handling. |
| Hidden persistence violates privacy expectations | Ephemeral URL sessions and buffers; no image/history writes; privacy acceptance test. |

## 11. Definition of Version 1 Done

Version 1 is done when a user can install the app on two supported Macs, grant
Screen Recording permission, select supported source and target languages,
select a subtitle rectangle in an arbitrary supported video app, connect to
either Ollama or LM Studio, and see deduplicated translations in the selected
target language in a movable floating panel at approximately the agreed latency
for a two-hour viewing session without unbounded resource growth or persistent
caption data. Japanese to English remains the primary acceptance path, but it is
configuration rather than hard-coded behavior.

## 12. Validated API References

- Apple ScreenCaptureKit configuration and cropped capture:
  <https://developer.apple.com/documentation/screencapturekit/scstreamconfiguration>
- Apple content filtering and window/application exclusion:
  <https://developer.apple.com/documentation/screencapturekit/sccontentfilter>
- Apple Vision on-device text recognition:
  <https://developer.apple.com/documentation/vision/recognizing-text-in-images>
- Apple Screen Recording permission preflight and request:
  <https://developer.apple.com/documentation/coregraphics/cgpreflightscreencaptureaccess()>
  and
  <https://developer.apple.com/documentation/coregraphics/cgrequestscreencaptureaccess()>
- Ollama OpenAI compatibility:
  <https://docs.ollama.com/api/openai-compatibility>
- LM Studio local server and OpenAI-compatible model listing:
  <https://lmstudio.ai/docs/developer/core/server> and
  <https://lmstudio.ai/docs/developer/openai-compat/models>
