# RackStack

[![Latest release](https://img.shields.io/github/v/release/TheAbider/RackStack?label=release)](https://github.com/TheAbider/RackStack/releases/latest)
[![CI](https://github.com/TheAbider/RackStack/actions/workflows/ci.yml/badge.svg)](https://github.com/TheAbider/RackStack/actions/workflows/ci.yml)

PowerShell menus for setting up Windows servers and Hyper-V hosts. It covers what comes after installing Windows: networking, storage, clustering, VMs, roles, licensing, and updates. The same things can run from a JSON file or from the command line.

It's in production on more than 300 Hyper-V hosts in several separate Active Directory forests.

<img src=".github/assets/configure-server.png" alt="RackStack's Configure Server menu, with the server's current state next to each entry" width="520">

| Area | What it does |
|---|---|
| Network | Static IPs, VLANs, SET teaming, virtual NICs, DNS, iSCSI |
| Storage | iSCSI, Fibre Channel, S2D, SMB3, NVMe-oF, and local disks, with MPIO. Disks and volumes, deduplication, Storage Replica |
| Hyper-V | Virtual switches, VM templates, deploying a queue of VMs, VHDs, checkpoints, Replica |
| Clustering | Failover clusters, cluster shared volumes, drain and resume, readiness checks |
| Roles | AD DS, AD CS, WSUS, DFS, Remote Desktop Services, NPS, Always On VPN, Windows Admin Center |
| Security | RDP, firewall, Defender exclusions, local admins, BitLocker, Group Policy backup, JEA, a read-only CIS L1 scan |
| System | Hostname, domain join, updates, time, power plan, licensing, debloat |
| Monitoring | Health checks, performance trends, event logs, certificates, configuration drift, HTML reports |
| Agents and cloud | RMM agents, log forwarding to a SIEM, Azure Arc, Defender for Endpoint |

Changes go into an audit log and a lot of them can be undone. Dry-run mode shows what would change without changing it.

## Install

```powershell
winget install TheAbider.RackStack

# or with Scoop
scoop bucket add rackstack https://github.com/TheAbider/scoop-bucket
scoop install rackstack

# or with Chocolatey
choco install rackstack
```

Or download `RackStack.zip` from the [latest release](https://github.com/TheAbider/RackStack/releases/latest), unpack it, and start `RackStack.exe`. Windows asks you for administrator rights. The release also has a `RackStack.exe` with everything in one file, but more antivirus programs complain about that one.

To have it under Program Files, with an entry in Settings > Apps, run this in PowerShell as administrator. `RackStack -Action UpdateSelf` updates it later:

```powershell
& ([scriptblock]::Create((irm https://raw.githubusercontent.com/TheAbider/RackStack/master/Install-RackStack.ps1) -replace '^\uFEFF')) -Install
```

`Install-Module RackStack` from the PowerShell Gallery adds cmdlets for a RackStack that's installed already.

The EXE isn't Authenticode-signed, so Windows may say "Unknown publisher", and some antivirus programs flag it. [Antivirus Detections](docs/Antivirus-Detections.md) explains why, and how to check that yours is the real one. If it's a problem, run the `RackStack.ps1` from the zip. It's the same code.

Each release page has SHA-256 hashes, a Sigstore signature, and SLSA build provenance, with the commands to verify them.

You need:

- Windows Server 2008 R2 SP1 through 2025 (Windows 10 and 11 work for testing)
- PowerShell 5.1, which comes with Server 2016 and newer. On older servers, `Install-Prerequisites.ps1` installs it.
- Administrator rights

## Configuration

On the first start, a wizard asks for your domain, DNS servers, admin account, and iSCSI subnet, and saves them in `rackstack.config.json` next to the EXE. To fill it in beforehand, rename `rackstack.config.example.json` from the zip and edit that. Updates don't touch it.

You can also set VM templates, VM names, license keys, agent installers, storage paths, SAN pairs, and a file server for ISOs and VHDs. The [configuration guide](docs/Configuration.md) has every field.

## Batch Mode

Put a `batch_config.json` next to the EXE and it sets up the server from that when it starts:

```json
{
    "ConfigType": "VM",
    "Hostname": "WEB-01",
    "IPAddress": "10.0.1.100",
    "SubnetCIDR": 24,
    "Gateway": "10.0.1.1",
    "DNS1": "10.0.1.10",
    "DomainName": "corp.example.com",
    "EnableRDP": true,
    "AutoReboot": true
}
```

It skips what's already done, so you can run the same file again. If a step fails, it offers to roll back. `"ConfigType": "HOST"` adds the steps for Hyper-V hosts. The menu can write a file for you from a server that's already set up. See [Batch Mode](docs/Batch-Mode.md).

## Command line

There are 201 CLI actions for scripts, Ansible, and RMM tools:

```powershell
RackStack.exe -ListActions
RackStack.exe -Action QuickScan -Silent
RackStack.exe -Action Cleanup -Tier Standard -Silent
RackStack.exe -Action HealthCheck -OutputFormat JSON -Silent
RackStack.exe -Action Batch -Config "C:\path\to\config.json" -Silent
```

The exit code is 0 if it worked and 1 if it didn't. See the [list of actions](docs/CLI-Actions.md), and the [wiki](https://github.com/TheAbider/RackStack/wiki/CLI-Automation) for parameters, JSON output, Ansible, and running it on remote servers.

## Docs

- Setup: [Configuration](docs/Configuration.md), [Batch Mode](docs/Batch-Mode.md), [Configuration Export](docs/Configuration-Export.md), [File Server](docs/FileServer-Setup.md), [VHD Preparation](docs/VHD-Preparation.md)
- Storage: [Storage Backends](docs/Storage-Backends.md), [Storage Manager](docs/Storage-Manager.md)
- Hyper-V: [Cluster Management](docs/Cluster-Management.md), [Hyper-V Replica](docs/Hyper-V-Replica.md)
- Roles: [Role Templates](docs/Server-Role-Templates.md), [AD DS Promotion](docs/AD-DS-Promotion.md)
- Runbooks: [HA iSCSI](docs/Runbook-HA-iSCSI.md), [Host Migration](docs/Runbook-Host-Migration.md), [VM Deployment](docs/Runbook-VM-Deployment.md)
- Problems: [Troubleshooting](docs/Troubleshooting.md), [Antivirus Detections](docs/Antivirus-Detections.md)

The [wiki](https://github.com/TheAbider/RackStack/wiki) has more, and the [changelog](Changelog.md) lists what changed.

## Development

```powershell
git clone https://github.com/TheAbider/RackStack.git
cd RackStack
Set-ExecutionPolicy -ExecutionPolicy Bypass -Scope Process
.\RackStack.ps1               # loads the 81 modules in Modules/ and starts
.\sync-to-monolithic.ps1      # puts them all into one file, RackStack v{version}.ps1
```

CI makes `RackStack.zip` and `RackStack.exe` from that single file ([dist/launcher](dist/launcher/README.md)). [CONTRIBUTING.md](CONTRIBUTING.md) has the modules and the code style.

### Testing

```powershell
powershell -ExecutionPolicy Bypass -File Tests\Run-Tests.ps1     # structural tests, about 6 minutes
powershell -ExecutionPolicy Bypass -File Tests\pester-check.ps1  # Pester
powershell -ExecutionPolicy Bypass -File Tests\pssa-check.ps1    # PSScriptAnalyzer
```

## Thanks

To Ravi, whose existence provided the spite-fueled motivation to build this entire project from scratch.

MIT license.
