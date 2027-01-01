# Distribution channels

RackStack ships through multiple Windows package managers in addition to
the GitHub Releases page. This directory holds the per-channel manifests
and submission scaffolding. All of these are live:

- [GitHub Releases](https://github.com/TheAbider/RackStack/releases/latest): download `RackStack.zip`, unpack it, and start `RackStack.exe`
- [PowerShell Gallery](https://www.powershellgallery.com/packages/RackStack): `Install-Module RackStack`
- [Scoop](https://scoop.sh/): `scoop bucket add rackstack https://github.com/TheAbider/scoop-bucket; scoop install rackstack`
- [Chocolatey](https://community.chocolatey.org/packages/rackstack): `choco install rackstack`
- [winget](https://github.com/microsoft/winget-pkgs): `winget install TheAbider.RackStack`

## winget

Automated as a step in `.github/workflows/ci.yml`; it runs inside the
release job right after the GitHub Release is created. (It is inlined
rather than a separate `release:`-triggered workflow because a release
created with `GITHUB_TOKEN` does not trigger `release` event workflows.)
The step uses Microsoft's `wingetcreate` CLI directly, not a winget
submission Action, because the popular one pulls in an unpinned
transitive action that the repo's SHA-pinning policy rejects.

`wingetcreate update` copies the last manifest in `microsoft/winget-pkgs`
and changes the version, the address, and the hash. So a release where
something else changes goes in by hand, such as 1.124.0, the first one
with `RackStack.zip`. See `winget/README.md`. CI uses the repo secret
`WINGET_TOKEN` (a classic Personal Access Token with the `public_repo`
scope) for its pull requests.

## Scoop

RackStack has its own bucket, [scoop-bucket](https://github.com/TheAbider/scoop-bucket).
See `scoop/README.md`.

## Chocolatey

Automated like winget, as a step in the same release job. It runs if the
repo secret `CHOCO_API_KEY` is there. A moderator looks at each new
version, so it shows up there later than in the other channels. See
`chocolatey/README.md`.

## Verification (every channel)

Scoop, Chocolatey, and winget all download `RackStack.zip` from the
GitHub release and check its SHA-256 hash. To check more than that after
installing, ask GitHub which workflow built the EXE you have (SLSA Build
Level 2):

```powershell
gh attestation verify (Get-Command RackStack.exe).Source --owner TheAbider
```

With Scoop and Chocolatey, `Get-Command` finds their small stand-in and not
RackStack itself. `scoop prefix rackstack` shows the folder of the real
one. With Chocolatey, it's in `C:\ProgramData\chocolatey\lib\rackstack\tools`.

The zip itself is also signed with Sigstore. Its `.sig` and `.pem` files
are on the release page:

```powershell
$who = '^https://github.com/TheAbider/RackStack/.github/workflows/ci.yml@refs/heads/master$'
cosign verify-blob `
  --certificate RackStack.zip.pem `
  --signature RackStack.zip.sig `
  --certificate-identity-regexp $who `
  --certificate-oidc-issuer https://token.actions.githubusercontent.com `
  RackStack.zip
```
