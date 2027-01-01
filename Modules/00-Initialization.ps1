#region ===== SCRIPT INITIALIZATION =====
# Tool identity (override via rackstack.config.json)
$script:ToolName = "RackStack"                     # Short name (used in filenames, scheduled tasks)
$script:ToolFullName = "RackStack"                 # Display name (used in UI banners, reports)
$script:SupportContact = ""                          # Support contact shown in agent installer messages (set via rackstack.config.json)
$script:ConfigDirName = "rackstackconfig"           # Derived: config directory under USERPROFILE

# Company/Environment Variables (generic defaults - override via rackstack.config.json)
$domain = ""                             # Default primary domain (empty = not configured)
$localadminaccountname = 'localadmin'    # Local administrator account name
$FullName = "Local Administrator"        # Full name for the new local admin account
$SwitchName = "LAN-SET"                  # Switch Embedded Team name
$ManagementName = "Management"           # Management NIC name made by SET
$BackupName = "Backup"                   # Backup NIC name made by SET
$script:logFilePath = $null              # Path for log file (set to enable logging)
$script:emailAddress = $null             # Email address for log notifications

# DNS Presets for quick configuration (custom presets merged from rackstack.config.json)
$script:DNSPresets = [ordered]@{
    "Google DNS" = @("8.8.8.8", "8.8.4.4")
    "Cloudflare" = @("1.1.1.1", "1.0.0.1")
    "OpenDNS" = @("208.67.222.222", "208.67.220.220")
    "Quad9" = @("9.9.9.9", "149.112.112.112")
}

# Configuration constants
$script:MinPasswordLength = 14           # Minimum password length
$script:MaxRetryAttempts = 3             # Max retries for operations
$script:UpdateTimeoutSeconds = 300       # 5 minute timeout for updates
$script:CacheTTLMinutes = 10               # TTL for file listings and agent installer cache
$script:FeatureInstallTimeoutSeconds = 1800  # 30 minutes max for Windows Feature installs
$script:LargeFileDownloadTimeoutSeconds = 3600  # 1 hour for ISO/VHD downloads
$script:DefaultDownloadTimeoutSeconds = 1800    # 30 minutes for standard downloads
$script:MaxDownloadRetries = 3                      # Max retry attempts for large file downloads (>500MB)

# Centralized timeout configuration (seconds)
# These can be overridden via rackstack.config.json "Timeouts" section
$script:Timeouts = @{
    CIMQuery            = 10                                        # CIM/WMI queries of the health checks
    WindowsUpdate       = $script:UpdateTimeoutSeconds
    FeatureInstall      = $script:FeatureInstallTimeoutSeconds
    LargeFileDownload   = $script:LargeFileDownloadTimeoutSeconds
}

# "DryRun": true in rackstack.config.json: batch mode only shows what it would change
$script:BatchDryRun = $false

# What the network test looks up and opens (rackstack.config.json keys of the same names)
$script:NetworkTestDnsTarget = "google.com"
$script:NetworkTestHttpsTarget = "https://www.microsoft.com"

# Configurable MSP agent installer (override via rackstack.config.json AgentInstaller)
$script:AgentInstaller = @{
    ToolName        = "MSP"
    FolderName      = "Agents"
    FilePattern     = ".*\.exe$"
    ServiceName     = "*Agent*"
    InstallArgs     = "/s /norestart"
    InstallPaths    = @()
    SuccessExitCodes = @(0, 1641, 3010)
    TimeoutSeconds  = 300
    RequireHash     = $true   # Fail closed if the FileServer publishes no .sha256 sidecar. Set $false for RMM consoles that mint a unique per-site installer (no pre-published hash) to fall back to size-only verification.
}

# Grace window (seconds) after an agent's service first appears mid-install before RackStack
# treats a still-running installer as a post-completion hang. RMM agents register the service
# early then keep running to pull payload + apply the site/tenant token, so RackStack waits
# this long for the installer to finish enrolling rather than killing it the instant the
# service registers (which left agents installed-but-unenrolled). Bounded by the install timeout.
$script:AgentEarlyDetectGraceSeconds = 90

# Additional agent installers (v1.8.0, override via rackstack.config.json AdditionalAgents array)
$script:AdditionalAgents = @()

