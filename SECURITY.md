# Security policy

## Supported versions

The latest published technical preview is the only supported version during the 0.x phase. Update to the newest release before reporting a vulnerability.

## Report a vulnerability privately

Please use GitHub’s private vulnerability reporting for this repository:

[Report a security vulnerability](https://github.com/sgjche/live-caption-macos/security/advisories/new)

Do not open a public issue for suspected credential exposure, arbitrary code execution, unintended screen/text disclosure, provider-token handling, or release-artifact tampering. Include reproduction steps, impact, affected version/commit, and a minimal proof of concept that contains no third-party private data.

Maintainers will acknowledge a complete report when available, investigate it privately, and coordinate disclosure and remediation through the GitHub advisory. This volunteer project cannot promise a specific response time.

## Release trust model

v0.1.0 artifacts are ad-hoc signed and unnotarized. The signature detects bundle damage after packaging, but it does not establish an Apple-verified developer identity. Verify the published SHA-256 checksum and download only from this repository’s Releases page. See [INSTALL.md](docs/INSTALL.md).
