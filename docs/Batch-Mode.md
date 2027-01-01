# Batch Mode

Batch mode sets up a server from a JSON file. Put a `batch_config.json` next to the program or the script, and RackStack finds it when it starts. It asks once before it begins, and then only for passwords.

Use it to set up several servers the same way.

---

## How It Works

1. Create a `batch_config.json` file (generate a template or export from a live server)
2. Edit the file with your target server's settings
3. Place it in the same folder as `RackStack.exe` or the `.ps1` script
4. Run RackStack as Administrator. It finds the file, checks it, and asks `Proceed with batch configuration?`
5. Afterwards, delete or rename the file to get the menus back

To start without that question, name the file on the command line:

```powershell
RackStack.exe -Action Batch -Config "C:\Configs\server01.json" -Silent
```

RackStack validates the config before executing. If there are errors (invalid IPs, out-of-range values, missing required fields), batch mode aborts with a clear error list. Warnings (e.g., missing hostname) are displayed but don't block execution.

---

## Generating a Batch Config

In the main menu, choose **[6] Generate Batch Config Template**. There are three options:

| Option | Description |
|--------|-------------|
| **Generate Blank Template** | Creates a template with example values and help text for every field |
| **Generate from Current Server State** | Scans the running server and pre-fills all values from its live configuration |
| **Generate from Scenario Template** | Starts from a Hyper-V host, a cluster node, a domain controller, or a file server |

The second one is useful for cloning: set up one server in the menus, generate its file, and change only the hostname and the IP address for each further server.

They save to `%USERPROFILE%\Desktop\batch_config.json` by default, with an option to specify a custom path.

---

## ConfigType: HOST vs VM

The `ConfigType` field controls which steps are executed:

- `VM`: for virtual machines. Sets IP, gateway, and DNS on the adapter you name. Runs steps 1 to 16 and 23 to 26.
- `HOST`: for Hyper-V hosts. Leaves the network alone unless you name an adapter in `AdapterName`. That one has to exist already, so build the SET switch in the menu first. Runs all 26 steps.

Set `ConfigType` to `HOST` when configuring a bare-metal Hyper-V server. Steps 17-22 only run in HOST mode.

---

## Running it again, and undoing it

You can run the same file again. Nearly every step looks at the server first and skips what's already done. Only `InstallUpdates`, `ConfigureSharedStorage`, and `ConfigureMPIO` run every time. The last line counts what was changed, skipped, and failed.

If a step fails, RackStack asks whether to undo what it has changed so far. It can do that for eleven steps: hostname, IP, time zone, RDP, WinRM, firewall, power plan, local admin, virtual switch, virtual NICs, and Defender exclusions. Roles, the domain join, a promotion, updates, and storage stay. With `-Silent` it doesn't ask and leaves everything as it is.

If something was changed, it saves a baseline at the end, so you can see later what's different since then (see [Drift Detection](https://github.com/TheAbider/RackStack/wiki/Drift-Detection)).

---

## All 26 Batch Steps

Batch mode processes steps sequentially. Set a value to `null` or `false` to skip that step.