# Agent installer cache
$script:AgentInstallerCache = $null
$script:AgentInstallerCacheTime = $null

# Windows power plan GUIDs (centralized - used by SystemCheck, ConfigExport, EntryPoint, OfflineVHD)
$script:PowerPlanGUID = @{
    "High Performance" = "8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c"
    "Balanced"         = "381b4222-f694-41f0-9685-ff5bb260df2e"
    "Power Saver"      = "a1841308-3541-4fab-bc81-f71556f20b4a"
}

# Default connectivity test target (used by SystemCheck, SET internet detection)
$script:DefaultConnectivityTarget = "8.8.8.8"

# Default temp directory for transcripts, reports, and exports (override via rackstack.config.json TempPath)
$script:TempPath = "$env:SystemDrive\Temp"

# SAN target IP mappings - last octet suffixes paired with labels (override via rackstack.config.json SANTargetMappings)
$script:SANTargetMappings = @(
    @{ Suffix = 10; Label = "A0" }
    @{ Suffix = 11; Label = "B1" }
    @{ Suffix = 12; Label = "B0" }
    @{ Suffix = 13; Label = "A1" }
    @{ Suffix = 14; Label = "A2" }
    @{ Suffix = 15; Label = "B3" }
    @{ Suffix = 16; Label = "B2" }
    @{ Suffix = 17; Label = "A3" }
)

# Custom SAN target pairings - defines A/B pairs and host-to-pair assignments (override via rackstack.config.json SANTargetPairings)
# When set, this overrides the default Initialize-SANTargetPairs logic and Get-SANTargetsForHost retry order.
# A side = even suffixes, B side = odd suffixes by convention.
# CycleSize controls the modulo: host 5 maps the same as host 1, host 6 as host 2, etc.
$script:SANTargetPairings = $null

# Defender exclusion paths for Hyper-V hosts (override via rackstack.config.json)
$script:DefenderExclusionPaths = @(
    "C:\ProgramData\Microsoft\Windows\Hyper-V"
    "C:\ProgramData\Microsoft\Windows\Hyper-V\Snapshots"
    "C:\Users\Public\Documents\Hyper-V\Virtual Hard Disks"
    "C:\ClusterStorage"
)
$script:DefenderCommonVMPaths = @()  # Populated dynamically by Update-DefenderVMPaths or Import-Defaults

# Operator-configurable list of services to surface in service-audit views. Set to $null
# at init so callers can detect "not configured" and fall back to the built-in list (vmms,
# vmcompute, ClusSvc, MSiSCSI, etc.). Populated by Import-Defaults when rackstack.config.json
# contains a `MonitoredServices` array. Prior to v1.98.8 callers read `$script:Defaults.
# MonitoredServices` but $script:Defaults was never assigned, so the documented field
# was dead code.
$script:MonitoredServices = $null

# Windows Software Licensing application ID (centralized - used by HealthCheck, MenuDisplay, ConfigExport, HTMLReports)
$script:WindowsLicensingAppId = "55c92734-d682-4d71-983e-d6ec3f16059f"

# FileServer - Cloudflare Access-protected file server
# Override via rackstack.config.json - empty BaseURL = cloud features disabled
$script:FileServer = @{
    StorageType    = "nginx"  # nginx (default), azure, static
    BaseURL        = ""
    ClientId       = ""
    ClientSecret   = ""
    AzureAccount   = ""
    AzureContainer = ""
    AzureSasToken  = ""
    ISOsFolder     = "ISOs"
    VHDsFolder     = "VirtualHardDrives"
    AgentFolder    = "Agents"
}

