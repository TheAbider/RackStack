# Roadmap

What's planned for RackStack over the next year, and what isn't. One person maintains it, so the list is short and has no dates. What's done is in the [changelog](Changelog.md).

OpenSSF asks for a page like this (`documentation_roadmap`) before a project gets its Silver badge, which RackStack has.

## Planned

- Sign the git tags. The files of a release are signed, its tag isn't. This also meets OpenSSF's `version_tags_signed`.
- Measure test coverage on more modules: `06-NetworkAdapters`, `07-IPConfiguration`, `13-Timezone`, and `21-Licensing`. Today it's measured on two, `02-Logging` and `03-InputValidation`. The others have the checks in `Tests/Run-Tests.ps1`, and most of those read the code instead of running it.
- A parts list (SBOM) for the PowerShell Gallery module alone. The one in each release covers the whole repository.

## Held back

These were tried or designed, but they aren't safe enough to ship yet.

### Replace the Remote Desktop certificate

`78-CertificateAudit` only shows which certificate is in use. By default `NETWORK SERVICE` can't read the private key of a new self-signed one, so a mistake locks you out of Remote Desktop. Whether `SSLCertificateSHA1Hash` can be written depends on the Windows build, too. It needs the right permission on the key, proven on a real server with Remote Desktop turned on.

### Replace the WinRM HTTPS certificate

Rebuilding the listener can cut off the session that's doing it. This waits for the same work as the one above, and for a safe way to swap the listener.

### Set up RDS session collections

`80-RemoteDesktopServices` installs the roles and sets the licensing mode. The next step, `New-RDSessionDeployment`, changes the whole server and needs a restart, so it has to be tried on a real RDS server first. Activating CALs stays in Microsoft's RD Licensing Manager, where the license keys belong.

### Storage benchmarks with diskspd

`diskspd.exe` is a separate download from Microsoft, and RackStack doesn't fetch programs it can't verify. It could use the file if you've put it on the server yourself.

## If somebody needs it

- A native ARM64 EXE. Today's launcher isn't built for one kind of processor.
- Features for PowerShell 7 only. The module works in 5.1 and in 7.
- `FleetScan` over WinRM HTTPS.

## Not planned

- Switching between Server Core and Desktop Experience. Windows can't do that after the installation anymore.
- Linux or macOS. RackStack is about Hyper-V, BitLocker, Failover Clustering, MPIO, and Active Directory.
- A rewrite in another language. Every module and its tests would start from zero.
- A graphical interface. Text menus also work over SSH and on a bare console.
- A web dashboard or a REST API. Other tools can read what `-OutputFormat JSON` prints.
- OSS-Fuzz. It doesn't know PowerShell. `Tests/Pester/Fuzz.Tests.ps1` throws random input at the validators instead.
- A second maintainer. [GOVERNANCE.md](GOVERNANCE.md) says how that would work if it's ever needed.

## Versions

A fix raises the last number, a new feature the middle one. A serious security fix doesn't wait for anything else, and [SECURITY.md](SECURITY.md) says how fast it comes. There's a 2.0 only if `rackstack.config.json` or the command line has to change in a way that breaks yours, and it would come with a tool that converts the old file.

## Ideas

Open an [issue](https://github.com/TheAbider/RackStack/issues/new/choose). This page changes when something on it is done, dropped, or added.