1. `Hostname`: Rename the computer (requires reboot)
2. `IPAddress`, `Gateway`, `SubnetCIDR`, `DNS1`, `DNS2`: Configure static IP, gateway, and DNS on the adapter
3. `Timezone`: Set the system timezone
4. `EnableRDP`: Enable Remote Desktop and firewall rule
5. `EnableWinRM`: Enable PowerShell Remoting with Kerberos auth
6. `ConfigureFirewall`: Set firewall profiles (Domain=Off, Private=Off, Public=On)
7. `SetPowerPlan`: Set the active power plan
8. `InstallHyperV`: Install Hyper-V role and management tools
9. `InstallMPIO`: Install Multipath I/O feature
10. `InstallFailoverClustering`: Install Failover Clustering role and tools
11. `CreateLocalAdmin`: Create a local admin account (asks for the password)
12. `DisableBuiltInAdmin`: Disable the built-in Administrator account
13. `DomainName`: Join an Active Directory domain (asks for an account)
14. `ServerRoleTemplate`: Install a server role template (see [Server Role Templates](Server-Role-Templates.md))
15. `PromoteToDC`: Promote to Domain Controller (see [AD DS Promotion](AD-DS-Promotion.md))
16. `InstallUpdates`: Install Windows Updates (can take 10-60+ minutes)
17. `InitializeHostStorage`: Create VM storage directories and set Hyper-V default paths (HOST only)
18. `CreateVirtualSwitch`: Create a virtual switch: SET, External, Internal, or Private (HOST only)
19. `CustomVNICs`: Create custom virtual NICs on the External/SET switch (HOST only)
20. `ConfigureSharedStorage`: Configure the storage backend: iSCSI NICs, FC scan, S2D, SMB3, or NVMe (HOST only)
21. `ConfigureMPIO`: Configure MPIO multipath for iSCSI or FC backends (HOST only)
22. `ConfigureDefenderExclusions`: Add Defender exclusions for Hyper-V paths (HOST only)
23. `InstallAgent`: Install the agent from `AgentInstaller` for the site in the server's name (see [Agent Management](https://github.com/TheAbider/RackStack/wiki/Agent-Management#batch-mode))
24. `ValidateCluster`: Check the cluster the server is in: nodes, quorum, CSVs, and networks
25. `Win11Cleanup`: Windows 11 and Server 2025: classic right-click menu, taskbar on the left, no widgets or Copilot
26. `OSTheme`: `"Dark"` or `"Light"`

---

## JSON Template Structure

Every field has a corresponding `_Help` field that explains its purpose. Help fields (any key starting with `_`) are ignored by the script.

```json
{
    "_README": "RackStack - Batch Config Template v1.1.0",
    "_INSTRUCTIONS": ["..."],

    "ConfigType": "VM",
    "_ConfigType_Help": "'VM' for virtual machines, 'HOST' for Hyper-V hosts.",

    "Hostname": "123456-FS1",
    "AdapterName": "Ethernet",
    "IPAddress": "10.0.1.100",
    "SubnetCIDR": 24,
    "Gateway": "10.0.1.1",
    "DNS1": "8.8.8.8",
    "DNS2": "8.8.4.4",
    "DomainName": "corp.acme.com",
    "Timezone": "Pacific Standard Time",
    "EnableRDP": true,
    "EnableWinRM": true,
    "ConfigureFirewall": true,
    "SetPowerPlan": "High Performance",
    "InstallHyperV": false,
    "InstallMPIO": false,
    "InstallFailoverClustering": false,
    "CreateLocalAdmin": false,
    "LocalAdminName": "localadmin",
    "DisableBuiltInAdmin": false,
    "ServerRoleTemplate": null,
    "PromoteToDC": false,
    "DCPromoType": "NewForest",
    "ForestName": null,
    "ForestMode": "WinThreshold",
    "DomainMode": "WinThreshold",
    "InstallUpdates": false,
    "AutoReboot": true
}
```

### HOST-Specific Fields

These fields are only processed when `ConfigType` is `HOST`:

```json
{
    "InitializeHostStorage": false,
    "HostStorageDrive": null,
    "CreateSETSwitch": false,
    "SETSwitchName": "LAN-SET",
    "SETManagementName": "Management",
    "SETAdapterMode": "auto",
    "CustomVNICs": [
        {"Name": "Backup"},
        {"Name": "Cluster", "VLAN": 100},
        {"Name": "Live Migration", "VLAN": 200}
    ],
    "StorageBackendType": "iSCSI",
    "ConfigureSharedStorage": false,
    "ConfigureiSCSI": false,
    "iSCSIHostNumber": null,
    "SMB3SharePath": null,
    "ConfigureMPIO": false,
    "ConfigureDefenderExclusions": false
}
```

---

## Field Reference

### Common Fields