# Azure Arc server onboarding (override via rackstack.config.json "AzureArc" section)
# Empty TenantId/SubscriptionId/ResourceGroup = Arc onboarding not configured.
# ServicePrincipalSecret should be left empty in any rackstack.config.json kept
# under source control - supply it at runtime, via an environment variable, or via
# a secrets manager. See 65-AzureArc.ps1 Resolve-AzureArcSecret.
$script:AzureArc = @{
    TenantId               = ""          # Azure AD / Entra tenant ID (GUID)
    SubscriptionId         = ""          # Azure subscription ID (GUID)
    ResourceGroup          = ""          # Target resource group for the Arc machine resource
    Location               = "eastus"    # Azure region (e.g. eastus, westeurope)
    ServicePrincipalId     = ""          # App ID of a service principal with the Azure Connected Machine Onboarding role
    ServicePrincipalSecret = ""          # SP secret — prefer leaving blank here; set RACKSTACK_ARC_SECRET env var instead
    Cloud                  = "AzureCloud" # AzureCloud (default), AzureUSGovernment, AzureChinaCloud
    AgentInstallerUrl      = "https://aka.ms/AzureConnectedMachineAgent"  # AzureConnectedMachineAgent MSI
    Tags                   = ""          # Optional Arc resource tags, "key1=val1,key2=val2"
}

# Microsoft Defender for Endpoint onboarding (override via rackstack.config.json "DefenderEndpoint")
# Paths point to the per-tenant onboarding/offboarding .cmd scripts downloaded
# from the Defender portal (security.microsoft.com). Empty = MDE not configured.
$script:DefenderEndpoint = @{
    OnboardingScriptPath  = ""   # Path to WindowsDefenderATPLocalOnboardingScript.cmd
    OffboardingScriptPath = ""   # Path to the offboarding .cmd (expires ~30 days after generation)
}

# WSUS server setup (override via rackstack.config.json "WSUS")
# Empty ContentPath = WSUS setup not configured. ContentPath must be an
# absolute local path; it holds downloaded update binaries (can grow large).
$script:WSUS = @{
    ContentPath     = ""                          # e.g. "D:\WSUS" — where update content is stored
    UpdateLanguage  = "en"                        # Single update language to keep the cache lean
    Classifications = @("Critical Updates", "Security Updates", "Definition Updates", "Update Rollups")
    SyncHour        = 3                           # Hour (0-23) for the daily automatic catalog sync
}

# AD CS Certification Authority bootstrap (override via rackstack.config.json "ADCS")
# Empty CACommonName = AD CS setup not configured. Configuring a CA is hard
# to reverse — the CA install requires a typed confirmation regardless.
$script:ADCS = @{
    CACommonName  = ""                  # Common name of the root CA certificate
    CAType        = "StandaloneRootCA"  # StandaloneRootCA or EnterpriseRootCA (Enterprise needs domain join)
    KeyLength     = 4096                # RSA key length: 2048, 3072, or 4096
    HashAlgorithm = "SHA256"            # Signature hash algorithm
    ValidityYears = 10                  # Root CA certificate validity (1-25 years)
}

# Storage Migration Service (override via rackstack.config.json "StorageMigration")
# InstallProxy controls whether the StorageMigrationSetup CLI action also
# installs the SMS-Proxy feature (run the proxy on the destination server).
$script:StorageMigration = @{
    InstallProxy = $false               # Also install SMS-Proxy when running StorageMigrationSetup
}

# Folder file cache - keyed by folder path, each entry has Files array and CacheTime
$script:FileCache = @{}

# Default storage paths for Hyper-V hosts (D: is default, user can change via Host Storage Setup)
$script:SelectedHostDrive = "D:"                      # Selected host data drive (updated by Initialize-HostStorage)
$script:HostVMStoragePath = "D:\Virtual Machines"     # Default VM storage on hosts
$script:HostISOPath = "D:\ISOs"                       # ISO storage on hosts
$script:ClusterISOPath = "C:\ClusterStorage\Volume1\ISOs"  # ISO storage on clusters
$script:VHDCachePath = "D:\Virtual Machines\_BaseImages"    # Cached sysprepped VHDs on hosts
$script:ClusterVHDCachePath = "C:\ClusterStorage\Volume1\_BaseImages"  # Cached VHDs on clusters
$script:StorageInitialized = $false                                    # Whether host storage has been initialized

# Dashboard color thresholds for CPU/memory/disk usage (override via rackstack.config.json DashboardWarningPercent / DashboardCriticalPercent)
$script:DashboardWarningPercent = 70
$script:DashboardCriticalPercent = 90

# Storage backend type: iSCSI, FC, S2D, SMB3, NVMeoF, Local (override via rackstack.config.json StorageBackendType)
$script:StorageBackendType = "iSCSI"

