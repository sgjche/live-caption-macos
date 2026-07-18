# Soak testing

The soak recorder is an opt-in release-engineering tool. Normal Live Caption launches do not create metrics files.

## Start the standard two-hour release-candidate run

Download the current draft from GitHub Releases, verify its checksum, move **Live Caption.app** to Applications, complete the Gatekeeper **Open Anyway** flow, and then run:

```bash
./script/run_soak_test.sh --app "/Applications/Live Caption.app"
```

The script verifies the selected bundle’s signature and `com.jc.LiveCaption` identifier, launches that exact app for a 7,200-second recording, and samples every 30 seconds. The CSV is written under the ignored `artifacts/soak-tests/` directory.

Omit `--app` only for a development check. In that mode, the script builds and ad-hoc signs `dist/Live Caption.app` through the project’s normal bundle workflow before launching it.

For a short verification run:

```bash
./script/run_soak_test.sh \
  --duration-seconds 10 \
  --interval-seconds 2 \
  --output /private/tmp/LiveCaption-soak-check.csv
```

## Recorded fields

| Field | Meaning |
| --- | --- |
| `timestamp_utc` | Sample time in UTC |
| `elapsed_seconds` | Time since recording began |
| `cpu_percent` | Process CPU use across the sample interval; the initial value is blank |
| `resident_memory_mb` | Live Caption resident memory |
| `main_actor_delay_ms` | Delay beyond the expected sample time; a proxy for UI-thread stalls |
| `is_capturing` | `1` while screen capture is active |
| `ocr_latency_ms` | Latest published OCR latency, if available |
| `translation_latency_ms` | Latest completed translation latency, if available |
| `queue_depth` | Active plus waiting translation items |
| `skipped_captions` | Cumulative translation-buffer overflow count |

The recorder does not contain fields for OCR text, translations, tokens, endpoints, model names, screenshots, or caption history. It writes locally and stops automatically at the requested duration or when the app quits.

## Test procedure

1. Use self-created Japanese demonstration subtitles.
2. Exercise normal scrolling before and during capture.
3. Start and stop capture, show/hide and move the floating panel, and use watching mode.
4. Translate with the intended local or cloud provider.
5. Record subjective UI responsiveness at 0, 30, 60, 90, and 120 minutes; `main_actor_delay_ms` is a proxy, not a replacement for visual inspection.
6. Exercise the resilience scenarios in [RELEASE_CHECKLIST.md](RELEASE_CHECKLIST.md).
7. Confirm memory does not grow without bound and latency/queue behavior recovers after temporary load.

Do not commit soak CSV files or attach them to public issues without inspecting them, even though the defined schema is numeric-only.
