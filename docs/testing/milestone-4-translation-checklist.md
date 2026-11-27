# Milestone 4 Translation Checklist

Milestone 4 is not accepted until the deterministic checks pass and the live
provider scenarios below have been exercised. The app must never send captured
images or diagnostic single-frame OCR to a provider.

## Ollama

- [ ] Start Ollama externally and install a chat/instruct model.
- [ ] The Ollama preset lists models from `http://127.0.0.1:11434/v1`.
- [ ] Select Japanese source and English target languages.
- [ ] A confirmed Japanese subtitle produces English-only translated text.
- [ ] Typical warm translation latency is recorded below.
- [ ] A short burst of subtitles is translated serially in source order.
- [ ] Stopping Ollama reports a recoverable error while OCR continues.

Model and latency notes:

## LM Studio

- [ ] Start the LM Studio local server externally with a chat/instruct model.
- [ ] The LM Studio preset lists models from `http://127.0.0.1:1234/v1`.
- [ ] Japanese-to-English translation succeeds through the same client contract.
- [ ] Optional token authentication succeeds when enabled in LM Studio.
- [ ] Stopping LM Studio reports a recoverable error while OCR continues.

## Groq

- [ ] Select Groq and confirm the default endpoint is `https://api.groq.com/openai/v1`.
- [ ] Save a Groq API token in Settings; confirm it remains hidden and is stored in Keychain.
- [ ] **Test Connection** lists the account's currently available Groq models.
- [ ] `qwen/qwen3.8-27b` is selected by default when the model is available.
- [ ] Qwen requests include `reasoning_effort: "none"` and return translation-only text.
- [ ] Select a chat/instruct model and confirm translated captions appear in timeline order.
- [ ] Clear or invalidate the token; confirm OCR continues with a recoverable provider error.
- [ ] Confirm only confirmed source subtitle text is sent to Groq; captured images, diagnostic OCR, and previous English translations remain local.

Model and latency notes:

## General behavior

- [ ] Source and target languages remain independently selectable.
- [ ] Matching source and target languages disable translation but not OCR.
- [ ] A stable blank resets duplicate detection without cancelling buffered work.
- [ ] Set **Source context** to Off, 1, 2, and 3; confirm requests contain only the current labeled source subtitle plus the selected number of earlier confirmed source subtitles.
- [ ] Confirm the model translates only the current block and does not repeat the blocks labeled context-only.
- [ ] Confirm source context clears on capture restart, language/provider/model change, and after an eight-second stable subtitle blank.
- [ ] Provider, endpoint, model, language, and OCR preferences survive relaunch.
- [ ] Clearing a stored token removes it from Keychain-backed app state.
- [ ] No screenshot, OCR, translation, or history file is created.
- [ ] Gate passed; proceed to the floating caption panel and memory-only history.