# Store script path at startup (MUST be before functions for Exit-Script to work)
$script:ScriptPath = $PSCommandPath
# What an update has to replace: 'Script' is one .ps1 with everything in it
$script:ProgramForm = 'Script'
if ($script:ScriptPath -like '*\Modules\00-Initialization.ps1') {
    # The separate modules, started by the RackStack.ps1 in the folder above
    $script:ScriptPath = Join-Path (Split-Path (Split-Path $PSCommandPath)) 'RackStack.ps1'
    $script:ProgramForm = 'Modules'
}
elseif (-not $script:ScriptPath) {
    # RackStack.exe: $PSCommandPath is empty, use process path instead
    $script:ProgramForm = ''
    try {
        $script:ScriptPath = [System.Diagnostics.Process]::GetCurrentProcess().MainModule.FileName
        # Either the script is inside, or this is the one from RackStack.zip with RackStack.ps1 next to it
        $_program = [System.Reflection.Assembly]::GetEntryAssembly()
        if ($_program -and $_program.GetName().Name -eq 'RackStack') {
            $script:ProgramForm = if ($_program.GetManifestResourceNames() -contains 'RackStack.ps1') { 'OneFile' } else { 'TwoFiles' }
        }
    } catch {}
}
if (-not $script:ModuleRoot) { $script:ModuleRoot = $PSScriptRoot }
# Compiled exe: $PSScriptRoot is empty or points elsewhere, not at the EXE folder.
# Always prefer the EXE directory when running compiled (detected by empty $PSCommandPath).
if (-not $PSCommandPath -and $script:ScriptPath) {
    $script:ModuleRoot = [System.IO.Path]::GetDirectoryName($script:ScriptPath)
}
if (-not $script:ModuleRoot -and $script:ScriptPath) {
    $script:ModuleRoot = [System.IO.Path]::GetDirectoryName($script:ScriptPath)
}
$script:ScriptVersion = "1.123.2"
$script:ScriptStartTime = Get-Date

# An update can't delete a program that's still running, so it only gives it another name (Remove-ProgramFile). Now that
# one has ended, and this deletes it. The last version stays as RackStack.exe.old: that's the way back.
if ($script:ProgramForm -in 'OneFile', 'TwoFiles') {
    Get-ChildItem -LiteralPath $script:ModuleRoot -Filter '*.pending-delete' -File -ErrorAction SilentlyContinue |
        Where-Object { $_.Name.StartsWith("$([System.IO.Path]::GetFileName($script:ScriptPath)).", 'OrdinalIgnoreCase') -or $_.Name -like 'RackStack.ps1.*' } |
        Remove-Item -Force -ErrorAction SilentlyContinue
}

# CLI headless mode parameters (populated from param block in monolithic/exe)
# When -Action is specified, the tool runs that action and exits without interactive menus
$script:CLIAction   = if ($Action)  { $Action }  else { $null }
$script:CLIProfile  = if ($Tier)    { $Tier }    else { 'Standard' }
$script:CLIConfig   = if ($Config)  { $Config }  else { $null }
$script:CLISilent   = if ($Silent)  { [bool]$Silent } else { $false }
$script:HeadlessMode = if ($Action) { $true } else { $false }
$script:CLIOutputFormat = if ($OutputFormat) { $OutputFormat } else { 'Console' }
$script:CLIOutputFile = if ($OutputFile) { $OutputFile } else { $null }
$script:CLIVersion  = if ($Version) { [bool]$Version } else { $false }
$script:CLIListActions = if ($ListActions) { [bool]$ListActions } else { $false }
# -Quiet auto-enabled when -OutputFormat JSON to ensure clean machine-readable output
$script:CLIQuiet    = if ($Quiet -or $OutputFormat -eq 'JSON') { $true } else { $false }
$script:CLIStream   = if ($Stream) { [bool]$Stream } else { $false }
# Which parameters are on the command line: Tier and OutputFormat always have a value
$script:CLIGiven = @($PSBoundParameters.Keys)
# Paths in -Config and -OutputFile can be relative to this folder. What comes from .NET goes by the second one.
if ($StartIn) {
    Set-Location -LiteralPath $StartIn
    [Environment]::CurrentDirectory = (Get-Location -PSProvider FileSystem).ProviderPath
}
# No menus after an action or one of the flags, so maybe nobody's there to answer a question
if ($Action -or $Version -or $ListActions) { $script:NonInteractive = $true }

