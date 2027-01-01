# AD DS Promotion

RackStack includes an interactive wizard for promoting a Windows Server to a Domain Controller. Three promotion types are supported: creating a new forest, joining an existing domain as an additional DC, or deploying a Read-Only Domain Controller (RODC).

---

## Table of Contents

- [Prerequisites](#prerequisites)
- [Promotion Menu](#promotion-menu)
- [New Forest](#new-forest)
- [Additional Domain Controller](#additional-domain-controller)
- [Read-Only Domain Controller (RODC)](#read-only-domain-controller-rodc)
- [Functional Levels](#functional-levels)
- [AD DS Status Dashboard](#ad-ds-status-dashboard)
- [Batch Mode](#batch-mode)

---

## Prerequisites

Before any promotion type, RackStack validates four prerequisites:

- **Windows Server OS**: Must be running Windows Server. Client OS (Windows 10/11) cannot be a DC
- **Static IP Address**: IP must be manually configured. DHCP-assigned addresses are not suitable for DCs
- **DNS Configuration**: DNS servers must be configured. Required for AD DS name resolution
- **Not Already a DC**: Server must not already be a Domain Controller. Promotion cannot run on an existing DC

The wizard shows the result of each:

```
  ┌────────────────────────────────────────────────────────────────────────┐
  │  PREREQUISITE CHECK RESULTS                                            │
  ├────────────────────────────────────────────────────────────────────────┤
  │  [PASS]  Windows Server OS: Running Windows Server                     │
  │  [PASS]  Static IP Address: Static IP configured                       │
  │  [PASS]  DNS Configuration: DNS servers configured                     │
  │  [PASS]  Not Already a DC: Server is not a Domain Controller           │
  └────────────────────────────────────────────────────────────────────────┘

  All prerequisites passed.
```

If one fails, it asks `Continue despite prerequisite failures?`. Answer no and fix it first. The question is there for a check that couldn't run.

Right before the promotion, a second check looks at the time service and at the server's own name in DNS. For an existing domain it also looks for the domain's DNS records and tries LDAP (port 389) and Kerberos (port 88) on a domain controller. With warnings it asks again, for example `Continue despite 2 warning(s)?`.

---

## Promotion Menu

**Menu path:** System Configuration > `[3]` Promote to Domain Controller

```
  ┌────────────────────────────────────────────────────────────────────────┐
  │  PROMOTION OPTIONS                                                     │
  ├────────────────────────────────────────────────────────────────────────┤
  │  [1]  New Forest (First DC in new domain)                              │
  │  [2]  Additional Domain Controller (Join existing domain)              │
  │  [3]  Read-Only Domain Controller (RODC)                               │
  │  [4]  Check AD DS Status                                               │
  │  [5]  Replication Health Monitor                                       │
  │  [6]  Enable AD Recycle Bin                                            │
  └────────────────────────────────────────────────────────────────────────┘
```

The wizard installs the AD DS role if it's missing. The `DC` template (Tools & Utilities > `[8]` Install Server Role Template) also brings the DNS role and the tools for DNS and Group Policy.

---

## New Forest

Creates the first domain controller in a brand new Active Directory forest. Use this when setting up AD from scratch.

The server has to be in a workgroup. If it's in a domain, the wizard stops and points to Additional Domain Controller.

### Wizard Walkthrough

1. **Domain Name**
   - Enter the fully qualified domain name (e.g., `corp.contoso.com`)
   - It needs at least one dot. Each part starts and ends with a letter or a digit, hyphens only in between
   - Examples: `corp.contoso.com`, `ad.example.local`, `mycompany.net`
   - The NetBIOS name is the first part in capitals: `corp.contoso.com` becomes `CORP`. You can't choose another one, and if it has more than 15 characters, the wizard stops

2. **Functional Level**
   - One choice for the forest and the domain (see [Functional Levels](#functional-levels))
   - Default: WinThreshold (Server 2016)

3. **DSRM Password**
   - Directory Services Restore Mode password, for the day you have to repair or restore the directory
   - You type it twice, and it isn't shown
   - At least 14 characters, with at least 3 of these 4: lowercase, uppercase, digit, symbol
   - **Never stored** in configuration files

4. **Summary**
   - Domain name, NetBIOS name, both levels, and the folders for the database, the logs, and SYSVOL

5. **Execute**
   - Runs `Install-ADDSForest` with DNS installation
   - Reboot is required after successful promotion
   - Server becomes the first DC and all FSMO roles are assigned to it

---

## Additional Domain Controller

Adds this server as a domain controller to an existing Active Directory domain. Use this for redundancy, load distribution, or site-level DC placement.

### Wizard Walkthrough

1. **Domain Name**
   - Enter the FQDN of the existing domain to join (e.g., `corp.contoso.com`)
   - Same rules as for a new forest

2. **Domain Credentials**
   - Asks for the name and password of a domain administrator
   - Requires Domain Admin or equivalent permissions
   - Credentials are used for the promotion operation only

3. **Site Name**
   - AD site for the new DC. Press Enter for `Default-First-Site-Name`
   - Used for replication topology and client DC location

4. **DSRM Password**
   - Same rules as for a new forest

5. **Summary and Execute**
   - Runs `Install-ADDSDomainController` with DNS installation
   - Reboot required after promotion
   - Replication begins automatically from existing DCs

---

## Read-Only Domain Controller (RODC)

Deploys a Read-Only Domain Controller, typically for branch office or edge locations where physical security is limited. An RODC holds a read-only copy of the AD database and does not allow direct write operations.

### Wizard Walkthrough

1. **Domain Name**
   - FQDN of the existing domain

2. **Domain Credentials**
   - Domain Admin credentials required

3. **Site Name**
   - AD site for the RODC. Press Enter for `Default-First-Site-Name`

4. **Delegated Admin Account**
   - Optional: specify a user or group that can manage this RODC without being a Domain Admin
   - Useful for branch office IT staff

5. **DSRM Password**
   - Same rules as for a new forest

6. **Summary and Execute**
   - Runs `Install-ADDSDomainController` with `-ReadOnlyReplica:$true`
   - Reboot required
   - Password caching policies can be configured after promotion

---

## Functional Levels

Both forest and domain functional levels control which AD DS features are available and set the minimum Windows Server version for domain controllers.

- `WinThreshold`: Server 2016, the default. 2019 and 2022 have no level of their own, so this is the highest one for them, too
- `Win2025`: Server 2025, and only on a server that runs it
- `Win2012R2`: Server 2012 R2, but not on Server 2025

> **Important:** The functional level cannot be lowered after promotion. All DCs in the domain must run a Windows Server version at or above the functional level.

---

## AD DS Status Dashboard

**Menu path:** System Configuration > `[3]` Promote to Domain Controller > `[4]` Check AD DS Status

The dashboard displays four sections when the server is a domain controller:

### AD DS Role Status
- AD-Domain-Services feature installation status
- Whether the server is currently a Domain Controller

### Forest and Domain Information
- Forest name and functional level
- Domain name and functional level
- Number of domain controllers in the domain
- DC names

### FSMO Roles
Shows which DC holds each Flexible Single Master Operation role:

- Schema Master (forest-wide): Controls AD schema modifications
- Domain Naming Master (forest-wide): Controls adding/removing domains
- PDC Emulator (domain-wide): Time sync source, password changes, GPO
- RID Master (domain-wide): Allocates RID pools for new objects
- Infrastructure Master (domain-wide): Cross-domain object reference updates

### Replication Status
- Replication partners
- Last successful replication timestamp
- Last replication result (success or error code)

---

## Batch Mode

Use the following keys in your batch config to automate DC promotion. This runs as **step 15** in the batch sequence, after role template installation (step 14).

- `PromoteToDC` (bool, default `false`): Promote the server to a Domain Controller
- `DCPromoType` (string, default `"NewForest"`): Promotion type: `"NewForest"`, `"AdditionalDC"`, or `"RODC"`
- `ForestName` (string, default `null`): Domain FQDN (e.g., `"corp.contoso.com"`). Used with `NewForest`; other types use `DomainName`
- `ForestMode` (string, default `"WinThreshold"`): Forest functional level (New Forest only)
- `DomainMode` (string, default `"WinThreshold"`): Domain functional level (New Forest only)

> **Note:** Batch mode asks for the DSRM password and, except for a new forest, for a domain administrator. Neither can stand in the file. With `-Silent` in a scheduled task, where nobody can type, this step fails instead of waiting.

### Example: New Forest

```json
{
    "ConfigType": "HOST",
    "ServerRoleTemplate": "DC",
    "PromoteToDC": true,
    "DCPromoType": "NewForest",
    "ForestName": "corp.contoso.com",
    "ForestMode": "WinThreshold",
    "DomainMode": "WinThreshold"
}
```

### Example: Additional DC

```json
{
    "ConfigType": "HOST",
    "ServerRoleTemplate": "DC",
    "PromoteToDC": true,
    "DCPromoType": "AdditionalDC",
    "DomainName": "corp.contoso.com"
}
```

### Example: RODC

```json
{
    "ConfigType": "HOST",
    "PromoteToDC": true,
    "DCPromoType": "RODC",
    "DomainName": "corp.contoso.com"
}
```

### Batch Promotion Behavior

- **NewForest:** Runs `Install-ADDSForest` with the specified forest/domain modes and DNS
- **AdditionalDC:** Runs `Install-ADDSDomainController` for the domain in `ForestName`, or else in `DomainName`
- **RODC:** Runs `Install-ADDSDomainController` with `-ReadOnlyReplica:$true`

All variants:
- Install DNS automatically (`-InstallDns:$true`)
- Suppress the automatic reboot (`-NoRebootOnCompletion:$true`), since RackStack manages reboots via `AutoReboot`
- Set the `RebootNeeded` flag for the post-configuration reboot
- Ask for the DSRM password
- Ask for a domain administrator (AdditionalDC and RODC)

---

See also: [Server Role Templates](Server-Role-Templates.md) | [Configuration Guide](Configuration.md) | [Batch Mode](Batch-Mode.md) | [Troubleshooting](Troubleshooting.md)
