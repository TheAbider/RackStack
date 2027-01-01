# Distribution channels

RackStack ships through multiple Windows package managers in addition to
the GitHub Releases page. This directory holds the per-channel manifests
and submission scaffolding.

| Channel | Status | Install |
|---|---|---|
| [GitHub Releases](https://github.com/TheAbider/RackStack/releases/latest) | Live, every release | Download `RackStack.exe`, run as Administrator |
| [PowerShell Gallery](https://www.powershellgallery.com/packages/RackStack) | Live, every release | `Install-Module RackStack` |
| [Scoop](https://scoop.sh/) | Live | `scoop bucket add rackstack https://github.com/TheAbider/scoop-bucket; scoop install rackstack` |
| [Chocolatey](https://community.chocolatey.org/packages/rackstack) | Live | `choco install rackstack` |
| [winget](https://github.com/microsoft/winget-pkgs) | Live | `winget install TheAbider.RackStack` |

## winget

Automated as a step in `.github/workflows/ci.yml`; it runs inside the
release job right after the GitHub Release is created. (It is inlined
rather than a separate `release:`-triggered workflow because a release
created with `GITHUB_TOKEN` does not trigger `release` event workflows.)
The step uses Microsoft's `wingetcreate` CLI directly, not a winget
submission Action, because the popular one pulls in an unpinned
transitive action that the repo's SHA-pinning policy rejects.

`wingetcreate update` only works for a package that already exists in
`microsoft/winget-pkgs`. The first version, 1.123.1, went in by hand and
is merged, so every release from here on is submitted by CI. It uses the
repo secret `WINGET_TOKEN` (a classic Personal Access Token with the
`public_repo` scope) for its update PRs.

## Scoop

RackStack has its own bucket, [scoop-bucket](https://github.com/TheAbider/scoop-bucket).
See `scoop/README.md`.

## Chocolatey

Automated like winget, as a step in the same release job. It runs if the
repo secret `CHOCO_API_KEY` is there. A moderator looks at each new
version, so it shows up there later than in the other channels. See
`chocolatey/README.md`.

## Verification (every channel)

The EXE is signed with Sigstore, and GitHub certifies which workflow
built it (SLSA Build Level 2). Verify both with:

```powershell
# Cosign keyless signature
$exe = (Get-Command RackStack.exe).Source
$who = '^https://github.com/TheAbider/RackStack/.github/workflows/ci.yml@refs/heads/master$'
cosign verify-blob `
  --certificate "$exe.pem" `
  --signature "$exe.sig" `
  --certificate-identity-regexp $who `
  --certificate-oidc-issuer https://token.actions.githubusercontent.com `
  $exe

# GitHub-native attestation
gh attestation verify RackStack.exe --owner TheAbider
```

The `.sig` and `.pem` files are always attached to the matching GitHub
Release. Some package managers (scoop, chocolatey) don't download these
alongside the binary; download them manually from the release page if
you want to verify post-install.
