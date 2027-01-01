<#
.SYNOPSIS
    Starts RackStack the way it starts as administrator, without changing anything.

.DESCRIPTION
    Loads the modules the way RackStack.ps1 does and goes through the real start: an action, the batch file,
    a flag, or the menus. Before that, it replaces every command from outside RackStack that isn't a plain
    reader: the stand-in only writes its call into calls.txt and returns an object, as the real ones do.
    It doesn't start at all if one of those commands could still run for real.

    Run-Tests.ps1 starts it in a process of its own, because nearly every start ends the program. The exit
    code is the one of that start, or 9 if it ends in the menus.

    With a batch file, and where a saved file is compared with the server, the answers about the server are
    made up too, so the result is the same everywhere. A server.ps1 in the folder can change them, and
    choose something in the menus.

.PARAMETER Folder
    Stands for the folder RackStack runs from. batch_config.json and settings go in there, calls.txt comes
    out. Files inside it are written for real. If there's a RackStack.exe in it, that's the installed one.

.PARAMETER Broken
    A command that fails in this run.

.PARAMETER AsUser
    Starts it the way it starts without administrator rights.
#>
param(
    [Parameter(Mandatory=$true)][string]$Folder,
    [string]$Broken,
    [switch]$AsUser,
    [string]$Action,
    [string]$Tier = 'Standard',
    [string]$Config,
    [string]$OutputFormat = 'Console',
    [string]$OutputFile,
    [switch]$Silent,
    [switch]$Quiet,
    [switch]$Stream,
    [string]$StartIn,
    [switch]$Version,
    [switch]$ListActions
)

# Started from PowerShell 7, this would look for its modules in the wrong place.
$env:PSModulePath = [Environment]::GetEnvironmentVariable('PSModulePath', 'Machine')

# A short name in it (RUNNER~1) wouldn't match the full one that Windows gives back
$Folder = [System.IO.Path]::GetFullPath($Folder)

# Saved sessions, favorites, and reports of whoever runs this stay out of it
$env:USERPROFILE = $Folder

$root = Split-Path -Parent $PSScriptRoot
$given = @($PSBoundParameters.Keys)
$script:ModuleRoot = $Folder

# Stand-ins get called from everywhere, and a plain $Folder would be the one of whoever calls them
$script:testFolder = $Folder
$script:testBroken = $Broken
$script:testCalls = Join-Path $Folder 'calls.txt'
$script:testDone = @{}

# The modules, in the order of RackStack.ps1
$order = [regex]::Matches((Get-Content -LiteralPath "$root\RackStack.ps1" -Raw), '(?m)^\s+"(\d\d-[\w.-]+\.ps1)"') | ForEach-Object { $_.Groups[1].Value }
foreach ($module in $order) { . "$root\Modules\$module" }
# In the real thing, these are the parameters of the same script
$script:CLIGiven = $given
# Not the settings of whoever runs this
$script:DefaultsPath = Join-Path $Folder 'rackstack.config.json'
$script:TempPath = $Folder
$script:ScriptPath = Join-Path $Folder 'RackStack.exe'