- `ConfigType` (string, default `"VM"`): `"VM"` or `"HOST"`
- `Hostname` (string, default null): NetBIOS name, max 15 characters
- `AdapterName` (string, default `"Ethernet"`): Network adapter name. VMs: `"Ethernet"`. Hosts: `"vEthernet (Management)"`
- `IPAddress` (string, default null): Static IPv4 address. Both `IPAddress` and `Gateway` are required together
- `SubnetCIDR` (int, default `24`): Subnet prefix length (1-32)
- `Gateway` (string, default null): Default gateway IPv4 address
- `DNS1` / `DNS2` (string, default null): Primary and secondary DNS servers
- `DomainName` (string, default null): AD domain to join. Asks for an account that may do that
- `Timezone` (string, default null): Timezone ID (e.g., `"Pacific Standard Time"`, `"Eastern Standard Time"`)
- `EnableRDP` (bool, default false): Enable Remote Desktop
- `EnableWinRM` (bool, default false): Enable PowerShell Remoting
- `ConfigureFirewall` (bool, default false): Set recommended firewall profiles
- `SetPowerPlan` (string, default null): `"High Performance"`, `"Balanced"`, or `"Power Saver"`
- `InstallHyperV` (bool, default false): Install Hyper-V role (requires reboot)
- `InstallMPIO` (bool, default false): Install Multipath I/O (requires reboot)
- `InstallFailoverClustering` (bool, default false): Install Failover Clustering (requires reboot)
- `CreateLocalAdmin` (bool, default false): Create a local admin account. Asks for the password, or see the next two with `-Silent`
- `LocalAdminName` (string, from defaults): Username for the local admin account
- `LocalAdminPasswordEnv` (string, default null): With `-Silent`: name of the environment variable with that password. Without this key, it's `RACKSTACK_LOCAL_ADMIN_PWD`
- `LocalAdminPassword` (string, default null): With `-Silent`: the password itself. Everybody who can read the file can read it, so better use the variable
- `DisableBuiltInAdmin` (bool, default false): Disable the built-in Administrator account
- `ServerRoleTemplate` (string/null, default null): Role template key: `DC`, `FS`, `WEB`, `DHCP`, `DNS`, `PRINT`, `WSUS`, `NPS`, `HV`, `RDS`, or custom. `null` to skip
- `PromoteToDC` (bool, default false): Promote to Domain Controller after domain join
- `DCPromoType` (string, default `"NewForest"`): `"NewForest"`, `"AdditionalDC"`, or `"RODC"`
- `ForestName` (string/null, default null): Domain FQDN for New Forest (e.g., `"corp.contoso.com"`)
- `ForestMode` (string, default `"WinThreshold"`): Forest functional level (New Forest only). See [AD DS Promotion](AD-DS-Promotion.md)
- `DomainMode` (string, default `"WinThreshold"`): Domain functional level (New Forest only)
- `InstallUpdates` (bool, default false): Install Windows Updates (10-60+ minutes)
- `AutoReboot` (bool, default true): Restart when a change needs it, after 5 seconds

### HOST-Only Fields

