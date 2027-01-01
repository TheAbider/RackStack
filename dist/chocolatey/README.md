# Chocolatey package

`choco install rackstack` uses the package made from `rackstack.nuspec` and `tools/`. It doesn't contain RackStack itself. `tools/chocolateyinstall.ps1` downloads `RackStack.zip` from the GitHub release, compares it with the SHA-256 in the package, and unpacks it.

## A new version

CI does it at the end of a release, if the repo secret `CHOCO_API_KEY` is there: the step "Publish to Chocolatey" in [`ci.yml`](../../.github/workflows/ci.yml) fills in the version and the hash, then it runs `choco pack` and `choco push`.

After that, the version goes through Chocolatey's checks:

1. Automatic ones: they look at the package, install and uninstall it, and upload its files to VirusTotal. Mails about them go to the owner of the package.
2. A moderator looks at it, and that can take days. If many antivirus programs flag something, the moderator has to make an exception, and that counts for one version only.

Answer a moderator on the [package page](https://community.chocolatey.org/packages/rackstack). If only the package has to change and not RackStack, run the CI workflow by hand with the version number. It builds the package again with the files of that release.

## Build it locally

```powershell
$ver = '1.124.0'
$hash = 'the hash of RackStack.zip from release-hashes.txt'
(Get-Content tools\chocolateyinstall.ps1 -Raw) -replace '__VERSION__', $ver -replace '__CHECKSUM_SHA256__', $hash |
    Set-Content tools\chocolateyinstall.ps1
(Get-Content rackstack.nuspec -Raw) -replace '<version>0\.0\.0</version>', "<version>$ver</version>" -replace '@v0\.0\.0/', "@v$ver/" |
    Set-Content rackstack.nuspec
choco pack rackstack.nuspec
```

Don't commit these two files with a version in them.
