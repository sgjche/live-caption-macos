# Fit assessment: `ahmetoner/whisper-asr-webservice`

Assessment date: 2026-07-15

## Recommendation

**Do not install this as a live-caption app.** It can translate Japanese speech to English from an uploaded audio or video file and return timed English subtitles, but it does not capture a video's playing audio, display a subtitle overlay, or provide incremental/live transcription. It is a batch REST API with Swagger documentation, not an end-user video player or live-caption interface ([project overview](https://github.com/ahmetoner/whisper-asr-webservice#key-features), [API documentation](https://ahmetoner.com/whisper-asr-webservice/endpoints/)).

It is a reasonable fit only for this workflow:

1. Obtain a local video file.
2. Upload the whole file to `/asr?task=translate&language=ja&output=srt`.
3. Wait for processing to finish.
4. Load the resulting English `.srt` or `.vtt` file in a separate video player.

If the intended experience is English captions appearing while a video or stream is already playing, this repository does **not** fit without substantial additional software for system-audio capture, chunking, repeated API calls, caption stabilization, and on-screen display.

## What fits

- Japanese-to-English translation is a native Whisper task. The upstream Whisper documentation gives Japanese audio as its explicit translation example and recommends a multilingual `medium` or `large` model for translation ([OpenAI Whisper README](https://github.com/openai/whisper#command-line-usage)).
- The service's `/asr` endpoint accepts an uploaded audio **or video** file, passes it through FFmpeg, and exposes `task=translate`, which returns English regardless of the source language ([endpoint documentation](https://ahmetoner.com/whisper-asr-webservice/endpoints/#automatic-speech-recognition-service-asr)).
- Timed output is suitable for later playback: `srt`, `vtt`, `tsv`, and timestamped `json` are supported ([response formats](https://ahmetoner.com/whisper-asr-webservice/endpoints/#response-formats)). Segment timestamps are available in JSON; word-level timestamps are exposed for the Faster Whisper backend ([request parameters](https://ahmetoner.com/whisper-asr-webservice/endpoints/#request-url-query-params)).
- The API passes the requested `task` to each of its three backends: [OpenAI Whisper](https://github.com/ahmetoner/whisper-asr-webservice/blob/main/app/asr_models/openai_whisper_engine.py#L32-L60), [Faster Whisper](https://github.com/ahmetoner/whisper-asr-webservice/blob/main/app/asr_models/faster_whisper_engine.py#L34-L69), and [WhisperX](https://github.com/ahmetoner/whisper-asr-webservice/blob/main/app/asr_models/mbain_whisperx_engine.py#L44-L86).

For this use case, prefer `openai_whisper` or `faster_whisper`, with `language=ja` and a multilingual `medium` or `large-v3` model. Do not choose an `.en` model. Do not choose `turbo`/`large-v3-turbo`: upstream Whisper says Turbo is not trained for translation and returns the original language even when `task=translate` is requested ([OpenAI Whisper model guidance](https://github.com/openai/whisper#available-models-and-languages)). WhisperX is also a poor choice for translation in this wrapper: after translating, the wrapper unconditionally runs source-language forced alignment on the result, which is not a sound match for English translated text ([wrapper alignment path](https://github.com/ahmetoner/whisper-asr-webservice/blob/main/app/asr_models/mbain_whisperx_engine.py#L79-L98)).

## Why it is not live or real-time

The documented request is a multipart upload of one complete file ([cURL example](https://ahmetoner.com/whisper-asr-webservice/endpoints/#request-url-query-params)). In the implementation, `/asr` reads that upload, decodes it, calls `transcribe`, and only then creates the response ([endpoint source](https://github.com/ahmetoner/whisper-asr-webservice/blob/main/app/webservice.py#L74-L123)). Each backend writes the completed transcription into an in-memory `StringIO` before returning it; Faster Whisper, for example, fully consumes every generated segment before creating the output file ([Faster Whisper wrapper](https://github.com/ahmetoner/whisper-asr-webservice/blob/main/app/asr_models/faster_whisper_engine.py#L66-L83)).

Although FastAPI's response class is named `StreamingResponse`, it is streaming an already-completed output buffer. The project has no WebSocket or continuous-audio endpoint and documents only `/asr` and `/detect-language` ([API endpoint list](https://ahmetoner.com/whisper-asr-webservice/endpoints/#quick-start)). Therefore its latency is at least the whole-file upload plus whole-file inference time, not a caption-by-caption delay suitable for watching.

## macOS and performance constraints

- The CPU Docker image is published for both `amd64` and `arm64`, so it can run on Intel and Apple Silicon Macs ([macOS installation notes](https://ahmetoner.com/whisper-asr-webservice/run/#usage)).
- Docker GPU passthrough is explicitly unavailable on macOS. The service only documents `cpu` and CUDA devices, with no Apple Metal/MPS option ([macOS installation notes](https://ahmetoner.com/whisper-asr-webservice/run/#usage), [device configuration](https://ahmetoner.com/whisper-asr-webservice/environmental-variables/#configuring-device-and-quantization)). In practice, this service runs inference on the Mac's CPU.
- The translation-capable models recommended for quality are relatively large: upstream lists about 5 GB of VRAM for `medium` and about 10 GB for `large`; its speed table is measured on an NVIDIA A100 and warns that real speed varies materially by language and hardware ([OpenAI Whisper model table](https://github.com/openai/whisper#available-models-and-languages)). The webservice publishes no macOS latency benchmark or real-time guarantee. A representative local-video test would therefore be required before assuming acceptable turnaround on a particular Mac.

## Maintenance status

The latest release is `v1.9.1`, published 2025-07-01; it pins OpenAI Whisper `v20250625`, Faster Whisper `v1.1.1`, and WhisperX `v3.4.2` ([release page](https://github.com/ahmetoner/whisper-asr-webservice/releases/tag/v1.9.1), [project feature list](https://github.com/ahmetoner/whisper-asr-webservice#features)). The newest commit on `main` is dated 2025-11-23 and only adds a desktop-app promotion to the README; the preceding code changes are from 2025-07-01 ([commit history](https://github.com/ahmetoner/whisper-asr-webservice/commits/main/)). As of this assessment, the project is usable but has not had a release in over a year and has seen no recent implementation work.

## Bottom line

| Intended use | Fit |
| --- | --- |
| Translate a downloaded/local Japanese video into an English `.srt` before watching | **Yes, with a potentially long CPU wait on macOS** |
| Generate English captions while watching a local video | **No** |
| Live-caption YouTube, a browser tab, a stream, or arbitrary system audio | **No** |
| Provide a backend API that another custom live-caption app could call | **Partial; possible only after building the missing capture/chunking/display layer** |
