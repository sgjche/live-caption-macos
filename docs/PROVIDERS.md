# Translation providers

Live Caption uses an OpenAI-compatible client with `GET /v1/models` and non-streaming `POST /v1/chat/completions`. It does not install provider software, start servers, download models, or load/unload models.

## Common setup

1. Select a provider preset.
2. Confirm or edit the base URL.
3. For Groq or an authenticated custom endpoint, open Settings and save a bearer token.
4. Select **Test Connection**. Model listing times out after about three seconds.
5. Choose a chat/instruct model from the returned list.
6. Choose different source and target languages.

The models endpoint can include embedding, vision, or other non-chat models. Live Caption cannot identify every incompatible model in advance; choose a text-generation chat/instruct model.

Translation requests time out after about 12 seconds. A failed request marks its row, advances the queue, and leaves OCR capture running.

## Ollama

Default endpoint: `http://127.0.0.1:11434/v1`

Start Ollama outside Live Caption and make a chat/instruct model available. For example, if you already use `qwen3:4b`, select it after **Test Connection**. Local throughput depends on model size, quantization, context length, memory pressure, and hardware.

All Ollama translation requests include `reasoning_effort: "none"` to avoid unnecessary Qwen-style reasoning and reduce live-caption latency. The prompt also states that the task is translation-only and asks for only the translated current line.

If a model returns reasoning markup or no caption, try a translation-tuned or smaller instruct model. Live Caption rejects empty response text and continues to the next queued caption.

## LM Studio

Default endpoint: `http://127.0.0.1:1234/v1`

Enable LM Studio’s local server, load a chat/instruct model, and then test the connection. Live Caption does not send the Ollama-specific reasoning field to LM Studio. The selected model must support the OpenAI-compatible chat-completions route.

## Groq

Default endpoint: `https://api.groq.com/openai/v1`

Groq is cloud-hosted and requires an API token. Save the token in Settings before testing the connection. The token is stored in macOS Keychain and attached only as an Authorization bearer header to the normalized Groq endpoint.

When available, Live Caption defaults to `qwen/qwen3.8-27b`. Requests to that exact model include `reasoning_effort: "none"`, use the translation-only prompt, and limit completion tokens for low latency. Saved selections of the retired `qwen/qwen3.6-27b` migrate to Qwen 3.8. Other returned Groq models remain selectable; the no-reasoning control is limited to these supported Qwen model IDs.

Groq receives the current confirmed source subtitle and the configured number of earlier confirmed source subtitles. It does not receive screenshots, diagnostic OCR, or previous translations. Review Groq’s own terms and privacy policy before sending sensitive text.

## Custom OpenAI-compatible endpoint

Default placeholder: `http://127.0.0.1:8000/v1`

Enter an absolute HTTP or HTTPS base URL. User information, query strings, and fragments are rejected. Default ports and trailing slashes are normalized. A custom endpoint must provide compatible model-list and chat-completion response shapes.

Tokens are optional and stored separately for each normalized endpoint. Use HTTPS for any non-loopback endpoint; plain HTTP can expose subtitles and tokens to the network.

## Request shape

Each request sends two messages:

- A system instruction naming the source/target language pair, declaring a translation-only task, asking for only the current translated subtitle, and asking the model to omit unrelated OCR fragments.
- A user message containing 0–3 earlier confirmed source lines labeled context-only and one current line labeled translate-only.

Requests use temperature `0.1`, non-streaming output, and a small completion limit. Only `choices[0].message.content` is accepted.

## Tokens and model changes

- Save or clear a token in **Live Caption → Settings**.
- Provider/model/language changes cancel and clear incompatible queued work and source context.
- Model IDs and endpoints are stored in UserDefaults; tokens are not.
- Never paste a token into an issue, screenshot, terminal transcript, or repository file.
