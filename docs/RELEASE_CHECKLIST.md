# Release acceptance checklist

This checklist is the publication gate for v0.1.0. Do not make the repository public or publish the release until every required item passes with the same downloaded GitHub asset.

## Automated contract

- [ ] `./script/run_checks.sh release` passes in a clean checkout.
- [ ] `./script/build_release.sh --version 0.1.0 --build-number 1` succeeds.
- [ ] The archive filename and checksum filename are exact.
- [ ] The extracted app is arm64 and declares macOS 14 minimum.
- [ ] `codesign --verify --deep --strict` succeeds before and after archive extraction.
- [ ] The stable designated requirement is `identifier "com.jc.LiveCaption"`.
- [ ] Gatekeeper assessment rejects the preview for lack of trusted/notarized distribution, not signature corruption.
- [ ] CI passes without provider secrets or live model dependencies.

## Artifact inspection

- [ ] No token, `.env`, caption text/history, copyrighted capture, `.DS_Store`, `.build`, or local preference data.
- [ ] No resource fork, FinderInfo, or other signing-damaging metadata.
- [ ] Icon, version `0.1.0`, build `1`, copyright, and bundle identifier are correct.
- [ ] ZIP checksum exactly matches the published `.sha256` asset.

## Two-hour soak test

Use self-created demonstration subtitles. Record metrics, not subtitle contents.
Start the opt-in recorder against the downloaded candidate with `./script/run_soak_test.sh --app "/Applications/Live Caption.app"` and follow [SOAK_TESTING.md](SOAK_TESTING.md).

| Metric | Start | 30 min | 60 min | 90 min | 120 min |
| --- | --- | --- | --- | --- | --- |
| CPU |  |  |  |  |  |
| Memory |  |  |  |  |  |
| UI/scroll responsiveness |  |  |  |  |  |
| OCR latency |  |  |  |  |  |
| Translation latency |  |  |  |  |  |
| Queue depth |  |  |  |  |  |
| Skipped captions |  |  |  |  |  |

- [ ] No unbounded resource growth.
- [ ] OCR and translation remain responsive at the intended settings.
- [ ] Stopping/restarting capture and showing/hiding the panel remain reliable.

## Resilience scenarios

- [ ] Provider/network loss and recovery while OCR continues.
- [ ] Sleep/wake.
- [ ] Screen Recording denial, revocation, and regrant.
- [ ] Provider/model/language changes with queued work.
- [ ] Display removal, resolution change, and reselection.
- [ ] Fullscreen Spaces and click-through watching mode.
- [ ] App quit/relaunch with preferences restored and caption history absent.

## Download test on Mac A and Mac B

For each Apple-silicon Mac, download from GitHub Releases—not a local file share.

- [ ] Verify checksum.
- [ ] Observe the expected Gatekeeper warning.
- [ ] Complete Privacy & Security → Open Anyway.
- [ ] Grant Screen Recording and reopen if requested.
- [ ] Select an area and validate OCR/background filtering.
- [ ] Configure at least one provider and translate.
- [ ] Move/resize the panel, switch to watching mode, and test fullscreen.
- [ ] Replace one release candidate with another and recheck permissions.

## Product and repository review

- [ ] All documentation links work.
- [ ] Screenshots show actual UI, self-created content, no account details/tokens/notifications, and useful alt text.
- [ ] Screenshots remain legible on light and dark system appearances.
- [ ] Bug/feature/PR templates work.
- [ ] Private vulnerability reporting is enabled.
- [ ] Repository description, topics, social preview, license, and disclaimer are present.
- [ ] Draft v0.1.0 pre-release contains generated notes, ZIP, checksum, and the unnotarized-install warning.

## Publication

- [ ] Both Macs passed using the same GitHub asset.
- [ ] Repository changed from private to public only after acceptance.
- [ ] Draft v0.1.0 published as a pre-release.
