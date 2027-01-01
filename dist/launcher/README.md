# RackStack.exe

`RackStack.exe` starts the RackStack script in Windows PowerShell's own console host. It has no PowerShell of its own, and it writes nothing to disk.

There are two forms, and both are built from `RackStack.Launcher.cs`:

| | Where the script is | The EXE |
|---|---|---|
| `RackStack.zip` | `RackStack.ps1`, next to the EXE | The starter, the same file in every release |
| `RackStack.exe` | Inside the EXE, as plain text | New in every release |

The script is the same in both, and it's the `RackStack v{version}.ps1` of the same release.

The zip is the one to use. Antivirus programs flag a small EXE with a script inside more often, and a starter that never changes only has to be cleared once. [Antivirus Detections](../../docs/Antivirus-Detections.md) has more on that.

## Build

`Build-Launcher.ps1` uses the C# compiler that is part of Windows. Nothing is downloaded, and nothing is started.

```powershell
# The starter
.\dist\launcher\Build-Launcher.ps1 -Out RackStack.exe -Version 2027.1.1.0

# With the script inside
.\sync-to-monolithic.ps1
.\dist\launcher\Build-Launcher.ps1 -Out RackStack.exe -Version 1.124.0.0 -Script "builds\RackStack v1.124.0.ps1"
```

CI builds the second one for each release ([`ci.yml`](../../.github/workflows/ci.yml)). It doesn't build the starter. It takes the published one and compares its hash with the one in `starter.json`.

## A new starter

Only needed when `RackStack.Launcher.cs`, `app.manifest`, or the icon has changed. Antivirus vendors don't know the new file, so don't do it for small things.

1. Put the date as the new version into `starter.json`, empty its `sha256`, and merge that.
2. Run the [Starter workflow](../../.github/workflows/starter.yml). It makes a draft release with the EXE.
3. Check that EXE at [VirusTotal](https://www.virustotal.com). If Microsoft flags it, [submit it](https://www.microsoft.com/en-us/wdsi/filesubmission) and wait for the answer.
4. Publish the draft, but not as the latest release: `gh release edit starter-<version> --draft=false --latest=false`
5. Put the SHA-256 into `starter.json`. The next release takes the new starter.

## What it does

- Options go on to the script: `RackStack.exe -Action HealthCheck -Silent` is the same as starting the script with them. The exit code is the one of the script.
- It doesn't ask for administrator rights. RackStack does, in `Assert-Elevation` (`Modules/50-EntryPoint.ps1`).
- `$PSCommandPath` is empty in the script, so RackStack finds its folder from the path of the EXE.
- Exit code 2 means there's no `RackStack.ps1` next to the starter. Exit code 3 means there's no Windows PowerShell 5.1.
