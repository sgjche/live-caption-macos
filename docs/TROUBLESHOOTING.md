# Troubleshooting

## Screen Recording permission is not recognized

1. Stop capture and quit Live Caption.
2. Open **System Settings → Privacy & Security → Screen & System Audio Recording**.
3. Confirm that the current Live Caption in Applications is enabled.
4. Reopen the app and select **Refresh**.

If an older development build left a stale permission identity, reset only Live Caption’s grant:

```bash
tccutil reset ScreenCapture com.jc.LiveCaption
```

Reopen the app, request permission again, and reopen once more if macOS asks. Do not reset all privacy permissions unless you deliberately want to reauthorize every application.

Replacing or moving an ad-hoc-signed preview can prompt for permission again. Developer ID signing/notarization is planned for a later release.

## The app is blocked on first launch

The preview is ad-hoc signed and unnotarized. Verify the release checksum, try opening once, then use **System Settings → Privacy & Security → Security → Open Anyway** and confirm **Open**. Follow [INSTALL.md](INSTALL.md) and [Apple’s instructions](https://support.apple.com/en-ca/102445). Do not disable Gatekeeper globally.

## Background or distorted text interrupts subtitles

- Select a tighter subtitle rectangle.
- Keep **Reduce background text** enabled.
- Use Accurate recognition.
- Increase confirmation by one frame if real subtitles remain long enough.
- If short real subtitles disappear, undo that confirmation increase and raise sampling instead.

The current-frame diagnostic may show a one-frame word that never becomes a confirmed caption. That is expected. Translation receives only confirmed text and asks the model to omit isolated unrelated fragments.

## Brief subtitles are missed

- Raise sampling to 6–8 FPS.
- Reduce confirmation to one frame.
- Keep the capture rectangle small.
- Watch the current-frame diagnostic: if the text never appears there, the problem is capture/OCR, not the translation buffer.

A translation buffer preserves only captions OCR successfully confirms.

## Scrolling or the UI becomes laggy

- Lower sampling rate and keep the capture region tight.
- Use Fast OCR if its recognition quality is acceptable.
- Reduce other screen-recording/GPU-heavy applications.
- For local models, choose a smaller quantized model and avoid concurrent inference workloads.

Cloud translation removes local LLM inference but does not remove local capture and Vision OCR. The app coalesces diagnostic display updates, while confirmed captions and translations remain immediate.

If lag grows over time rather than tracking OCR/model load, record duration, CPU, memory, OCR latency, translation latency, queue depth, and skipped count without recording subtitle contents, then open a bug report.

## Provider connection fails

- Confirm the endpoint includes the provider’s `/v1` base.
- Start Ollama or LM Studio and load a chat/instruct model.
- For Groq, save a current token in Settings.
- Check whether a firewall, VPN, proxy, or offline state blocks the endpoint.
- Test again; the model-list request has a short timeout by design.

OCR-only capture remains available while translation is offline.

## The model is listed but translation fails

The model endpoint may list embeddings or non-chat models. Select a chat/instruct text-generation model. A local model must be loaded and fit available memory. If translations time out, use a smaller model. If output is empty or contains only reasoning, use a translation/instruct model; Ollama and Groq’s default Qwen path already request no reasoning.

## Captions are skipped or delayed

Check **Queue** and **Skipped**. The worker is intentionally serial. A burst can fill the 2–5-caption buffer; overflow discards the oldest waiting caption, not the active one. Increase the buffer for short bursts or choose a faster model/provider. Sustained input faster than inference cannot be fully preserved without growing delay.

## Display changes stop capture

This is intentional. Display removal, resolution changes, and rearrangement invalidate the saved coordinate mapping. Reselect the subtitle area after the display configuration stabilizes.

## Floating panel is missing or cannot be moved

- Select **Show Caption Panel**.
- Select **Place Caption Panel** to restore its border and mouse interaction.
- Move it, then switch back to **Watching Mode**.
- If fullscreen/Spaces behavior changed after sleep or display removal, stop capture, return to the desktop, and enter placement mode again.

Watching Mode is click-through by design.

## Sleep and wake

If capture/provider state is stale after wake, stop capture, test the provider connection, reselect the region if the display changed, and restart captions. Include sleep/wake reproduction steps in a bug report if the issue repeats.
