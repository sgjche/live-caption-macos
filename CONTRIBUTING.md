# Contributing to Live Caption

Thank you for helping improve Live Caption. The project favors small, reviewable changes that preserve privacy, predictable resource use, and OCR-only operation when translation fails.

## Before opening an issue

- Search existing issues and read [TROUBLESHOOTING.md](docs/TROUBLESHOOTING.md).
- Include macOS version, Mac model/chip, memory, display arrangement, provider preset, model name, and the relevant settings.
- Reproduce OCR problems with self-created text when possible.
- Do not upload copyrighted video, private captions, API tokens, Keychain data, or unredacted provider responses.
- Report security issues privately as described in [SECURITY.md](SECURITY.md).

## Development workflow

1. Fork the repository and create a focused branch.
2. Build and run the checks:

   ```bash
   ./script/run_checks.sh debug
   ```

3. Test the affected behavior manually. Capture/permission and floating-window changes need a real app launch.
4. Update user-facing documentation and `CHANGELOG.md` when behavior changes.
5. Open a pull request using the template. Explain the user-visible result, tests, privacy impact, and performance impact.

Read [BUILDING.md](docs/BUILDING.md) for prerequisites and project structure. Do not add live provider credentials to tests or CI. Provider tests must use deterministic protocol stubs.

## Product constraints

- Screen images never go to translation providers.
- Caption contents and history remain memory-only unless a future, explicit product decision changes that contract.
- Provider failures must not stop local OCR capture.
- Avoid concurrent model requests by default; 16 GB Apple-silicon Macs are a primary target.
- Keep the interface native, keyboard accessible, and responsive while capturing.

By submitting a contribution, you agree that it is licensed under the project’s MIT License.
