# Governance

This document describes how decisions get made in the RackStack project,
who holds which role, and how the project keeps moving if any one person
becomes unavailable.

It exists to satisfy the OpenSSF Best Practices Silver-tier criteria
[`governance`], [`roles_responsibilities`], and [`access_continuity`].

---

## Model

RackStack uses a **single-maintainer benevolent dictator** model.

The maintainer ([@TheAbider](https://github.com/TheAbider)) makes every
substantive decision about scope, priorities, release timing, and the
architectural direction of the codebase. There is no formal steering
committee, no rotation schedule, and no voting mechanism. The maintainer
also acts as release manager, security responder, infrastructure
operator, and primary code reviewer.

This model fits a project with one contributor. If a few more join, the
maintainer commits to revisiting this document and to a model with
several maintainers and documented decision rights.

## Decision process

The maintainer makes all of these decisions:

| Decision | Where you see it |
| --- | --- |
| New features | Issue or pull request |
| Breaking changes to the command line | "BREAKING" in the changelog, and a new major version |
| When to release | A new version in `Header.ps1`; CI releases it |
| Order of security fixes | [SECURITY.md](SECURITY.md), tiers 1 to 3 |
| Dependency updates | Pull request from Dependabot |
| Rules for the code | `PSScriptAnalyzerSettings.psd1` and [CONTRIBUTING.md](CONTRIBUTING.md) |
| Changes to this page | Pull request |

Anyone is welcome to open an issue or PR. Discussions are public.
External contributions are accepted at the maintainer's discretion;
the maintainer aims to respond to issues within 5 business days and to
PRs within 10 business days.

## Roles and responsibilities

[@TheAbider](https://github.com/TheAbider) holds every role:

- **Maintainer**: has all decision rights above, merges pull requests,
  bumps versions, and answers issues and disclosures.
- **Release manager**: bumps `.VERSION` in `Header.ps1`. CI then builds,
  signs, and publishes to GitHub Releases and the PowerShell Gallery.
- **Security responder**: receives the private reports, triages them by
  the timeline in [SECURITY.md](SECURITY.md), and coordinates fixes and
  public advisories.
- **Infrastructure operator**: manages the repository's settings,
  secrets, and rulesets, and renews `PSGALLERY_API_KEY` and
  `CODECOV_TOKEN`.
- **Code reviewer**: reviews every pull request that isn't from
  Dependabot, and merges only when CI is green.

With a second maintainer, this list will name who holds which role.

## Continuity (bus-factor mitigation)

The project's bus factor is currently **1**. The following mitigations
limit the impact if the maintainer becomes unavailable:

### Code and history
- **All source is public** at https://github.com/TheAbider/RackStack
  under the MIT License. Any forker can pick up development immediately.
- **Full release history is reproducible** from any tagged commit via
  `.\sync-to-monolithic.ps1` + the `ci.yml` compile step (in-box `csc.exe`, see
  `dist/launcher/`). The same source produces the same script, and the same
  EXE apart from the build time and a random ID.
- **CI is fully automated and GitHub-hosted.** No self-hosted
  infrastructure is on the critical path; GitHub-hosted `windows-2025`
  runners are free for public repos.

### Signing-key continuity
- **Sigstore cosign keyless signing** uses GitHub Actions OIDC, not a
  long-lived signing key. A fork on a different account can produce
  signatures with the same cryptographic strength immediately, signed
  by that fork's OIDC identity. Verifiers update the
  `--certificate-identity-regexp` to match the new fork's workflow URL.
- **Build provenance** (SLSA Build Level 2) is produced by GitHub's
  `actions/attest-build-provenance` and kept by GitHub. Anyone can check
  it with `gh attestation verify`.

### Repository access
- `master` branch is protected by the `master-protection` ruleset.
  Maintainer holds admin bypass via `bypass_mode: pull_request`.
- The PSGallery upload token (`PSGALLERY_API_KEY`) and Codecov token
  (`CODECOV_TOKEN`) are GitHub Actions repository secrets. A fork
  operator generates their own tokens; no key handoff required.
- DNS for any custom domain (none currently) is not part of the
  critical path; releases are served from `github.com/TheAbider`
  directly.

### Practical resumption plan
If the maintainer is unavailable for >30 days and resumption is
required:

1. Fork the repository under a new maintainer's account.
2. Update the cosign verification command in release notes with the
   new workflow identity URL.
3. Republish to PowerShell Gallery under the new maintainer (or
   continue publishing the same `RackStack` package if PSGallery
   ownership has been transferred).
4. Update `https://github.com/TheAbider/RackStack` README with a
   pointer to the new canonical fork.

No private keys, passwords, or proprietary credentials are required
for the resumption plan; everything depends only on the public source
code and the new maintainer's own GitHub identity.

## Code of conduct

See [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md). The maintainer enforces
the code of conduct in issues, PRs, and any project communication
channels.

## Changes to this document

Updates to this governance model are tracked via PRs to this file. The
maintainer reviews and merges PRs to GOVERNANCE.md the same way as any
other PR. Substantial changes (e.g. adding a second maintainer) are
announced in the corresponding release's changelog entry.
