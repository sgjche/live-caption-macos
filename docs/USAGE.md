# Use Live Caption

## Basic workflow

1. Grant Screen Recording permission.
2. Select **Subtitle Area…** and drag a tight rectangle around the part of the video where subtitles appear.
3. Choose the source OCR language. Japanese (`ja-JP`) is the default when supported by the current Vision runtime.
4. Choose the target language. Translation is inactive when source and target match.
5. Configure a provider and model, or continue in OCR-only mode.
6. Select **Start Captions**.
7. Put the floating panel where you want it, then use **Watching Mode** so it becomes borderless and click-through.

The capture-area outline and floating panel are excluded from capture. If that exclusion cannot be guaranteed, the app refuses to start rather than OCR its own windows.

## Select the capture area

Use the smallest rectangle that consistently contains the subtitles. A tight region reduces Vision work and makes unrelated signs, credits, UI labels, and stylized background text less likely to compete with the subtitle.

The selected rectangle is fixed to one display. Changing resolution, display arrangement, or removing that display stops capture and requires reselection so the outline cannot drift away from the actual crop.

Protected or DRM video may appear black or may not be capturable. Live Caption cannot bypass content protection.

## Tune OCR

| Control | Lower/faster setting | Higher/stricter setting |
| --- | --- | --- |
| Recognition | Fast uses less OCR work | Accurate usually handles Japanese subtitles better |
| Sampling rate | Less CPU and battery use | Better chance of catching brief subtitles |
| Confirmation | One frame keeps very brief lines | More matching frames reject flashes and background text |
| Reduce background text | Off keeps more candidate text | On favors a centered, coherent subtitle block |

A good starting point is Accurate, 4–6 FPS, two confirmation frames, and **Reduce background text** enabled.

- If a real subtitle disappears before confirmation, lower confirmation or raise sampling.
- If distorted background words appear, keep noise reduction on, tighten the capture region, or raise confirmation slightly.
- If legitimate multi-line or unusually placed subtitles are omitted, turn noise reduction off before increasing other work.
- The **Current frame** diagnostic can show transient OCR that is intentionally absent from **Confirmed caption**. Translation receives only confirmed captions.

There is no reliable geometric test that accepts every stylized subtitle while rejecting every perspective-distorted word. The OCR filter uses confidence, placement, scale, and temporal stability; the translation prompt additionally asks the model to omit isolated unrelated OCR fragments.

## Translation buffer

Translation uses one serial worker to avoid competing model requests. A confirmed source caption appears immediately. Its row becomes the translation when the model completes.

The adjustable buffer holds 2–5 active/waiting captions; the default is 3. When it is full, Live Caption preserves the active request, removes the oldest waiting caption, accepts the newest caption, and increments **Skipped**. Keeping the buffer bounded prevents delay and memory use from growing without limit.

Use a larger buffer for brief bursts when the provider usually catches up. Use a smaller buffer when currentness matters more than completeness. If subtitles arrive faster than the selected model can translate for a sustained period, no queue size can remove the throughput limit.

## Source context

Choose Off, 1, 2, or 3 previous source captions; the default is 2. Every request contains:

- earlier confirmed source text labeled **CONTEXT ONLY**;
- the current confirmed source text labeled **TRANSLATE ONLY**; and
- an instruction to return only the current translation.

Previous English translations and screenshots are never included. Context can improve pronouns, omitted subjects, and line-to-line continuity without turning the session into a conversation. It adds a small prompt cost and can occasionally bias a model toward an earlier line.

Context clears when capture starts, languages/provider/model change, or a stable subtitle gap lasts about eight seconds.

## Floating panel

- **Place Caption Panel** shows a subtle border. Drag the background to move it or resize from an edge.
- **Watching Mode** removes the border, prevents activation, and makes the panel click-through.
- **Show/Hide Caption Panel** controls visibility without stopping capture.
- The left column always shows the OCR source; the right column shows the translation. This makes OCR errors visible instead of hiding them behind fluent output.
- Use the **Caption font** slider in the main window for quick adjustment. Settings also controls background opacity and padding.

The panel can join every Space and appear over fullscreen applications, subject to macOS window behavior. If it is off-screen after a display change, enter placement mode or reset its position by relaunching with the display connected.

## Temporary history

Settings lets you keep an editable number of completed caption rows. A limit of zero shows only the current row. History is memory-only and disappears when the app quits. Stopping capture cancels unfinished translation while preserving completed rows until the next capture session.

## Keyboard shortcuts

- **Command–Shift–R:** select subtitle area
- **Command–Space:** start capture
- **Command–Period:** stop capture
- **Command–Shift–F:** show or hide the floating panel
- **Command–?:** open Live Caption help
