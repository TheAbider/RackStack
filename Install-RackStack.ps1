<#
.SYNOPSIS
    Downloads and runs RackStack, or installs it as a Windows program.

.DESCRIPTION
    Three modes:

    1. Download + run (default): get the latest release from GitHub, compare its
       SHA-256 with the one in the release notes, and run RackStack with the given
       options. It stays in C:\ProgramData\RackStack, and the next run uses it again.

    2. -Install: download + verify, then copy to C:\Program Files\RackStack,
       add to the system PATH, create a Start Menu shortcut, and register the
       tool under Programs and Features so Windows Settings > Apps lists it
       with a working Uninstall button. After -Install, `RackStack` works from
       any admin terminal.

    3. -Uninstall: reverse the install (remove Program Files dir, strip PATH
       entry, remove Start Menu shortcut, unregister). No network needed.

    Designed for remote deployment via Ansible, RMM tools, PDQ, or any tool
    that can execute PowerShell.

    The file starts with a byte order mark, like every script here. "irm" passes it on and
    "iex" stops at it, so the lines below take it off.

    One-liner usage (run as Administrator):
        iex ((irm https://raw.githubusercontent.com/TheAbider/RackStack/master/Install-RackStack.ps1) -replace '^\uFEFF')

    Install as a Windows program:
        & ([scriptblock]::Create((irm https://raw.githubusercontent.com/TheAbider/RackStack/master/Install-RackStack.ps1) -replace '^\uFEFF')) -Install

    Uninstall later:
        & ([scriptblock]::Create((irm https://raw.githubusercontent.com/TheAbider/RackStack/master/Install-RackStack.ps1) -replace '^\uFEFF')) -Uninstall

.PARAMETER Action
    CLI action to run after download (ignored with -Install / -Uninstall).

.PARAMETER Tier
    Profile tier: Light, Standard, Aggressive (default: Standard)

.PARAMETER Silent
    Auto-confirm all prompts

.PARAMETER InstallPath
    Folder for RackStack. Left out, it's C:\ProgramData\RackStack\program, which only
    administrators can open. RackStack runs with full rights and takes its settings from the
    folder it's in, so if you choose another one, take one that nobody else can write to.
    With -Install, it's always C:\Program Files\RackStack.

.PARAMETER NoRun
    Download only, do not execute

.PARAMETER Install
    Install as a Windows program (Program Files + PATH + Start Menu + Programs and Features).

.PARAMETER Uninstall
    Reverse a prior -Install. No download / network needed.

.NOTES
    Requires: PowerShell 5.1+, Administrator privileges, Internet access
#>

param(
    [ValidateSet('Cleanup', 'Debloat', 'HealthCheck', 'Batch', 'QuickScan', 'Inventory', 'DriftCheck', 'Snapshot', 'Compliance', 'Harden', 'Remediate', 'Aggregate', 'Compare', 'Export', 'Trend', 'CertCheck', 'ReportHTML', 'ListeningPorts', 'SoftwareList', 'Uptime', 'ServiceAudit', 'EventAudit', 'NetInfo', 'ScheduledExport', 'ValidateConfig', 'Watch', 'Query', 'Diff', 'Baseline', 'Alert', 'FleetScan', 'PatchStatus', 'UserAudit', 'FirewallAudit', 'TaskAudit', 'DiskAudit', 'TLSAudit', 'SMBAudit', 'DriverAudit', 'TimeAudit', 'BootAudit', 'GPOAudit', 'MemoryAudit', 'ProcessAudit', 'BackupAudit', 'ShareAudit', 'DNSAudit', 'PowerAudit', 'RegistryAudit', 'ProfileAudit', 'HyperVAudit', 'NetworkAudit', 'StorageAudit', 'FeatureAudit', 'AutoStartAudit', 'BIOSAudit', 'ClusterAudit', 'AuditPolicyAudit', 'EnvAudit', 'CrashAudit', 'LocalGroupAudit', 'WMIAudit', 'TempAudit', 'UpdatePolicyAudit', 'IISAudit', 'SSHAudit', 'BitLockerAudit', 'PrintAudit', 'CredGuardAudit', 'PortAudit', 'AntivirusAudit', 'DotNetAudit', 'RDPAudit', 'VPNAudit', 'HostsFileAudit', 'NetStatAudit', 'LicenseAudit', 'USBDeviceAudit', 'AppLockerAudit', 'EventSubAudit', 'HotfixAudit', 'SysInfoAudit', 'LogonAudit', 'ACLAudit', 'RecoveryAudit', 'ServiceAccountAudit', 'ProxyAudit', 'PendingRebootAudit', 'PageFileAudit', 'CPUAudit', 'DefenderExclusionAudit', 'KerberosAudit', 'DHCPAudit', 'NUMAAudit', 'SymlinkAudit', 'StartupScriptAudit', 'SecureChannelAudit', 'ComObjectAudit', 'FirewallLogAudit', 'ScheduledRebootAudit', 'PowerShellAudit', 'RouteTableAudit', 'TokenPrivilegeAudit', 'WindowsCapabilityAudit', 'ARPTableAudit', 'LocaleAudit', 'TaskHistoryAudit', 'NTFSAudit', 'Win11Cleanup', 'DarkMode', 'LightMode', 'iSCSIAudit', 'NICTeamAudit', 'SMBSessionAudit', 'WindowsUpdateAudit', 'ClusterQuorumAudit', 'S2DAudit', 'VirtualSwitchAudit', 'MPIOPathAudit', 'ServiceRecoveryAudit', 'VMOvercommitAudit', 'DedupAudit', 'ClusterNetworkAudit', 'ReplicaLagAudit', 'HandleLeakAudit', 'ShadowCopyAudit', 'QoSPolicyAudit', 'LiveMigrationAudit', 'DomainTrustAudit', 'DiskLatencyAudit', 'NICOffloadAudit', 'StorageTimeoutAudit', 'EventLogCapacityAudit', 'TcpSettingsAudit', 'WinRMAudit', 'ClusterHealthScore', 'VMInventoryExport', 'VMSnapshotAudit', 'StorageHealthScore', 'CSVSpaceAudit', 'SMBConnectionAudit', 'VolumeLabelAudit', 'NICErrorAudit', 'VMResourceWaste', 'HealthDashboard', 'SCCMClientAudit', 'SCOMAgentAudit', 'WACConnectivityAudit', 'AzureADAudit', 'ServerScore', 'FleetReport', 'PasswordPolicy', 'FirewallRuleAudit', 'GPResultAudit', 'DNSCacheAudit', 'TPMAudit', 'SecureBootAudit', 'TimeSkewAudit', 'NetworkProfileAudit', 'InsecureServiceAudit', 'SelfTest', 'CheckForUpdate', 'ExportLogs', 'UpdateSelf', 'Rollback', 'ScheduleUpdateCheck', 'Dashboard', 'History', 'Replay', 'AzureArcEnroll', 'DefenderEndpointOnboard', 'WSUSSetup', 'ADCSSetup', 'StorageMigrationSetup', 'GPOBackup', 'GPODrift', 'JEAList', 'NPSSetup', 'AlwaysOnVPNSetup', 'CISScan', 'SIEMSetup', 'SIEMStatus', 'WACSetup', 'WACStatus', 'VHDXEncryptionAudit', 'ADRecycleBin', 'ClusterValidationReport', 'SmbEnforce', 'SmbSecurityCheck', 'PrintServerAudit', 'NtpHardeningAudit', 'CertBindingAudit', 'DFSAudit', 'RDSAudit', 'SLAReport', 'Validate', 'Readiness', 'BaselineDiff', 'RotateExports', 'NetMap', 'PolicyCheck')]
    [string]$Action = 'QuickScan',

    [ValidateSet('Light', 'Standard', 'Aggressive', 'Register', 'Unregister', 'Status', 'Save', 'Watch', 'Diff', 'Test')]
    [string]$Tier = 'Standard',

    [switch]$Silent,

    [ValidateSet('Console', 'JSON')]
    [string]$OutputFormat = 'Console',

    [switch]$Version,

    [switch]$ListActions,

    [switch]$Quiet,

    [string]$InstallPath,

    [switch]$NoRun,

    # Install as a proper Windows program: copy EXE to Program Files, add to PATH,
    # create Start Menu shortcut, register under Programs and Features. After -Install,
    # you can type `RackStack` in any admin terminal and Windows Settings > Apps will
    # list it with a working Uninstall button.
    [switch]$Install,

    # Reverse -Install: remove EXE from Program Files, strip PATH entry, remove Start
    # Menu shortcut, unregister from Programs and Features. Safe to run repeatedly.
    [switch]$Uninstall,

    # Bring back the version from before the last update. Works even if the installed
    # RackStack is too broken to run its own -Action Rollback.
    [switch]$Rollback,

    # Bypass the SHA256 integrity gate. Without this switch the installer refuses to
    # run RackStack unless the release notes have a hash AND the download matches it.
    # Only set this when you knowingly accept the network-path risk.
    [switch]$AllowUnverified
)

$oldPreference = $ErrorActionPreference
$ErrorActionPreference = 'Stop'

# A file, or powershell.exe -Command "...", ends with an exit code. Pasted into a window,
# "exit" would close that window and everything it shows. So there the script only returns.
$startedWith = [Environment]::GetCommandLineArgs()
$inWindow = -not $PSCommandPath -and ($startedWith -match '^[-/]noe' -or -not ($startedWith -match '^[-/](c|co|com\w*|cwa|f|fi\w*|e|ec|en\w*)$'))
$installerMutex = $null
function Stop-Installer {
    param([int]$Code)
    if (-not $inWindow) { exit $Code }
    if ($installerMutex) { $installerMutex.Dispose() }      # or the next window would have to wait for this one
    Set-Variable -Name ErrorActionPreference -Value $oldPreference -Scope 1
}

# Enforce TLS 1.2
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12

Write-Host ""
Write-Host "  RackStack Bootstrap Installer" -ForegroundColor Cyan
Write-Host "  =============================" -ForegroundColor Cyan
Write-Host ""

# Check for admin
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) {
    Write-Host "  ERROR: This script requires Administrator privileges." -ForegroundColor Red
    Write-Host "  Run PowerShell as Administrator and try again." -ForegroundColor Yellow
    Stop-Installer 1; return
}

# One installer at a time. Two of them would rename each other's files, and then nobody
# knows any more which one is the old version.
$installerMutexAcquired = $false
try {
    $installerMutex = New-Object System.Threading.Mutex($false, 'Global\TheAbider.RackStack.Installer')
    $installerMutexAcquired = $installerMutex.WaitOne([TimeSpan]::FromSeconds(2))
} catch {
    # If the mutex itself can't be created (e.g., unusual ACL), continue without
    # the guard rather than blocking install entirely. The user is still admin.
    $installerMutex = $null
}
if ($null -ne $installerMutex -and -not $installerMutexAcquired) {
    Write-Host "  ERROR: Another RackStack installer instance is already running." -ForegroundColor Red
    Write-Host "  Wait for it to finish before starting another -Install / -Update / -Uninstall." -ForegroundColor Yellow
    Stop-Installer 1; return
}

# Shared paths for -Install / -Uninstall modes
$programDir       = Join-Path $env:ProgramFiles 'RackStack'
$programExe       = Join-Path $programDir 'RackStack.exe'
$startMenuDir     = Join-Path $env:ProgramData 'Microsoft\Windows\Start Menu\Programs'
$startMenuLnk     = Join-Path $startMenuDir 'RackStack.lnk'
$uninstallRegKey  = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\RackStack'

# What the next functions need. They are the ones from Modules/35-Utilities.ps1, word for word:
# this script has to work alone. Tests/Run-Tests.ps1 compares them.
$script:ToolName = 'RackStack'
function Write-OutputColor { param($message, $color) Write-Host $message -ForegroundColor $(if ($color -eq 'Error') { 'Red' } else { 'Yellow' }) }

# Returns %ProgramData%\<ToolName>\<SubDir>, a folder only Administrators and SYSTEM can open,
# or $null if it can't be made safe. Callers treat $null as "stop".
#
# Every signed-in user may create folders in %ProgramData%. Whoever creates one owns it, and an
# owner can give themselves any right again later. So every level is looked at on every call:
#   - A link, a file, or a folder that belongs to somebody else isn't used. It's renamed, with
#     everything in it, and a new folder takes its place.
#   - The rights are set again each time, on the outer folder too: whoever controls that one
#     could rename the inner one.
function Get-ProtectedDirectory {
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$SubDir,

        # Administrators and SYSTEM. Only the tests pass these two.
        [string[]]$TrustedSid = @('S-1-5-32-544', 'S-1-5-18'),
        [string]$Root = [Environment]::GetFolderPath('CommonApplicationData')
    )

    try {
        $desktop = $PSVersionTable.PSVersion.Major -lt 6

        $path = $Root
        foreach ($name in @($script:ToolName) + @($SubDir -split '\\')) {
            $path = Join-Path $path $name
            # A new one for each level: Windows writes the same rights object only once.
            $acl = New-Object System.Security.AccessControl.DirectorySecurity
            $acl.SetAccessRuleProtection($true, $false)
            $acl.SetOwner((New-Object System.Security.Principal.SecurityIdentifier $TrustedSid[0]))
            foreach ($sid in $TrustedSid) {
                $acl.AddAccessRule((New-Object System.Security.AccessControl.FileSystemAccessRule((New-Object System.Security.Principal.SecurityIdentifier $sid), 'FullControl', 'ContainerInherit,ObjectInherit', 'None', 'Allow')))
            }
            $item = Get-Item -LiteralPath $path -Force -ErrorAction SilentlyContinue
            if ($item) {
                $isLink = [bool]($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint)
                $owner = if ($isLink -or -not $item.PSIsContainer) { '' } else { (Get-Acl -LiteralPath $path -ErrorAction Stop).GetOwner([System.Security.Principal.SecurityIdentifier]).Value }
                if ($owner -notin $TrustedSid) {
                    $aside = "$name.not-ours-$([guid]::NewGuid().ToString('N').Substring(0, 8))"
                    Rename-Item -LiteralPath $path -NewName $aside -Force -ErrorAction Stop
                    Write-OutputColor "  $path belongs to somebody else, so it isn't used. It's called $aside now." -color "Warning"
                    $item = $null
                }
            }
            if ($item) {
                if ($desktop) { $item.SetAccessControl($acl) } else { [System.IO.FileSystemAclExtensions]::SetAccessControl($item, $acl) }
            }
            else {
                # Created with its rights in one step, so there's no moment in which others can add a file.
                if ($desktop) { $null = [System.IO.Directory]::CreateDirectory($path, $acl) } else { $null = [System.IO.FileSystemAclExtensions]::CreateDirectory($acl, $path) }
            }

            # Believe what the disk says, not that the calls above worked.
            $now = Get-Item -LiteralPath $path -Force -ErrorAction Stop
            $set = Get-Acl -LiteralPath $path -ErrorAction Stop
            $others = @($set.GetAccessRules($true, $true, [System.Security.Principal.SecurityIdentifier]) | Where-Object { "$($_.AccessControlType)" -eq 'Allow' -and $_.IdentityReference.Value -notin $TrustedSid })
            if (($now.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -or -not $set.AreAccessRulesProtected -or $others.Count -gt 0 -or
                $set.GetOwner([System.Security.Principal.SecurityIdentifier]).Value -notin $TrustedSid) { return $null }
        }
        return $path
    }
    catch {
        return $null
    }
}

# Deletes a file that no update needs any more. Windows doesn't delete a program that's still running, so that one only
# gets another name, and the next start of RackStack deletes it.
function Remove-ProgramFile {
    param([Parameter(Mandatory = $true)][string]$Path)

    if (-not (Test-Path -LiteralPath $Path)) { return }
    try { Remove-Item -LiteralPath $Path -Force -ErrorAction Stop }
    catch { Rename-Item -LiteralPath $Path -NewName "$(Split-Path $Path -Leaf).$([guid]::NewGuid().ToString('N').Substring(0, 8)).pending-delete" -Force -ErrorAction Stop }
}

# Puts new files in the place of old ones: @{ 'C:\Tools\RackStack.exe' = <the new file> }. Windows lets a program that's
# running be renamed, but not replaced. So the old file becomes RackStack.exe.old, and that's also the way back. If
# anything goes wrong, the old files are back in their place, and the error goes on to the caller.
function Update-ProgramFile {
    param([Parameter(Mandatory = $true)][hashtable]$Files)

    # Only the ones that differ: the RackStack.exe of RackStack.zip is the same in every release. It comes last: if the
    # power goes off in between, the old EXE is still there, and one that has the script inside needs no other file.
    $hashes = [ordered]@{}
    foreach ($file in $Files.Keys | Sort-Object { $_ -like '*.exe' }) {
        $hash = (Get-FileHash -LiteralPath $Files[$file] -Algorithm SHA256 -ErrorAction Stop).Hash
        if (-not (Test-Path -LiteralPath $file) -or (Get-FileHash -LiteralPath $file -Algorithm SHA256 -ErrorAction Stop).Hash -ne $hash) { $hashes[$file] = $hash }
    }
    if ($hashes.Count -eq 0) { return }

    $changed = @()
    try {
        # The slow part comes first, under another name, so there's never half a file where a whole one belongs. Not
        # moved: a file takes its permissions along, and in the folder it comes from, only administrators have any.
        foreach ($file in $hashes.Keys) { Copy-Item -LiteralPath $Files[$file] -Destination "$file.new" -Force -ErrorAction Stop }
        # The way back is one step long, so nothing may be left of the update before this one
        foreach ($file in $Files.Keys) { Remove-ProgramFile -Path "$file.old" }
        foreach ($file in $hashes.Keys) {
            if (Test-Path -LiteralPath $file) { Rename-Item -LiteralPath $file -NewName "$(Split-Path $file -Leaf).old" -Force -ErrorAction Stop }
            $changed += $file
            Rename-Item -LiteralPath "$file.new" -NewName (Split-Path $file -Leaf) -Force -ErrorAction Stop
            if ((Get-FileHash -LiteralPath $file -Algorithm SHA256 -ErrorAction Stop).Hash -ne $hashes[$file]) { throw "$file isn't the new file" }
        }
    }
    catch {
        $why = $_
        foreach ($file in $changed) {
            try {
                Remove-ProgramFile -Path $file
                if (Test-Path -LiteralPath "$file.old") { Rename-Item -LiteralPath "$file.old" -NewName (Split-Path $file -Leaf) -Force -ErrorAction Stop }
            }
            catch { Write-OutputColor "  The old version is still there as $file.old. Take the .old away to use it again." -color "Warning" }
        }
        foreach ($file in $hashes.Keys) { Remove-Item -LiteralPath "$file.new" -Force -ErrorAction SilentlyContinue }
        throw $why
    }
}

# The way back after an update: every file that has a .old gets replaced by it. $false if there's none.
function Restore-ProgramFile {
    param([Parameter(Mandatory = $true)][string]$Folder)

    $names = @('RackStack.exe', 'RackStack.ps1' | Where-Object { Test-Path -LiteralPath (Join-Path $Folder "$_.old") })
    foreach ($name in $names) {
        Remove-ProgramFile -Path (Join-Path $Folder $name)
        Rename-Item -LiteralPath (Join-Path $Folder "$name.old") -NewName $name -Force -ErrorAction Stop
    }
    return $names.Count -gt 0
}

# The version of the RackStack in a folder. The RackStack.exe of RackStack.zip has a date as its version, because it's the
# same one in every release. Then it's the script that knows.
function Get-ProgramVersion {
    param([Parameter(Mandatory = $true)][string]$Folder)

    $exeVersion = [version](Get-Item -LiteralPath (Join-Path $Folder 'RackStack.exe') -ErrorAction Stop).VersionInfo.FileVersion
    if ($exeVersion.Major -lt 2000) { return $exeVersion.ToString(3) }
    $script = Get-Content -LiteralPath (Join-Path $Folder 'RackStack.ps1') -TotalCount 100 -ErrorAction Stop | Out-String
    if ($script -match '\.VERSION\s+(\d+\.\d+\.\d+)') { $regexMatches = $matches; return $regexMatches[1] }
    throw "there's no version in the RackStack.ps1 in $Folder"
}

# -Rollback: takes back what the last update did. No download needed.
if ($Rollback) {
    Write-Host "  Rolling back RackStack..." -ForegroundColor Cyan
    try {
        if (-not (Restore-ProgramFile -Folder $programDir)) {
            Write-Host "  There's no older version in $programDir. An update leaves one there." -ForegroundColor Yellow
            Stop-Installer 1; return
        }
    } catch {
        Write-Host "  ERROR: Rollback failed: $_" -ForegroundColor Red
        Stop-Installer 1; return
    }
    try { if (Test-Path -LiteralPath $uninstallRegKey) { Set-ItemProperty -Path $uninstallRegKey -Name 'DisplayVersion' -Value (Get-ProgramVersion -Folder $programDir) } }
    catch { Write-Host "  Windows still shows the other version under Apps: $_" -ForegroundColor Yellow }
    Write-Host "  The version from before the last update is back." -ForegroundColor Green
    Stop-Installer 0; return
}

# -Uninstall: reverse a prior -Install and exit. No GitHub round-trip needed.
if ($Uninstall) {
    Write-Host "  Uninstalling RackStack..." -ForegroundColor Cyan
    $removed = 0

    # Stop any running RackStack process first so the Program Files directory removal
    # below isn't silently blocked by file locks (Remove-Item -SilentlyContinue would
    # otherwise report "removed" while leaving the EXE on disk).
    try {
        $running = @(Get-Process -Name 'RackStack' -ErrorAction SilentlyContinue)
        if ($running.Count -gt 0) {
            Write-Host "  [.] Stopping $($running.Count) running RackStack process(es)..." -ForegroundColor Gray
            $running | Stop-Process -Force -ErrorAction SilentlyContinue
            Start-Sleep -Milliseconds 500
        }
    } catch { }

    if (Test-Path -LiteralPath $startMenuLnk) {
        Remove-Item -LiteralPath $startMenuLnk -Force -ErrorAction SilentlyContinue
        Write-Host "  [x] Start Menu shortcut removed" -ForegroundColor Gray; $removed++
    }
    # Case-insensitive PATH compare with trailing-slash + whitespace normalization
    # so a duplicate that drifted (`...\RackStack\` vs `...\RackStack`) still strips cleanly.
    $machinePath = [Environment]::GetEnvironmentVariable('Path', 'Machine')
    $normalize = { param($p) ($p -as [string]).Trim().TrimEnd('\','/').ToLowerInvariant() }
    $programDirNorm = & $normalize $programDir
    $pathEntries = @($machinePath -split ';')
    $kept = @($pathEntries | Where-Object { $_ -and ((& $normalize $_) -ne $programDirNorm) })
    if ($kept.Count -lt @($pathEntries | Where-Object { $_ }).Count) {
        [Environment]::SetEnvironmentVariable('Path', ($kept -join ';'), 'Machine')
        Write-Host "  [x] Removed from system PATH" -ForegroundColor Gray; $removed++
    }
    if (Test-Path -LiteralPath $uninstallRegKey) {
        Remove-Item -LiteralPath $uninstallRegKey -Recurse -Force -ErrorAction SilentlyContinue
        Write-Host "  [x] Programs and Features entry removed" -ForegroundColor Gray; $removed++
    }
    if (Test-Path -LiteralPath $programDir) {
        Remove-Item -LiteralPath $programDir -Recurse -Force -ErrorAction SilentlyContinue
        if (Test-Path -LiteralPath $programDir) {
            Write-Host "  [!] $programDir could not be fully removed (files may still be in use)" -ForegroundColor Yellow
        } else {
            Write-Host "  [x] $programDir removed" -ForegroundColor Gray; $removed++
        }
    }
    Write-Host ""
    if ($removed -eq 0) {
        Write-Host "  Nothing to uninstall: RackStack does not appear to be installed." -ForegroundColor Yellow
    } else {
        Write-Host "  RackStack uninstalled ($removed item(s) removed)." -ForegroundColor Green
    }
    Write-Host ""
    Stop-Installer 0; return
}

# Where RackStack goes. It runs as administrator and takes its settings from its own folder, so
# nobody else should be able to write there.
$download = Get-ProtectedDirectory -SubDir 'update'
$folder = if ($Install) { $programDir } elseif ($InstallPath) { $InstallPath } else { Get-ProtectedDirectory -SubDir 'program' }
if (-not $download -or -not $folder) {
    Write-Host "  ERROR: Couldn't prepare a folder that only administrators can open." -ForegroundColor Red
    Stop-Installer 1; return
}
$oldConfig = 'C:\Temp\RackStack\rackstack.config.json'      # the default folder up to 1.123.1
if (-not $InstallPath -and (Test-Path -LiteralPath $oldConfig) -and -not (Test-Path -LiteralPath (Join-Path $folder 'rackstack.config.json'))) {
    Write-Host "  NOTE: RackStack is in $folder from now on." -ForegroundColor Yellow
    Write-Host "  Your settings are still in $oldConfig. Anybody could change that file, so look at it before you copy it over." -ForegroundColor Yellow
}

# Retry a web call with exponential backoff. Handles transient failures and HTTP 429 rate-limit.
function Invoke-WithRetry {
    param(
        [Parameter(Mandatory)] [scriptblock]$Script,
        [int]$MaxAttempts = 4,
        [int]$InitialDelaySeconds = 2,
        [string]$OperationName = "request"
    )
    $attempt = 0
    $delay = $InitialDelaySeconds
    while ($true) {
        $attempt++
        try {
            return & $Script
        }
        catch {
            $statusCode = $null
            try { $statusCode = [int]$_.Exception.Response.StatusCode } catch { }
            $transient = $statusCode -in @(408, 429, 500, 502, 503, 504) -or $statusCode -eq $null
            if ($attempt -ge $MaxAttempts -or -not $transient) {
                throw
            }
            # HTTP 429: respect Retry-After header if present
            $retryAfter = $null
            try { $retryAfter = [int]$_.Exception.Response.Headers['Retry-After'] } catch { }
            $waitSeconds = if ($retryAfter -gt 0) { $retryAfter } else { $delay }
            Write-Host "  $OperationName failed (attempt $attempt/$MaxAttempts): $($_.Exception.Message)" -ForegroundColor Yellow
            Write-Host "  Retrying in $waitSeconds seconds..." -ForegroundColor Yellow
            Start-Sleep -Seconds $waitSeconds
            $delay = [math]::Min($delay * 2, 60)
        }
    }
}

# Get latest release URL from GitHub API
Write-Host "  Checking latest release..." -ForegroundColor Gray
try {
    $releaseInfo = Invoke-WithRetry -OperationName "GitHub API" -Script {
        Invoke-RestMethod -Uri "https://api.github.com/repos/TheAbider/RackStack/releases/latest" -UseBasicParsing -TimeoutSec 30
    }
    $latest = $releaseInfo.tag_name        # the name "version" is taken by the switch -Version
    # RackStack.zip has RackStack.exe and RackStack.ps1 in it. Up to 1.123.2, there's only an EXE with everything inside.
    $asset = @(foreach ($name in 'RackStack.zip', 'RackStack.exe') { $releaseInfo.assets | Where-Object { $_.name -eq $name } })[0]
    if (-not $asset) {
        Write-Host "  ERROR: There's no RackStack.zip in the latest release." -ForegroundColor Red
        Stop-Installer 1; return
    }
    Write-Host "  Latest version: $latest" -ForegroundColor Green
}
catch {
    Write-Host "  ERROR: Failed to query GitHub releases after retries: $_" -ForegroundColor Red
    Stop-Installer 1; return
}

# The SHA-256 from the release notes. They have a line for each file: <64 hex digits>  RackStack.zip
# So whoever wants to slip in another file has to change two places.
$expectedHash = $null
if ($releaseInfo.body) {
    $m = [regex]::Match($releaseInfo.body, "(?im)^\s*([a-f0-9]{64})\s+$([regex]::Escape($asset.name))\s*$")
    if ($m.Success) { $expectedHash = $m.Groups[1].Value.ToLower() }
}

# Is this version here already? Only the hash tells: anybody can give a file any version number.
$filePath = Join-Path $download $asset.name
$needsDownload = $true
if ($expectedHash -and (Test-Path -LiteralPath $filePath)) {
    try { $needsDownload = (Get-FileHash -LiteralPath $filePath -Algorithm SHA256 -ErrorAction Stop).Hash -ne $expectedHash }
    catch { $needsDownload = $true }
    if (-not $needsDownload) { Write-Host "  Already downloaded ($latest)" -ForegroundColor Green }
}

# Download
if ($needsDownload) {
    Write-Host "  Downloading $($asset.name) ($([math]::Round($asset.size / 1MB, 1)) MB)..." -ForegroundColor Gray
    try {
        Invoke-WithRetry -OperationName "Download" -Script {
            Invoke-WebRequest -Uri $asset.browser_download_url -OutFile $filePath -UseBasicParsing -TimeoutSec 300
        } | Out-Null
    }
    catch {
        Write-Host "  ERROR: Download failed after retries: $_" -ForegroundColor Red
        Stop-Installer 1; return
    }

    # Verify SHA256 against the hash published in the release body. Refusal is the default
    # outcome of any verification failure: missing hash in release body, hash mismatch,
    # or Get-FileHash exception. Pass -AllowUnverified to opt out (and own the risk).
    if ($expectedHash) {
        try {
            $actualHash = (Get-FileHash -LiteralPath $filePath -Algorithm SHA256 -ErrorAction Stop).Hash.ToLower()
            if ($actualHash -ne $expectedHash) {
                Write-Host "  ERROR: SHA256 mismatch on the downloaded $($asset.name)" -ForegroundColor Red
                Write-Host "    Expected: $expectedHash" -ForegroundColor Red
                Write-Host "    Actual:   $actualHash" -ForegroundColor Red
                Remove-Item -LiteralPath $filePath -Force -ErrorAction SilentlyContinue
                Stop-Installer 1; return
            }
            Write-Host "  Its SHA-256 is the one in the release notes." -ForegroundColor Green
        } catch {
            if ($AllowUnverified) {
                Write-Host "  WARNING: SHA256 verification raised an error; -AllowUnverified set, continuing: $_" -ForegroundColor Yellow
            } else {
                Write-Host "  ERROR: SHA256 verification failed to run: $_" -ForegroundColor Red
                Write-Host "    Pass -AllowUnverified to override (you own the risk)." -ForegroundColor Yellow
                Remove-Item -LiteralPath $filePath -Force -ErrorAction SilentlyContinue
                Stop-Installer 1; return
            }
        }
    } elseif ($AllowUnverified) {
        Write-Host "  NOTE: No SHA256 hash published in the release body, going on because of -AllowUnverified." -ForegroundColor Yellow
    } else {
        Write-Host "  ERROR: No SHA256 hash published in this release body, so RackStack is not started." -ForegroundColor Red
        Write-Host "    Re-run with -AllowUnverified to bypass (only do this if you trust your network path)." -ForegroundColor Yellow
        Remove-Item -LiteralPath $filePath -Force -ErrorAction SilentlyContinue
        Stop-Installer 1; return
    }
}

# Put it in its place. What's there already stays if it's the same, and becomes RackStack.exe.old if not.
try {
    if ($asset.name -eq 'RackStack.zip') {
        $unpacked = Get-ProtectedDirectory -SubDir 'update\unpacked'
        if (-not $unpacked) { throw "couldn't prepare a folder that only administrators can open" }
        Expand-Archive -LiteralPath $filePath -DestinationPath $unpacked -Force
        $files = @{ (Join-Path $folder 'RackStack.exe') = Join-Path $unpacked 'RackStack.exe'; (Join-Path $folder 'RackStack.ps1') = Join-Path $unpacked 'RackStack.ps1' }
    }
    else { $files = @{ (Join-Path $folder 'RackStack.exe') = $filePath } }
    $null = New-Item -Path $folder -ItemType Directory -Force
    Update-ProgramFile -Files $files
    Write-Host "  RackStack $latest is in $folder" -ForegroundColor Green
}
catch {
    Write-Host "  ERROR: Couldn't put RackStack into ${folder}: $_" -ForegroundColor Red
    Stop-Installer 1; return
}
$exePath = Join-Path $folder 'RackStack.exe'

# -Install: it's in Program Files now. Add that to PATH, make a Start Menu shortcut, register under Programs and Features, exit.
# The rest of the script (run-with-args) is skipped in install mode, operator will invoke the installed copy.
if ($Install) {
    Write-Host ""
    Write-Host "  [1/5] Copied to $programDir (a version from before is still there, for -Rollback)" -ForegroundColor Gray

    # 2. Add to system PATH so `RackStack` works from any admin terminal.
    # Also update the current process PATH so the operator can test without opening a new shell.
    # Case-insensitive compare with trailing-slash + whitespace normalization, matching the
    # Uninstall path's normalize logic, without this a previously-installed PATH entry that
    # differs only in case (e.g. `c:\program files\rackstack`) would not be detected and the
    # installer would add a second, duplicate entry.
    $machinePath = [Environment]::GetEnvironmentVariable('Path', 'Machine')
    $pathNormalize = { param($p) ($p -as [string]).Trim().TrimEnd('\','/').ToLowerInvariant() }
    $programDirNormInstall = & $pathNormalize $programDir
    $hasEntry = @($machinePath -split ';' | Where-Object { $_ -and ((& $pathNormalize $_) -eq $programDirNormInstall) }).Count -gt 0
    if (-not $hasEntry) {
        $newPath = ($machinePath.TrimEnd(';') + ';' + $programDir).TrimStart(';')
        [Environment]::SetEnvironmentVariable('Path', $newPath, 'Machine')
        $env:Path = $env:Path.TrimEnd(';') + ';' + $programDir
        Write-Host "  [2/5] Added to system PATH" -ForegroundColor Gray
    } else {
        Write-Host "  [2/5] Already on system PATH" -ForegroundColor Gray
    }

    # 3. Start Menu shortcut (All Users)
    try {
        $wsh = New-Object -ComObject WScript.Shell
        $shortcut = $wsh.CreateShortcut($startMenuLnk)
        $shortcut.TargetPath = $programExe
        $shortcut.WorkingDirectory = $programDir
        $shortcut.Description = "RackStack"
        $shortcut.IconLocation = $programExe
        $shortcut.Save()
        Write-Host "  [3/5] Start Menu shortcut created" -ForegroundColor Gray
    } catch {
        Write-Host "  [3/5] WARNING: Start Menu shortcut failed: $_" -ForegroundColor Yellow
    }

    # 4. Register under Programs and Features, Windows Settings > Apps will now list us.
    # UninstallString runs an inline PowerShell command that reverses everything this block did.
    # Inline (vs. a saved script copy) avoids the chicken-and-egg of uninstalling the installer.
    $versionTag = $latest -replace '^v', ''
    # Windows Settings > Apps > Uninstall executes this string verbatim. Build a self-contained
    # script that mirrors the top-of-file -Uninstall path: stop running processes first, then
    # case-insensitively strip the PATH entry, then remove the directory + shortcut + reg key.
    # Single-quote literals are escaped by doubling so paths with embedded apostrophes survive.
    $progDirEscaped       = $programDir -replace "'", "''"
    $startMenuLnkEscaped  = $startMenuLnk -replace "'", "''"
    $uninstallRegKeyEsc   = $uninstallRegKey -replace "'", "''"
    $inlineUninstall = @(
        "Get-Process -Name 'RackStack' -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue"
        "Start-Sleep -Milliseconds 500"
        "`$n={param(`$p) (`$p -as [string]).Trim().TrimEnd('\','/').ToLowerInvariant()}"
        "`$d=& `$n '$progDirEscaped'"
        "`$p=[Environment]::GetEnvironmentVariable('Path','Machine')"
        "[Environment]::SetEnvironmentVariable('Path',((`$p -split ';' | Where-Object { `$_ -and ((& `$n `$_) -ne `$d) }) -join ';'),'Machine')"
        "Remove-Item -LiteralPath '$startMenuLnkEscaped' -Force -ErrorAction SilentlyContinue"
        "Remove-Item -LiteralPath '$uninstallRegKeyEsc' -Recurse -Force -ErrorAction SilentlyContinue"
        "Remove-Item -LiteralPath '$progDirEscaped' -Recurse -Force -ErrorAction SilentlyContinue"
    ) -join '; '
    $uninstallCmd = "powershell.exe -NoProfile -ExecutionPolicy Bypass -Command `"$inlineUninstall`""

    New-Item -Path $uninstallRegKey -Force | Out-Null
    Set-ItemProperty -Path $uninstallRegKey -Name 'DisplayName'     -Value 'RackStack'
    Set-ItemProperty -Path $uninstallRegKey -Name 'DisplayVersion'  -Value $versionTag
    Set-ItemProperty -Path $uninstallRegKey -Name 'Publisher'       -Value 'TheAbider'
    Set-ItemProperty -Path $uninstallRegKey -Name 'DisplayIcon'     -Value $programExe
    Set-ItemProperty -Path $uninstallRegKey -Name 'InstallLocation' -Value $programDir
    Set-ItemProperty -Path $uninstallRegKey -Name 'URLInfoAbout'    -Value 'https://github.com/TheAbider/RackStack'
    Set-ItemProperty -Path $uninstallRegKey -Name 'EstimatedSize'   -Value ([int]((Get-Item -LiteralPath @($files.Keys) | Measure-Object -Property Length -Sum).Sum / 1KB)) -Type DWord
    Set-ItemProperty -Path $uninstallRegKey -Name 'NoModify'        -Value 1 -Type DWord
    Set-ItemProperty -Path $uninstallRegKey -Name 'NoRepair'        -Value 1 -Type DWord
    Set-ItemProperty -Path $uninstallRegKey -Name 'UninstallString' -Value $uninstallCmd
    Write-Host "  [4/5] Registered under Programs and Features" -ForegroundColor Gray

    # 5. Generate an opt-in tab completer. User dot-sources it from their PS profile to enable
    # `RackStack -Action <TAB>` autocompletion. We query the freshly installed EXE for its action
    # list so the completer always matches the installed version's supported actions.
    $tabCompletePath = Join-Path $programDir 'RackStack-TabComplete.ps1'
    try {
        $rawJson = & $programExe -ListActions -OutputFormat JSON -Quiet 2>$null | Out-String
        $actionNames = @()
        if ($rawJson -and $rawJson.Trim().StartsWith('[')) {
            $actionNames = @((ConvertFrom-Json -InputObject $rawJson) | ForEach-Object { $_.Action })
        }
        if ($actionNames.Count -gt 0) {
            $actionLiteral = ($actionNames | ForEach-Object { "'$_'" }) -join ','
            # Single-quoted here-string so we don't have to escape the many $ signs inside the completer.
            # Only the action list gets templated in via -replace.
            $tabBody = @'
# RackStack tab completion, opt-in. Dot-source this file from your PowerShell profile to enable:
#   notepad $PROFILE.AllUsersAllHosts
#   . "C:\Program Files\RackStack\RackStack-TabComplete.ps1"
# After reloading your shell, `RackStack -Action <TAB>` will cycle through every available action.
Register-ArgumentCompleter -Native -CommandName RackStack -ScriptBlock {
    param($wordToComplete, $commandAst, $cursorPosition)
    $line = $commandAst.ToString()
    $tokens = $line -split '\s+'
    $prev = if ($tokens.Count -ge 2) { $tokens[$tokens.Count - 2] } else { '' }
    if ($prev -ieq '-Action') {
        @(__ACTIONS__) | Where-Object { $_ -like "$wordToComplete*" } | ForEach-Object {
            [System.Management.Automation.CompletionResult]::new($_, $_, 'ParameterValue', $_)
        }
    } elseif ($prev -ieq '-Tier') {
        @('Light','Standard','Aggressive','Register','Unregister','Status','Save','Watch','Diff','Test') | Where-Object { $_ -like "$wordToComplete*" } | ForEach-Object {
            [System.Management.Automation.CompletionResult]::new($_, $_, 'ParameterValue', $_)
        }
    } elseif ($prev -ieq '-OutputFormat') {
        @('Console','JSON') | Where-Object { $_ -like "$wordToComplete*" } | ForEach-Object {
            [System.Management.Automation.CompletionResult]::new($_, $_, 'ParameterValue', $_)
        }
    }
}
'@
            $tabContent = $tabBody -replace '__ACTIONS__', $actionLiteral
            [System.IO.File]::WriteAllText($tabCompletePath, $tabContent, (New-Object System.Text.UTF8Encoding $true))
            Write-Host "  [5/5] Generated tab completer ($($actionNames.Count) actions)" -ForegroundColor Gray
        } else {
            Write-Host "  [5/5] Skipped tab completer (action list not available from EXE)" -ForegroundColor Gray
        }
    } catch {
        Write-Host "  [5/5] Skipped tab completer: $_" -ForegroundColor Gray
    }

    Write-Host ""
    Write-Host "  RackStack v$versionTag installed." -ForegroundColor Green
    Write-Host "  - Run: " -ForegroundColor Cyan -NoNewline; Write-Host "RackStack" -ForegroundColor White -NoNewline; Write-Host "   (from any admin terminal)" -ForegroundColor Cyan
    Write-Host "  - Check for updates: " -ForegroundColor Cyan -NoNewline; Write-Host "RackStack -Action CheckForUpdate" -ForegroundColor White
    Write-Host "  - Update in place: " -ForegroundColor Cyan -NoNewline; Write-Host "RackStack -Action UpdateSelf" -ForegroundColor White
    Write-Host "  - Weekly update task: " -ForegroundColor Cyan -NoNewline; Write-Host "RackStack -Action ScheduleUpdateCheck" -ForegroundColor White
    Write-Host "  - Tab completion: " -ForegroundColor Cyan -NoNewline; Write-Host ". '$tabCompletePath'" -ForegroundColor White -NoNewline; Write-Host "   (add to `$PROFILE)" -ForegroundColor Cyan
    Write-Host "  - Uninstall: " -ForegroundColor Cyan -NoNewline; Write-Host "Windows Settings -> Apps -> RackStack -> Uninstall" -ForegroundColor White
    Write-Host ""
    Stop-Installer 0; return
}

if ($NoRun) {
    Write-Host ""
    Write-Host "  Download complete. Run manually:" -ForegroundColor Cyan
    Write-Host "    $exePath -Action $Action -Tier $Tier -Silent" -ForegroundColor White
    Write-Host ""
    Stop-Installer 0; return
}

# The files are in place, and RackStack can run for hours. Nobody has to wait for that.
if ($installerMutexAcquired) { $installerMutex.ReleaseMutex() }

# Run with CLI parameters
Write-Host ""
Write-Host "  Launching RackStack -Action $Action -Tier $Tier$(if ($Silent) { ' -Silent' })$(if ($OutputFormat -ne 'Console') { " -OutputFormat $OutputFormat" })..." -ForegroundColor Cyan
Write-Host ""

$exeArgs = @("-Action", $Action, "-Tier", $Tier)
if ($Silent) { $exeArgs += "-Silent" }
if ($OutputFormat -ne 'Console') { $exeArgs += @("-OutputFormat", $OutputFormat) }
if ($Version) { $exeArgs += "-Version" }
if ($ListActions) { $exeArgs += "-ListActions" }
if ($Quiet) { $exeArgs += "-Quiet" }

try {
    $process = Start-Process -FilePath $exePath -ArgumentList $exeArgs -Wait -PassThru -NoNewWindow
    Stop-Installer $process.ExitCode; return
}
catch {
    Write-Host "  ERROR: Failed to launch RackStack: $_" -ForegroundColor Red
    Stop-Installer 1; return
}
