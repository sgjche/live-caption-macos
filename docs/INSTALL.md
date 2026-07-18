# Install Live Caption

Live Caption v0.1.0 supports macOS 14 or newer on Apple-silicon Macs. The technical preview is ad-hoc signed and unnotarized: it has an integrity signature, but not an Apple-verified Developer ID signature. Apple has not notarized or malware-checked this preview.

## Download and verify

1. Download only these two files from the project’s [official GitHub Release](https://github.com/sgjche/live-caption-macos/releases/tag/v0.1.0):
   - `LiveCaption-v0.1.0-macos-arm64.zip`
   - `LiveCaption-v0.1.0-macos-arm64.zip.sha256`
2. In Terminal, change to the download folder and calculate the checksum:

   ```bash
   shasum -a 256 LiveCaption-v0.1.0-macos-arm64.zip
   ```

3. Compare every character of the result with the published `.sha256` file. Do not open the app if they differ.
4. Unzip the archive and move **Live Caption.app** to Applications.

The checksum confirms that the archive matches the project’s published asset. It does not replace notarization or independent review of source code.

## First launch and Gatekeeper

1. Open **Live Caption.app** once. macOS will block or warn because the app is not Developer ID signed or notarized.
2. Open **System Settings → Privacy & Security**.
3. Scroll to **Security** and select **Open Anyway** for Live Caption.
4. Authenticate when macOS asks, then confirm **Open**.

This is Apple’s supported per-app override. See [Apple’s current Gatekeeper instructions](https://support.apple.com/en-ca/102445). The **Open Anyway** control normally appears only after a blocked launch attempt and remains available for a limited time.

Do not globally disable Gatekeeper. This project does not recommend `sudo spctl --master-disable`, blanket quarantine removal, or any command that weakens checks for unrelated apps.

## Screen Recording permission

Live Caption captures only the screen rectangle you select, but macOS grants this through Screen Recording permission.

1. In Live Caption, select **Request Permission**.
2. In **System Settings → Privacy & Security → Screen & System Audio Recording**, enable Live Caption.
3. Quit and reopen Live Caption if macOS requests it.
4. Back in the app, select **Refresh**. The first section should say **Permission granted**.

Live Caption does not need microphone permission. Audio transcription is not part of this version.

## Upgrade a preview

1. Stop capture and quit Live Caption.
2. Download and verify the new release ZIP and checksum.
3. Replace the old app in Applications with the new one.
4. Open the new version. A release-candidate build may trigger Gatekeeper again because this preview is not Developer ID signed.

Provider endpoints, model choices, OCR controls, panel placement, and appearance are stored in local preferences. Tokens are stored separately in Keychain. Caption contents and history are not saved and cannot migrate.

If Screen Recording is no longer recognized after replacement, follow [the permission repair steps](TROUBLESHOOTING.md#screen-recording-permission-is-not-recognized).

## Remove Live Caption

Quit the app and move it from Applications to Trash. To remove its Screen Recording grant, use System Settings or run:

```bash
tccutil reset ScreenCapture com.jc.LiveCaption
```

You can clear stored provider tokens from Live Caption Settings before removing the app. Other preferences may remain in your user library unless removed manually.