# OS version detection (for feature compatibility)
# 2012/2012 R2 lack SET, Storage Replica, Defender PowerShell module
# 2008 R2 SP1 supported with WMF 5.1 installed (run Install-Prerequisites.ps1)
$script:OSBuildNumber = try {
    [int](Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' -ErrorAction Stop).CurrentBuildNumber
} catch {
    try {
        [int](Get-CimInstance Win32_OperatingSystem -ErrorAction Stop).BuildNumber
    } catch {
        # With 0, every check of the version takes this for something older than 2008 R2, so it has to be said.
        # Write-OutputColor isn't loaded yet.
        [Console]::Error.WriteLine("WARNING: Windows doesn't say which version it is, neither in the registry nor through WMI. Some features may be missing.")
        0
    }
}
$script:IsServer2008R2 = $script:OSBuildNumber -eq 7601        # 6.1.7601 (SP1)
$script:IsServer2012 = $script:OSBuildNumber -eq 9200           # 6.2.9200
$script:IsServer2012R2 = $script:OSBuildNumber -eq 9600         # 6.3.9600
$script:IsPreServer2016 = $script:OSBuildNumber -lt 14393       # Any OS before Server 2016
$script:IsServer2016OrLater = $script:OSBuildNumber -ge 14393   # 10.0.14393+

# Enforce TLS 1.2 (pre-2016 defaults to TLS 1.0/1.1 which fails on modern HTTPS endpoints)
if ([Net.ServicePointManager]::SecurityProtocol -notmatch "Tls12") {
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
}

# Initialize global flags (prevents undefined variable issues)
$script:RebootNeeded = $false
$script:DisabledAdminReboot = $false
$script:ReturnToMainMenu = $false  # Flag to signal "go straight to main menu"

# Auto-update: if true, automatically download and install updates on startup (override via rackstack.config.json)
$script:AutoUpdate = $false

# Auto-update state (populated by Test-StartupUpdateCheck on launch)
$script:UpdateAvailable = $false
$script:LatestVersion = $null
$script:LatestRelease = $null
$script:UpdateCheckCompleted = $false        # True once a successful API check finishes
$script:UpdateCheckLastAttempt = $null       # Throttle retries to once per 60 seconds

# Track changes made during session for summary and undo
$script:SessionChanges = [System.Collections.Generic.List[object]]::new()
$script:UndoStack = [System.Collections.Generic.List[object]]::new()

# Interactive Dry-Run state. DryRunMode was previously batch-only (set
# by Invoke-BatchConfig when Config.DryRun = $true); promoted to a
# session-wide flag so interactive menu paths can also queue actions
# instead of applying them. ApplyingDryRunQueue is the re-entrancy
# guard set during Commit so the same interactive functions bypass the
# gate and actually execute.
$script:DryRunMode = $false
$script:ApplyingDryRunQueue = $false
$script:StepError = $null              # the first error a queued step printed
$script:DryRunQueue = [System.Collections.Generic.List[object]]::new()

# QoL Features - Favorites and History (v2.8.0)
$script:AppConfigDir = "$env:USERPROFILE\.$($script:ConfigDirName)"
$script:FavoritesPath = "$script:AppConfigDir\favorites.json"
$script:HistoryPath = "$script:AppConfigDir\history.json"
$script:SessionStatePath = "$script:AppConfigDir\session.json"
# Base config resolution: the namespaced rackstack.config.json is preferred; the
# legacy defaults.json is still read when only it exists. New config files are
# always created under the new name, and saves target the resolved (loaded) file.
function Get-RackStackConfigPath {
    param(
        [Parameter(Mandatory=$true)]
        [string]$Root
    )
    $preferredPath = Join-Path $Root "rackstack.config.json"
    $legacyPath = Join-Path $Root "defaults.json"
    if (Test-Path -LiteralPath $preferredPath) { return $preferredPath }
    if (Test-Path -LiteralPath $legacyPath) { return $legacyPath }
    return $preferredPath
}

# With winget, the RackStack.exe with everything in one file starts through a link in WinGet\Links, so that's where its
# settings are. The one from RackStack.zip starts in its own folder, WinGet\Packages\TheAbider.RackStack_<source>. This
# takes the settings along after the update from one to the other.
function Move-WinGetSettings {
    param(
        [Parameter(Mandatory=$true)]
        [string]$Root,
        # A package for everybody is in this list of Windows. It must not take settings from a folder where the programs
        # of a single user can put some: RackStack runs as administrator.
        [string[]]$LinkFolder = @(
            if (Test-Path -LiteralPath "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\$(Split-Path $Root -Leaf)") { "$env:ProgramFiles\WinGet\Links" }
            else { (Join-Path $Root '..\..\Links'), "$env:LOCALAPPDATA\Microsoft\WinGet\Links" }
        )
    )
    if ((Split-Path $Root -Leaf) -notlike 'TheAbider.RackStack_*') { return }
    foreach ($folder in $LinkFolder) {
        foreach ($file in @(Get-ChildItem -LiteralPath $folder -File -ErrorAction SilentlyContinue | Where-Object { $_.Name -match '^(.+\.)?(rackstack\.config|defaults)\.json$' })) {
            if (-not (Test-Path -LiteralPath (Join-Path $Root $file.Name))) {
                Move-Item -LiteralPath $file.FullName -Destination $Root -ErrorAction SilentlyContinue
            }
        }
    }
}
if ($script:ProgramForm -eq 'TwoFiles') { Move-WinGetSettings -Root $script:ModuleRoot }

$script:DefaultsPath = Get-RackStackConfigPath -Root $script:ModuleRoot
$script:CompanyDefaultsName = $null             # e.g., "acme" (loaded from acme.rackstack.config.json, or legacy acme.defaults.json)
$script:CompanyDefaultsPath = $null             # e.g., "C:\...\acme.rackstack.config.json"
$script:Favorites = @()
$script:CommandHistory = @()
$script:MaxHistoryItems = 100
$script:iSCSISubnet = "172.16.1"
$script:CustomKMSKeys = @{}
$script:CustomAVMAKeys = @{}
$script:CustomVMTemplates = @{}
$script:CustomVMDefaults = @{}
$script:BuiltInVMTemplates = $null
$script:CustomRoleTemplates = @{}
$script:TimeZoneRegion = ""

# VM naming convention (override via rackstack.config.json VMNaming)
$script:VMNaming = @{
    SiteId       = ""
    Pattern      = "{Site}-{Prefix}{Seq}"
    SiteIdSource = "hostname"
    SiteIdRegex  = "^(\d{3,6})-"
}

# Color theme configuration (change theme here)
# Available themes: Default, Dark, Light, Matrix, Ocean
$script:ColorTheme = "Default"

# Color themes
$script:ColorThemes = @{
    "Default" = @{
        Success  = 'Green'
        Warning  = 'Yellow'
        Error    = 'Red'
        Info     = 'Cyan'
        Debug    = 'DarkGray'
        Critical = 'Magenta'
        Verbose  = 'White'
    }
    "Dark" = @{
        Success  = 'DarkGreen'
        Warning  = 'DarkYellow'
        Error    = 'DarkRed'
        Info     = 'DarkCyan'
        Debug    = 'DarkGray'
        Critical = 'DarkMagenta'
        Verbose  = 'Gray'
    }
    "Light" = @{
        Success  = 'Green'
        Warning  = 'Yellow'
        Error    = 'Red'
        Info     = 'Blue'
        Debug    = 'Gray'
        Critical = 'Magenta'
        Verbose  = 'Black'
    }
    "Matrix" = @{
        Success  = 'Green'
        Warning  = 'DarkGreen'
        Error    = 'Red'
        Info     = 'Green'
        Debug    = 'DarkGreen'
        Critical = 'Green'
        Verbose  = 'DarkGreen'
    }
    "Ocean" = @{
        Success  = 'Cyan'
        Warning  = 'Yellow'
        Error    = 'Red'
        Info     = 'Blue'
        Debug    = 'DarkCyan'
        Critical = 'Magenta'
        Verbose  = 'White'
    }
}
#endregion
