# Scoop manifest

`rackstack.json` here is a reference **template** (version `0.0.0`,
zeroed hash). The **live** manifest users actually install from lives in
the dedicated bucket repo with real version + hash values; see below.

## The bucket

The bucket is live at **https://github.com/TheAbider/scoop-bucket**.
Users install with:

```powershell
scoop bucket add rackstack https://github.com/TheAbider/scoop-bucket
scoop install rackstack
scoop update rackstack    # picks up new releases
```

When a new RackStack version is out, put its version, address, and hash
into the bucket's `rackstack.json`. The hash is the one of `RackStack.zip`
in `release-hashes.txt`. Everything else should be the same as in this
template.

Scoop puts each version into its own folder, and RackStack keeps its
settings next to the EXE. So `pre_install` copies them over from the
folder that had them last.

## Optional: submit to ScoopInstaller/Extras

The official `extras` bucket maintained by the Scoop community.
Submission via PR to https://github.com/ScoopInstaller/Extras. Pro:
discoverable by default `scoop search` without adding the custom
bucket. Con: subject to community review. The `checkver` block in this
manifest is already in the format the Extras auto-update bot understands.
Not required; the custom bucket above already works.

## Verification

Scoop compares the hash of the zip. To see which workflow built the EXE
you have:

```powershell
gh attestation verify "$(scoop prefix rackstack)\RackStack.exe" --owner TheAbider
```
