# CLI Actions

Run one with `RackStack.exe -Action <name>`. `-ListActions` prints this list, and with `-OutputFormat JSON` it does so as JSON. The [wiki](https://github.com/TheAbider/RackStack/wiki/CLI-Automation) has parameters and examples.

## System

| Action | What it does |
|---|---|
| `Cleanup` | Disk cleanup (Light/Standard/Aggressive) |
| `Debloat` | Remove bloatware and telemetry |
| `HealthCheck` | System health report |
| `QuickScan` | Health + disk + debloat analysis |
| `Batch` | JSON-driven full configuration |
| `Remediate` | Auto-fix drifted settings |
| `Win11Cleanup` | Apply Windows 10-style UI tweaks (Win11/2025) |
| `DarkMode` | Set OS to dark theme |
| `LightMode` | Set OS to light theme |

## Inventory

| Action | What it does |
|---|---|
| `Inventory` | Server inventory for CMDB |
| `Export` | Comprehensive server profile export |
| `SysInfoAudit` | Comprehensive system snapshot |
| `BIOSAudit` | BIOS/firmware + serial numbers |
| `SoftwareList` | Installed software audit |
| `HotfixAudit` | Installed hotfix/KB inventory |
| `FeatureAudit` | Installed roles + features |
| `DotNetAudit` | .NET Framework + Runtime versions |
| `WindowsCapabilityAudit` | Installed capabilities + RSAT |

## Monitoring

| Action | What it does |
|---|---|
| `Snapshot` | Performance metric capture |
| `Trend` | Performance trend analysis |
| `Watch` | Threshold-based monitoring gate |
| `Alert` | Webhook/email/event log alerting |
| `Uptime` | Uptime + reboot history |
| `SLAReport` | Uptime SLA compliance report |
| `CPUAudit` | CPU topology + utilization |
| `MemoryAudit` | RAM + DIMM + page file audit |
| `DiskAudit` | Physical disk + volume utilization |
| `TempAudit` | Temp file + reclaimable space analysis |
| `EventLogCapacityAudit` | Event log sizes + retention + capacity warnings |
| `Dashboard` | Serve HealthDashboard as HTML + JSON via HttpListener (default 127.0.0.1:8080) |

## Compliance

| Action | What it does |
|---|---|
| `Compliance` | Unified health + readiness + drift report |
| `PolicyCheck` | Custom compliance policy validation |
| `DriftCheck` | Configuration drift detection |
| `Diff` | Full-profile change detection |
| `Baseline` | Capture known-good profile |
| `BaselineDiff` | Compare two saved baselines |
| `Compare` | Side-by-side host comparison |
| `Aggregate` | Fleet-wide report aggregation |
| `Validate` | Pre/post change validation diff |
| `Readiness` | Pre-deployment readiness checklist |
| `ReportHTML` | Generate HTML reports |
| `CISScan` | Read-only CIS Windows Server L1 benchmark scan (scored subset; HTML + JSON report) |

## Security

| Action | What it does |
|---|---|
| `Harden` | CIS-lite security hardening audit |
| `RegistryAudit` | Security hardening baseline |
| `TLSAudit` | TLS/SSL protocol configuration |
| `CredGuardAudit` | Credential Guard + VBS + HVCI |
| `AuditPolicyAudit` | Windows security audit policies |
| `AppLockerAudit` | AppLocker policy + rules |
| `DefenderExclusionAudit` | Defender exclusion paths/processes |
| `TokenPrivilegeAudit` | Current process privileges |
| `PasswordPolicy` | Local password policy + lockout settings |
| `TPMAudit` | TPM presence, version, readiness, and attestation |
| `SecureBootAudit` | UEFI Secure Boot status + boot mode |
| `InsecureServiceAudit` | Unquoted service paths + non-system LocalSystem services |
| `CertBindingAudit` | Read-only: report RDP/WinRM listener certificate bindings + expiry (JSON-aware) |
| `JEAList` | List the registered JEA (Just Enough Administration) constrained endpoints on this host |
| `SIEMSetup` | Configure SIEM log forwarding (WEF / Splunk / Winlogbeat); interactive, JSON-aware status |
| `SIEMStatus` | Show SIEM log-forwarder readiness (WEF / WinRM / agents / Arc) |
| `SmbEnforce` | Enforce SMB server signing + encryption (reversible) |
| `SmbSecurityCheck` | Read-only: report SMB server signing/encryption posture (JSON-aware) |

## Identity

| Action | What it does |
|---|---|
| `UserAudit` | Local account security hygiene |
| `LocalGroupAudit` | Local groups + membership |
| `LogonAudit` | Recent logons + failed attempts |
| `ServiceAccountAudit` | Services with custom accounts |
| `KerberosAudit` | Kerberos tickets + config |
| `ACLAudit` | Critical folder permissions |

## Network

| Action | What it does |
|---|---|
| `NetInfo` | Network adapter configuration |
| `NetMap` | Network dependency inventory |
| `DNSAudit` | DNS config + resolution tests |
| `DNSCacheAudit` | DNS client cache entries + stale/suspicious records |
| `NetworkAudit` | Adapter config + IP + routing |
| `NetworkProfileAudit` | Network profile (Domain/Private/Public) per adapter |
| `ListeningPorts` | TCP listening port inventory |
| `NetStatAudit` | Established TCP connections |
| `PortAudit` | Outbound connectivity tests |
| `ProxyAudit` | System/WinHTTP proxy config |
| `DHCPAudit` | DHCP client lease details |
| `VPNAudit` | VPN connections + RRAS status |
| `ARPTableAudit` | ARP neighbor cache |
| `NICTeamAudit` | SET/LBFO team health + member status |
| `TcpSettingsAudit` | TCP auto-tuning + chimney + congestion + RSS global |
| `SMBConnectionAudit` | Active SMB sessions + open files + shares |

## Firewall

| Action | What it does |
|---|---|
| `FirewallAudit` | Firewall profile + rule analysis |
| `FirewallLogAudit` | Firewall log analysis + drops |
| `FirewallRuleAudit` | Firewall rule summary + overly permissive rules |

## Storage

| Action | What it does |
|---|---|
| `StorageAudit` | Storage pools + virtual disks |
| `ShareAudit` | SMB + NTFS share permissions |
| `SMBAudit` | SMB protocol + share security |
| `SMBSessionAudit` | Active SMB sessions + open files |
| `BitLockerAudit` | BitLocker encryption status |
| `NTFSAudit` | NTFS volume health + features |
| `PageFileAudit` | Page file config + utilization |
| `ProfileAudit` | User profile size + staleness |
| `iSCSIAudit` | iSCSI sessions, targets, MPIO paths |
| `S2DAudit` | Storage Spaces Direct health + cache |
| `DedupAudit` | Dedup savings, job health, corruption |
| `MPIOPathAudit` | MPIO path health + load balance policy |
| `ShadowCopyAudit` | VSS shadow copy schedule + storage audit |
| `QoSPolicyAudit` | Network QoS policies + bandwidth reservations |
| `DiskLatencyAudit` | Physical disk latency + queue lengths |
| `StorageTimeoutAudit` | Disk timeout + iSCSI + MPIO retry settings |
| `StorageHealthScore` | Unified 0-100 storage health score |
| `VolumeLabelAudit` | Volume labels + unlabeled drive detection |
| `CSVSpaceAudit` | Cluster Shared Volume capacity + free space |

## Services

| Action | What it does |
|---|---|
| `ServiceAudit` | Key service status audit |
| `TaskAudit` | Scheduled task health check |
| `TaskHistoryAudit` | Scheduled task run history |
| `EventAudit` | Critical/error event log summary |
| `PrintAudit` | Printer inventory + queue status |
| `IISAudit` | IIS sites + app pools |
| `SSHAudit` | OpenSSH server config + keys |
| `WinRMAudit` | WinRM listeners + auth + trusted hosts + HTTPS |
| `ServiceRecoveryAudit` | Service recovery actions audit |
| `HandleLeakAudit` | Process handle/thread count anomalies |
| `PrintServerAudit` | Read-only: report print-spooler posture, queue depth, orphaned ports + unused drivers (JSON-aware) |

## Drivers and hardware

| Action | What it does |
|---|---|
| `DriverAudit` | Driver signing audit |
| `USBDeviceAudit` | USB devices + storage policy |
| `PowerAudit` | Power plan + sleep configuration |
| `NUMAAudit` | NUMA topology |
| `NICOffloadAudit` | NIC offload settings (RSS/VMQ/RDMA/RSC) |
| `NICErrorAudit` | Network adapter errors, resets, discards |

## Time and boot

| Action | What it does |
|---|---|
| `TimeAudit` | NTP sync + time drift detection |
| `TimeSkewAudit` | NTP sync accuracy + time source + skew detection |
| `BootAudit` | Firmware + secure boot + reboot status |
| `PendingRebootAudit` | Comprehensive reboot detection |
| `ScheduledRebootAudit` | Scheduled reboots + history |
| `RecoveryAudit` | Restore points + recovery options |
| `LocaleAudit` | Language + region + timezone |
| `NtpHardeningAudit` | Read-only: report W32Time clock-tamper posture (phase-correction limits, auth mode) (JSON-aware) |

## Patching

| Action | What it does |
|---|---|
| `PatchStatus` | Patch currency + pending reboot |
| `WindowsUpdateAudit` | List pending updates (no install) |
| `CertCheck` | Certificate expiry audit |
| `UpdatePolicyAudit` | Windows Update policy + WSUS config |
| `LicenseAudit` | Windows activation + licensing |
| `AntivirusAudit` | Windows Defender + AV status |

## Infrastructure

| Action | What it does |
|---|---|
| `HyperVAudit` | VM inventory + checkpoints + replication |
| `ClusterAudit` | Failover cluster nodes + resources |
| `ClusterQuorumAudit` | Cluster quorum config + witness health |
| `ClusterNetworkAudit` | Cluster network roles + partition events |
| `ClusterHealthScore` | Unified 0-100 cluster health score |
| `BackupAudit` | VSS writers + shadow copies + WSB |
| `GPOAudit` | Applied Group Policy inventory |
| `WMIAudit` | WMI repository health |
| `PowerShellAudit` | PS exec policy + logging + CLM |
| `RouteTableAudit` | Full routing table |
| `HealthDashboard` | All-in-one health summary for monitoring |
| `ServerScore` | Unified 0-100 server health + compliance score |
| `ClusterValidationReport` | Run a non-disruptive failover-cluster validation and archive the HTML report (JSON-aware) |

## System Center

| Action | What it does |
|---|---|
| `SCCMClientAudit` | SCCM/MECM client health + cache + policy |
| `SCOMAgentAudit` | SCOM agent status + management groups |
| `WACConnectivityAudit` | Windows Admin Center readiness check |
| `AzureADAudit` | Azure AD / Entra ID join + Intune enrollment |

## Hyper-V

| Action | What it does |
|---|---|
| `VMOvercommitAudit` | Hyper-V CPU/RAM/storage overcommit ratios |
| `ReplicaLagAudit` | Hyper-V Replica lag + missed cycles |
| `LiveMigrationAudit` | Hyper-V live migration config + failures |
| `VirtualSwitchAudit` | Hyper-V virtual switch + vNIC audit |
| `VMInventoryExport` | Full VM inventory with resources + state |
| `VMSnapshotAudit` | Checkpoint age, size, count per VM |
| `VMResourceWaste` | VMs with oversized RAM/CPU allocations |
| `VHDXEncryptionAudit` | Read-only: report whether each VM virtual disk sits on a BitLocker-protected volume |

## Persistence

| Action | What it does |
|---|---|
| `AutoStartAudit` | Registry Run keys + startup + services |
| `EventSubAudit` | WMI event subscriptions (persistence) |
| `ComObjectAudit` | Non-system COM object persistence |
| `SymlinkAudit` | Symlinks in system directories |
| `StartupScriptAudit` | GPO startup/shutdown scripts |
| `HostsFileAudit` | Hosts file entries + suspicious redirects |

## Domain

| Action | What it does |
|---|---|
| `SecureChannelAudit` | Domain secure channel health |
| `DomainTrustAudit` | AD trust relationships + secure channel |
| `GPResultAudit` | Applied Group Policy results (computer + user) |
| `ScheduledExport` | Automated export scheduling |
| `ValidateConfig` | Batch config file validation |
| `EnvAudit` | Environment variables + PATH analysis |
| `CrashAudit` | BSOD/crash dump history |
| `ProcessAudit` | Top CPU/memory + unsigned processes |
| `ADRecycleBin` | Show AD Recycle Bin status (JSON) or enable it interactively (irreversible) |
| `GPOBackup` | Back up all GPOs (+reports +manifest) to -Config <folder> (default: <TempPath>\GPOBackups) |
| `GPODrift` | Compare live GPOs against a baseline backup folder given in -Config <folder> |

## Fleet

| Action | What it does |
|---|---|
| `FleetScan` | Run any action across fleet via WinRM |
| `FleetReport` | Aggregate health reports from multiple servers |
| `Query` | Search fleet export archive |
| `RotateExports` | Prune old export files by retention count |
| `RDPAudit` | RDP config + active sessions |

## Cloud

| Action | What it does |
|---|---|
| `AzureArcEnroll` | Onboard this server to Azure Arc (service-principal auth; config from rackstack.config.json AzureArc) |
| `DefenderEndpointOnboard` | Onboard this server to Microsoft Defender for Endpoint (runs the onboarding .cmd from rackstack.config.json DefenderEndpoint) |

## Roles

| Action | What it does |
|---|---|
| `WSUSSetup` | Install + post-install + default-configure the WSUS update server (config from rackstack.config.json WSUS) |
| `ADCSSetup` | Install the AD CS role (the CA itself has to be set up in the menu) |
| `StorageMigrationSetup` | Install the Storage Migration Service orchestrator role (+proxy if StorageMigration.InstallProxy is set) |
| `NPSSetup` | Install the Network Policy Server (NPAS / RADIUS) role |
| `AlwaysOnVPNSetup` | Install the Remote Access role and configure RRAS as a VPN server |
| `WACSetup` | Install + configure the Windows Admin Center gateway (verified MSI, port, certificate) |
| `WACStatus` | Show Windows Admin Center gateway status (service, port, listening) |
| `RDSAudit` | Read-only: report RDS role state + licensing mode/servers (JSON-aware) |
| `DFSAudit` | Read-only: report DFS namespace/replication role state, namespaces + replication groups (JSON-aware) |

## RackStack

| Action | What it does |
|---|---|
| `SelfTest` | Tool self-diagnostic (modules, version, defaults, FileServer) |
| `CheckForUpdate` | Compare running version to latest GitHub release (exit 2 if newer) |
| `UpdateSelf` | In-place upgrade of the installed EXE (SHA256-verified, atomic swap) |
| `ScheduleUpdateCheck` | Register a weekly scheduled task that runs CheckForUpdate and writes JSON to disk |
| `History` | Show the last N CLI invocations (rolling log of 50 entries) |
| `Replay` | Re-run a prior invocation by index (1 = most recent; see History) |
| `Rollback` | Restore the previous version from the .old backup after UpdateSelf |
| `ExportLogs` | Bundle transcripts + session state + env snapshot into a support zip |
