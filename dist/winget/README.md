# winget manifests

winget installs RackStack from the manifests in [microsoft/winget-pkgs](https://github.com/microsoft/winget-pkgs/tree/master/manifests/t/TheAbider/RackStack). `template` is the form they have now. The folders with a version number are what went in by hand.

## A new version

CI hands it in at the end of a release: the step "Submit to winget-pkgs" in [`ci.yml`](../../.github/workflows/ci.yml) runs `wingetcreate update`. That copies the last manifest and changes the version, the address, and the hash.

If something else changes, it has to go in by hand. 1.124.0 is such a version, because it's the first one with `RackStack.zip`.

1. Copy `template` to a folder with the version number. Fill in the version in all three files, the hash of `RackStack.zip`, and the date.
2. `winget validate --manifest <folder>`
3. `wingetcreate submit <folder>`

The [Packages workflow](../../.github/workflows/packages.yml) installs the template with winget, updates it, and removes it, whenever something in `dist/` changes.

## Why it looks like this

- `NestedInstallerType: portable`: there's no installer. winget unpacks the zip into a folder of its own.
- `ArchiveBinariesDependOnPath: true`: winget puts that folder on the PATH. Otherwise it makes a link to the EXE in another folder, and RackStack looks for its script next to the link.
- `Platform: Windows.Desktop`: there's no value for servers. winget works on Windows Server all the same.

## Releases stay

Each manifest has the address of one release in it, and old versions stay in winget and Chocolatey. So a release must never be deleted. CI did that until July 2026, and `choco install rackstack` didn't work for about two months. Section 206 of `Tests/Run-Tests.ps1` makes sure that no workflow deletes one.