# Every command from outside that they use, unless it only reads
$reads = '^((Get|Test|Write|Select|Where|ForEach|Sort|Measure|ConvertTo|ConvertFrom|Join|Split|Compare|Group|Resolve)-\w+|Format-(Table|List|Wide|Custom|Hex)|Add-Member|Add-Type|Set-Variable|New-Variable|Out-Null|Out-String|Out-Host|Import-Module)$'
$own = @{}
$outside = @{ 'Write-EventLog' = $true; 'Write-VolumeCache' = $true; 'Test-Cluster' = $true }
foreach ($module in $order) {
    $ast = [System.Management.Automation.Language.Parser]::ParseFile("$root\Modules\$module", [ref]$null, [ref]$null)
    foreach ($node in $ast.FindAll({ $args[0] -is [System.Management.Automation.Language.CommandAst] -or $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) {
        if ($node -is [System.Management.Automation.Language.FunctionDefinitionAst]) { $own[$node.Name] = $true; continue }
        $name = $node.GetCommandName()
        if ($name -and $name -match '^([\w.]+\\)?[\w.-]+$' -and ($name -replace '^.*\\') -notmatch $reads) { $outside[$name] = $true }
    }
}
function Add-Call {
    param([string]$Name, $With)
    $Name = $Name -replace '^stand-in\.'
    $line = "$Name $With" -replace '\s+', ' '
    [System.IO.File]::AppendAllText($script:testCalls, $line.Substring(0, [Math]::Min(1000, $line.Length)) + "`r`n")
    $script:testDone[$Name] = $true
    $global:LASTEXITCODE = 0
    if ($Name -eq $script:testBroken) { throw "$Name is broken in this test" }
}
$script:testWriters = '^(Out-File|(Set|Add|Clear)-Content|(New|Move|Copy|Remove|Rename)-Item)$'
$stub = {
    $name = $MyInvocation.MyCommand.Name -replace '^stand-in\.'
    Add-Call $name $args
    if ($name -match $script:testWriters) {
        # The first path is the one that changes, and both have to be in the folder
        $paths = @($args | Where-Object { $_ -is [string] -and $_ -match '^([A-Za-z]:|\\\\|HK)' })
        if ($paths -and -not ($paths | Where-Object { -not $_.StartsWith("$script:testFolder\") })) {
            $real = Microsoft.PowerShell.Core\Get-Command $name -CommandType Cmdlet
            if ($MyInvocation.ExpectingInput) { $input | & $real @args } else { & $real @args }
        }
        return
    }
    # Setting an address or installing a role returns something
    if ($name -notmatch '-ItemProperty$') { [pscustomobject]@{ ReturnedBy = $name } }
}
# With the module's name in front, it's the one from Windows, even if RackStack has one of the same name
$outside = @($outside.Keys | Where-Object { -not $own[$_] })
foreach ($name in $outside) { if ($name -notmatch '\\') { Microsoft.PowerShell.Management\Set-Item -Path "function:$name" -Value $stub } }
# Windows Update and the recycle bin are COM objects
function New-Object {
    # Not with -contains: $true equals every text
    if ($args | Where-Object { $_ -is [string] -and $_ -eq '-ComObject' }) { Add-Call 'New-Object' $args; throw 'No COM objects in this test' }
    Microsoft.PowerShell.Utility\New-Object @args
}

$server = Join-Path $Folder 'server.ps1'
if ($Action -in 'Batch', 'DriftCheck', 'Remediate' -or (Test-Path -LiteralPath (Join-Path $Folder 'batch_config.json')) -or (Test-Path -LiteralPath $server)) {
    # A server that has nothing set up yet
    function Get-Answer { param([hashtable]$Of) [pscustomobject]$Of }
    function Import-Module { Add-Call 'Import-Module' $args }
    function Get-TimeZone { Get-Answer @{ Id = 'UTC' } }
    function Get-ItemProperty { if ("$args" -notmatch 'Policies') { Get-Answer @{ fDenyTSConnections = 1 } } }
    function Get-Service { if ("$args" -match 'WinRM') { Get-Answer @{ Name = 'WinRM'; Status = 'Stopped' } } }
    function Get-NetAdapter { Get-Answer @{ Name = 'Test NIC'; Status = 'Up'; InterfaceDescription = 'Test NIC' } }
    function Get-NetIPAddress { }
    function Get-NetRoute { }
    function Get-DnsClientServerAddress { Get-Answer @{ ServerAddresses = @() } }
    function Get-LocalGroup { Get-Answer @{ Name = 'Administrators' } }
    function Get-LocalUser { if ($args -contains 'Administrator' -or $script:testDone['New-LocalUser']) { Get-Answer @{ Name = 'Somebody'; Enabled = $true } } }
    function Get-Credential { New-Object System.Management.Automation.PSCredential('CORP\admin', (ConvertTo-SecureString 'x' -AsPlainText -Force)) }
    function Get-WindowsFeature { Get-Answer @{ Name = 'Some-Feature'; Installed = $false } }
    function Get-CimInstance { Get-Answer @{ PartOfDomain = $false; DomainRole = 2; Domain = 'WORKGROUP'; Caption = 'Windows Server 2022'; ProductType = 3; BuildNumber = '20348' } }
    function Get-Volume { }
    function Get-VMHost { Get-Answer @{ Name = 'HOST' } }
    function Get-VMSwitch { if ($script:testDone['New-VMSwitch']) { Get-Answer @{ Name = 'LAN-SET'; SwitchType = 'External' } } }
    function Get-VMNetworkAdapter { Get-Answer @{ Name = 'LAN-SET' } }
    function Get-MpPreference { Get-Answer @{ ExclusionPath = @() } }
    function Test-WindowsServer { $true }
    function Test-HyperVInstalled { $false }
    function Test-FailoverClusteringInstalled { $false }
    function Test-MPIOInstalled { [bool]$script:testDone['Install-WindowsFeature'] -and $script:askedForMpio; $script:askedForMpio = $true }
    function Get-FirewallState { @{ Domain = 'Enabled'; Private = 'Enabled'; Public = 'Enabled' } }
    function Get-CurrentPowerPlan { @{ Name = 'Balanced'; Guid = '381b4222-f694-41f0-9685-ff5bb260df2e' } }
    function Test-AdapterInternetConnectivity { foreach ($i in 1..3) { Get-Answer @{ Name = "NIC$i"; HasInternet = ($i -eq 1); Adapter = (Get-Answer @{ Name = "NIC$i" }) } } }
    function Test-iSCSICabling { @{ Valid = $true; AdapterA = 'NIC2'; AdapterB = 'NIC3' } }
    function Test-AgentInstallerConfigured { $true }
    function Get-Cluster { Get-Answer @{ Name = 'CLUSTER1' } }
    function Get-ClusterNode { param($Name) (Get-Answer @{ Name = 'HOST1'; State = 'Up' }), (Get-Answer @{ Name = 'HOST2'; State = 'Down' }) | Where-Object { -not $Name -or $_.Name -eq $Name } }
    function Get-ClusterQuorum { Get-Answer @{ QuorumType = 'Majority' } }
    function Get-ClusterSharedVolume { }
    function Get-ClusterNetwork { Get-Answer @{ Name = 'Cluster'; State = 'Up' } }
    function Invoke-WithTimeout { param($ScriptBlock) @{ TimedOut = $false; Result = (& $ScriptBlock) } }
}
# These have a window, jobs, downloads, or files of their own
foreach ($name in 'Initialize-ConsoleWindow', 'Start-ScriptTranscript', 'Stop-ScriptTranscript', 'Install-Agent', 'Add-CLIActionHistoryEntry', 'Test-StartupUpdateCheck') {
    Microsoft.PowerShell.Management\Set-Item -Path "function:$name" -Value { Add-Call $MyInvocation.MyCommand.Name $args }
}
function Get-RackStackSecureStateDir { Join-Path $script:testFolder 'state' }
function Get-InstalledExePath { if (Test-Path -LiteralPath $script:ScriptPath) { $script:ScriptPath } }
function Get-ProtectedDirectory { $script:testFolder }
function New-ProtectedFilePath { Join-Path $script:testFolder 'protected' }
# Not the lock of a real installer on this computer, and not the one of the other starts
$PSDefaultParameterValues = @{ 'Invoke-WithUpdateLock:LockName' = "Local\rackstack-test-$PID" }
function Install-WindowsUpdates { Add-Call 'Install-WindowsUpdates'; $script:LastWindowsUpdateStatus = 'Success' }
# Waits, but never long
function Start-Sleep {
    param([Parameter(Position = 0)][double]$Seconds, [int]$Milliseconds)
    Microsoft.PowerShell.Utility\Start-Sleep -Milliseconds ([Math]::Min(1000, $Seconds * 1000 + $Milliseconds))
}
# The menus, and a question somebody would have to answer
Microsoft.PowerShell.Management\Set-Item -Path 'function:Start-Show-Mainmenu' -Value { Add-Call 'Start-Show-Mainmenu'; [Environment]::Exit(9) }
function Read-Host {
    param([Parameter(Position = 0)]$Prompt, [switch]$AsSecureString)
    Add-Call 'Read-Host' $Prompt
    if ($AsSecureString) { ConvertTo-SecureString 'y' -AsPlainText -Force } else { 'y' }
}
# What this one test needs to be different
if (Test-Path -LiteralPath $server) { . $server }

# When a module gets loaded, its functions take the place of all others with the same name, and Windows loads
# one by itself as soon as something reads with it. Get-ScheduledTask, for example, would bring back the real
# Disable-ScheduledTask. Nothing takes the place of an alias, so that's what the names are from here on.
$standIns = @{}
foreach ($function in Get-ChildItem -Path function:) { if ($function.ScriptBlock.File -in $PSCommandPath, $server) { $standIns[$function.Name] = $function.ScriptBlock } }
foreach ($name in $outside -match '\\') { $standIns[$name] = $stub }
foreach ($name in $standIns.Keys) {
    $function = "stand-in.$($name -replace '^.*\\')"
    if ($name -notmatch '\\' -or -not (Test-Path -LiteralPath "function:$function")) { Microsoft.PowerShell.Management\Set-Item -Path "function:$function" -Value $standIns[$name] }
    Microsoft.PowerShell.Utility\Set-Alias -Name $name -Value $function -Scope Global
}
# Asked the way PowerShell itself looks for a command it's about to run
$real = @($outside | Where-Object { $ExecutionContext.InvokeCommand.GetCommand($_, 'All').CommandType -ne 'Alias' })
if ($real -or $outside.Count -lt 200) { throw "These would run for real: $($real -join ', ')" }

# What Assert-Elevation does, with an answer in place of its question whether this is an administrator
$elevation = (Get-Command Assert-Elevation).ScriptBlock.Ast.Body
$question = $elevation.Find({ $args[0] -is [System.Management.Automation.Language.InvokeMemberExpressionAst] -and "$($args[0].Member)" -eq 'IsInRole' }, $true)
$at = $question.Extent.StartOffset - $elevation.Extent.StartOffset
$start = $elevation.Extent.Text.Remove($at, $question.Extent.Text.Length).Insert($at, "`$$(-not $AsUser)")
try { . ([scriptblock]::Create($start.Trim().TrimStart('{').TrimEnd('}'))) }
finally {
    # Whoever calls RackStack from a window or from a script goes on in the same PowerShell
    if ($env:RACKSTACK_ASKED) { Add-Call 'Left-Behind' 'RACKSTACK_ASKED' }
    $transcript = @((Get-Content -LiteralPath $script:testCalls -ErrorAction SilentlyContinue) -match '^(Start|Stop)-ScriptTranscript')[-1]
    if ($transcript -like 'Start*') { Add-Call 'Left-Behind' 'a transcript that goes on' }
    if ($OutputFile -and (Test-Path -LiteralPath $OutputFile)) {
        try { [System.IO.File]::Open((Resolve-Path -LiteralPath $OutputFile).ProviderPath, 'Open', 'ReadWrite', 'None').Dispose() }
        catch { Add-Call 'Left-Behind' "$OutputFile, still open" }
    }
}
exit 9
