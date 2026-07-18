# Milestone 5 — Floating Caption Acceptance

Run the signed development bundle first:

```bash
./script/build_and_run.sh --verify
```

## Panel behavior

- Click **Place Caption Panel**. Confirm the subtle outline is visible and the
  panel can be dragged and resized without activating another app.
- Click **Use Watching Mode**. Confirm the outline and placement hint disappear,
  clicks pass through to the video app, and Live Caption does not take focus.
- Confirm **Hide Caption Panel** and **Show Caption Panel** reuse the same panel
  and frame instead of creating duplicate windows.
- Move the panel to a second display, quit, and reopen the app. Confirm the frame
  is restored when that display exists. Disconnect the display and confirm the
  panel falls back to a visible frame on an available screen.
- Put the video app in fullscreen and change Spaces. Confirm captions remain
  above the video and do not appear in the normal Command-Tab/window cycle.

## Captions and history

- Translate several subtitles. Confirm only completed translations appear in
  the floating panel; pending and failed source text stays in the main window.
- Confirm every floating row shows the OCR source on the left and its translation
  on the right, including right-to-left source or target languages.
- Confirm the current translation remains visible across a stable blank and
  after capture stops, then clears when the next capture session starts.
- Set **Temporary history** to 2 and confirm the current caption plus at most two
  previous completed captions are displayed.
- Set **Temporary history** to 0 and confirm prior captions disappear while the
  current caption remains.
- Change target language, provider, or model and confirm incompatible completed
  captions clear.
- Quit and reopen the app. Confirm no previous caption text returns.

## Appearance and capture isolation

- Change text size, background opacity, and padding in Settings. Confirm the
  visible panel updates immediately and the values survive relaunch.
- Change **Caption font** in the main window and confirm both columns resize
  immediately without changing the panel frame.
- Place the floating panel inside the selected OCR rectangle. Confirm its border,
  hint, and translated text do not enter OCR; ScreenCaptureKit excludes all Live
  Caption windows at the application level.
- Confirm Settings/UserDefaults contain only panel preferences and no source or
  translated caption contents.

## Main-window responsiveness

- Start capture at 8 FPS and scroll the main window continuously. Confirm the
  controls remain responsive and the raw/confirmed diagnostic text blocks do not
  resize the document as their contents change.
- Confirm the raw diagnostic field updates only a few times per second while
  confirmed subtitles and translation rows still appear immediately.
- If capture itself uses too much CPU, compare **Fast** recognition or a lower
  sampling rate. Screen capture and Vision OCR remain local even when translation
  uses Groq or another cloud provider.
