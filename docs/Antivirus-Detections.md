# Antivirus Detections

Some antivirus programs take `RackStack.exe` for malware. That's a false alarm. This page says why it happens, how you can check that your file is the one from the release, and what to do about the alert.

If you came here because of a VirusTotal result or a quarantine message, start with [Verify what you have](#verify-what-you-have).

---

## Table of Contents

- [Why it happens](#why-it-happens)
- [Verify what you have](#verify-what-you-have)
- [Telling a false positive from a real problem](#telling-a-false-positive-from-a-real-problem)
- [Restoring from quarantine](#restoring-from-quarantine)
- [Avoiding it entirely: run the script](#avoiding-it-entirely-run-the-script)
- [Reporting a new detection](#reporting-a-new-detection)

---

## Why it happens

Most of these engines don't know the file. They guess from what it looks like, and RackStack has a few things in common with malware:

| What they see | Why it's that way |
|---|---|
| The EXE isn't signed | A certificate costs money every year and has the name of a person or a company in it. This project has none. |
| A small program starts a PowerShell script | RackStack is a PowerShell script, and the EXE makes it easy to start. A lot of malware is built like that, too. |
| The script changes Defender exclusions and Windows services | Microsoft recommends these exclusions for Hyper-V hosts, clusters, and servers with iSCSI or SAN disks. |
| Hardly anybody has the file yet | Each release is new. |

On January 1, 2027, we uploaded variants of the program to VirusTotal to find out what sets the engines off:

| File | Engines that flag it | Microsoft |
|---|---|---|
| `RackStack.exe` 1.123.2, with the script inside | 9 of 70 | flags it |
| The same, but the EXE doesn't ask for administrator rights, and its icon has no compressed pictures | 7 of 70 | doesn't |
| Only the part that starts the script | 3 of 70 | doesn't |
| The script as a `.ps1` file | 2 of 59 | doesn't |

That's why some things are different since 1.124.0:

- `RackStack.zip` has the starter and the script as two files. The starter is the same file in every release, so a vendor only has to clear it once.
- The EXE doesn't ask for administrator rights itself. RackStack asks for them once it's running.
- `RackStack.exe` is still there, with everything in one file. It's a new file in every release, and more engines flag it.

Up to 1.122.4, [ps2exe](https://github.com/MScholtes/PS2EXE) made the EXE. So much malware uses it that one of our files went from 8 to 19 detections without a single byte changing. Since then, a small program of our own runs the script in Windows PowerShell's console host. See [`dist/launcher/`](../dist/launcher/).

Names you may see are `Trojan:Win32/Wacatac.B!ml` from a scan, and `Behavior:Win32/DefenseEvasion.A!ml` while RackStack runs. The `!ml` at the end means that machine learning guessed it.

---

## Verify what you have

Do this first. It answers the question, whatever an antivirus program says.

<picture>
  <source media="(max-width: 600px) and (prefers-color-scheme: dark)" srcset="images/verify-phone-dark.svg">
  <source media="(max-width: 600px)" srcset="images/verify-phone.svg">
  <source media="(prefers-color-scheme: dark)" srcset="images/verify-dark.svg">
  <img alt="Your antivirus reports RackStack.exe. Compute its SHA-256 hash. Is it in release-hashes.txt for the same version, and do the cosign signature and the SLSA provenance verify? If both are true, it's a false positive: restore the file from quarantine, or run the .ps1 instead. If one of them isn't, stop, don't run it, download it again from the GitHub release, and report it." src="images/verify.svg">
</picture>

### 1. Hash

```powershell
(Get-FileHash RackStack.exe -Algorithm SHA256).Hash.ToLower()
```

This hash has to be in the `release-hashes.txt` of your version, which is on [every release page](https://github.com/TheAbider/RackStack/releases). If your EXE came out of `RackStack.zip`, look for the line `RackStack.zip/RackStack.exe`.

### 2. Build provenance

This shows that GitHub built the file from the source in this repository, and from which commit. Nobody else can make a file that passes.

```powershell
gh attestation verify RackStack.exe --owner TheAbider
```

### 3. Sigstore signature

This one is for the file you downloaded. Put its `.pem` and `.sig` files from the release next to it:

```powershell
$who = '^https://github.com/TheAbider/RackStack/.github/workflows/ci.yml@refs/heads/master$'
cosign verify-blob `
  --certificate RackStack.zip.pem `
  --signature RackStack.zip.sig `
  --certificate-identity-regexp $who `
  --certificate-oidc-issuer https://token.actions.githubusercontent.com `
  RackStack.zip
```

Nothing in a release comes from somebody's own computer. GitHub builds all of it from the public source here, and a CycloneDX SBOM lists what went in. The script is in the zip, so you can read what RackStack does.

---

## Telling a false positive from a real problem

If the hash matches and the attestations verify, the binary is authentic and any detection is a
false positive by definition: whatever it does, it is what the public source does.

When reading a VirusTotal result, the *pattern* of detections matters more than the count:

**Consistent with a false positive**
- Verdicts are generic ML labels: `*.!ml`, `ML.Attribute.*`, `Static AI`, `*.ml.score`,
  `Malicious (high Confidence)`, `Artemis!<hex>`, `Trojan.MSIL.Gen.*`
- Major engines are silent: Kaspersky, ESET, BitDefender, Sophos, Avast/AVG, Malwarebytes,
  Fortinet, Google, CrowdStrike
- The "popular threat label" names a specific malware family that does not match the file's
  actual architecture. This label is chosen by clustering the family strings that detecting
  engines report, so a handful of low-tier engines bucketing every unsigned .NET binary into one
  generic family is enough to produce a frightening headline.

**Worth taking seriously**
- Multiple major engines agree on a specific named family
- The hash does not match `release-hashes.txt`
- `gh attestation verify` or `cosign verify-blob` fails
- The file did not come from the GitHub release, PowerShell Gallery, Scoop, Chocolatey, or winget

---

## Restoring from quarantine

Only after you have verified the hash and attestations above.

If the tool was quarantined **mid-run**, some configuration may have been applied and some not.
Check the action history and undo state before continuing:

```
%ProgramData%\RackStack\state\
```

Then restore and exclude, from an elevated PowerShell session:

```powershell
# See what was quarantined
Get-MpThreat | Select-Object ThreatName, Resources

# Restore it (substitute the ThreatName reported above)
& "$env:ProgramFiles\Windows Defender\MpCmdRun.exe" -Restore -Name "Behavior:Win32/DefenseEvasion.A!ml"

# Exclude the location you run it from
Add-MpPreference -ExclusionPath 'C:\Path\To\RackStack.exe'
```

> Adding an antivirus exclusion reduces your security posture. Scope it to the specific file
> path, not a whole drive, and remove it when you are finished.

---

## Avoiding it entirely: run the script

The `RackStack.ps1` in the zip is all of RackStack. The EXE only starts it, and you can do that yourself:

```powershell
Set-ExecutionPolicy -ExecutionPolicy Bypass -Scope Process
.\RackStack.ps1
```

On the release page, the same file is called `RackStack v{version}.ps1`.

The module from the PowerShell Gallery is no way around it, because it uses the `RackStack.exe` that's installed.

---

## Reporting a new detection

When a vendor clears a false alarm, that's for one file only. For the EXE in `RackStack.zip` it lasts, because that file stays the same. The single `RackStack.exe` is a new file in every release, so it can be flagged again. That's why reports help.

Please [open an issue](https://github.com/TheAbider/RackStack/issues) with:

- The RackStack version and the SHA-256 you computed
- The engine and the exact detection name
- Whether it was a static scan or fired while the tool was running
- A VirusTotal link if you have one

We report false alarms to the vendors, with the build provenance and the public source.

---

## Related

- [Security Policy](../SECURITY.md): release verification and vulnerability reporting
- [Troubleshooting](Troubleshooting.md): operational issues