- `InitializeHostStorage` (bool, default false): Create VM directories and set Hyper-V default paths
- `HostStorageDrive` (string/null, default null): Drive letter (e.g., `"D"`). `null` = auto-select first non-C fixed NTFS drive
- `CreateVirtualSwitch` (bool, default false): Create a virtual switch (replaces `CreateSETSwitch`)
- `VirtualSwitchType` (string, default `"SET"`): `"SET"`, `"External"`, `"Internal"`, or `"Private"`
- `VirtualSwitchName` (string, default `"LAN-SET"`): Name for the virtual switch
- `VirtualSwitchAdapter` (string/null, default null): Physical adapter name. `null` = auto-detect
- `SETManagementName` (string, default `"Management"`): Name for the management vNIC (SET/External)
- `SETAdapterMode` (string, default `"auto"`): `"auto"` detects internet adapters, `"manual"` prompts (SET only)
- `CreateSETSwitch` (bool, default false): Deprecated: alias for `CreateVirtualSwitch` + `VirtualSwitchType: "SET"`
- `CustomVNICs` (array, default `[]`): Virtual NICs to create on External/SET. Each needs `Name` (required) and optional `VLAN` (1-4094)
- `StorageBackendType` (string, default `"iSCSI"`): Storage backend: `"iSCSI"`, `"FC"`, `"S2D"`, `"SMB3"`, `"NVMeoF"`, or `"Local"`
- `ConfigureSharedStorage` (bool, default false): Configure the storage backend (iSCSI NICs, FC scan, S2D enable, SMB test, NVMe scan)
- `ConfigureiSCSI` (bool, default false): Configure iSCSI NICs (deprecated: use `ConfigureSharedStorage` with `StorageBackendType: "iSCSI"`)
- `iSCSIHostNumber` (int/null, default null): Host number (1-24) for IP calculation. `null` = auto-detect from hostname
- `SMB3SharePath` (string/null, default null): UNC path to SMB3 share (e.g., `"\\\\server\\share"`). Only used with `StorageBackendType: "SMB3"`
- `ConfigureMPIO` (bool, default false): Configure MPIO multipath for iSCSI or FC backends
- `ConfigureDefenderExclusions` (bool, default false): Add Defender exclusions for Hyper-V and VM storage paths
- `InstallAgent` (bool, default false): Install the agent from `AgentInstaller`. See [Agent Management](https://github.com/TheAbider/RackStack/wiki/Agent-Management#batch-mode)
- `InstallAgents` (array/null, default null): A list of names instead, for example `["MyRMM", "MyBackup"]`. Those in `AdditionalAgents` are only checked
- `ValidateCluster` (bool, default false): Check the cluster the server is in (nodes, quorum, CSVs, networks). What's wrong is listed, but it doesn't count as a failed step

---

## Trying It Without Changing Anything

There are two dry runs:

- **For this file:** With `"DryRun": true` in `rackstack.config.json`, batch mode goes through all steps and only shows what it would change.
- **In the menus:** `[D]` in the main menu turns dry-run mode on. What you set up from then on goes into a queue instead of being done. `[Q]` shows the queue. There you can apply all of it, go through it step by step, or discard it. If a step fails, RackStack undoes the ones before it, as far as that's possible.

About 70 kinds of changes can be queued. For everything else, RackStack says so and changes nothing. The queue is gone when you leave RackStack.

---

## Validation and Error Handling

Before executing any steps, batch mode runs a full validation pass:

**Errors (block execution):**
- Invalid `ConfigType` (must be `VM` or `HOST`)
- Invalid hostname format (must be 1-15 alphanumeric characters, hyphens allowed)
- Invalid IPv4 addresses in `IPAddress`, `Gateway`, `DNS1`, `DNS2`
- `SubnetCIDR` out of range (must be 1-32)
- `IPAddress` set without `Gateway` (or vice versa)
- Boolean fields with non-boolean values
- Invalid `SetPowerPlan` value
- Invalid `SETAdapterMode` (must be `auto` or `manual`)
- `iSCSIHostNumber` out of range (must be 1-24 or null)
- `HostStorageDrive` is `C` or not a single letter
- Invalid `StorageBackendType` (must be one of: iSCSI, FC, S2D, SMB3, NVMeoF, Local)
- Invalid `DCPromoType` (must be NewForest, AdditionalDC, or RODC)
- `ForestName` missing when `PromoteToDC` is `true` and `DCPromoType` is `NewForest`
- `AdapterName` names an adapter that isn't there
- Two entries of `CustomVNICs` have the same name

**Warnings (display but continue):**
- Hostname not set (server keeps its current name)
- HOST mode without `InstallHyperV`
- `DisableBuiltInAdmin` without `CreateLocalAdmin`
- HOST mode with IP config but no `AdapterName`
- `CreateSETSwitch` without `InstallHyperV`
- Invalid `ServerRoleTemplate` key (template not found in built-in or custom)
- `PromoteToDC` without `ServerRoleTemplate: "DC"` (AD DS features may not be installed)
- `PromoteToDC` with `DomainName` and `DCPromoType: NewForest`: one joins a domain, the other makes a new one
- `InitializeHostStorage` without Hyper-V installed

---

## Example: Full VM Config

```json
{
    "ConfigType": "VM",
    "Hostname": "123456-FS1",
    "AdapterName": "Ethernet",
    "IPAddress": "10.0.1.100",
    "SubnetCIDR": 24,
    "Gateway": "10.0.1.1",
    "DNS1": "10.0.1.10",
    "DNS2": "10.0.1.11",
    "DomainName": "corp.acme.com",
    "Timezone": "Eastern Standard Time",
    "EnableRDP": true,
    "EnableWinRM": true,
    "ConfigureFirewall": true,
    "SetPowerPlan": "High Performance",
    "InstallHyperV": false,
    "InstallMPIO": false,
    "InstallFailoverClustering": false,
    "CreateLocalAdmin": true,
    "LocalAdminName": "localadmin",
    "DisableBuiltInAdmin": false,
    "InstallUpdates": true,
    "AutoReboot": true
}
```

## Example: Full HOST Config

```json
{
    "ConfigType": "HOST",
    "Hostname": "123456-HV1",
    "AdapterName": "vEthernet (Management)",
    "IPAddress": "10.0.1.50",
    "SubnetCIDR": 24,
    "Gateway": "10.0.1.1",
    "DNS1": "10.0.1.10",
    "DNS2": "10.0.1.11",
    "DomainName": "corp.acme.com",
    "Timezone": "Eastern Standard Time",
    "EnableRDP": true,
    "EnableWinRM": true,
    "ConfigureFirewall": true,
    "SetPowerPlan": "High Performance",
    "InstallHyperV": true,
    "InstallMPIO": true,
    "InstallFailoverClustering": true,
    "CreateLocalAdmin": true,
    "LocalAdminName": "localadmin",
    "DisableBuiltInAdmin": false,
    "ServerRoleTemplate": "HV",
    "PromoteToDC": false,
    "InstallUpdates": false,
    "AutoReboot": true,
    "InitializeHostStorage": true,
    "HostStorageDrive": "D",
    "CreateSETSwitch": true,
    "SETSwitchName": "LAN-SET",
    "SETManagementName": "Management",
    "SETAdapterMode": "auto",
    "CustomVNICs": [
        {"Name": "Cluster", "VLAN": 100},
        {"Name": "Live Migration", "VLAN": 200}
    ],
    "StorageBackendType": "iSCSI",
    "ConfigureSharedStorage": true,
    "iSCSIHostNumber": null,
    "ConfigureMPIO": true,
    "ConfigureDefenderExclusions": true,
    "InstallAgent": true,
    "ValidateCluster": false
}
```

---

## Tips

- **Clone servers fast:** Configure one server interactively, use "Generate from Current State" to export, then change only `Hostname` and `IPAddress` for each clone.
- **Skip with null:** Set any value to `null` to skip that step entirely.
- **Order matters:** Steps run in order, 1 to 26. Domain join (step 13) runs before role templates and DC promotion (steps 14-15) so the server is domain-joined first. Updates (step 16) run after role installation. Agents, the cluster check, and the interface settings (steps 23-26) come last.
- **Passwords:** `CreateLocalAdmin`, `DomainName`, and `PromoteToDC` ask for one. With `-Silent`, the first takes it from the file or the environment. The other two still ask, and in a scheduled task, where nobody can answer, they fail instead of waiting.
- **Restart:** When `AutoReboot` is `true` and a change needs it, the server restarts after 5 seconds. Ctrl+C stops that.
- **Transcript logging:** Batch mode creates a transcript log in the configured temp directory for audit purposes.

---

See also: [Configuration Guide](Configuration.md) | [Storage Manager](Storage-Manager.md) | [Storage Backends](Storage-Backends.md) | [Server Role Templates](Server-Role-Templates.md) | [AD DS Promotion](AD-DS-Promotion.md)
