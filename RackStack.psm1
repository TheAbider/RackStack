# RackStack PowerShell module: thin cmdlet wrappers around RackStack.exe.
# The EXE is downloaded separately from https://github.com/TheAbider/RackStack/releases
# or via Install-RackStack.ps1 -Install. This module locates it via (in priority order):
#   1. $env:RACKSTACK_EXE
#   2. HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\RackStack InstallLocation
#   3. Get-Command RackStack on PATH

function Get-RackStackExePath {
    <#
    .SYNOPSIS
    Finds the installed RackStack.exe.
    .DESCRIPTION
    Returns the full path to RackStack.exe. It looks at the environment variable RACKSTACK_EXE first, then at
    the entry under installed programs, then on the PATH. If it isn't in any of them, you get an error that says
    how to install it or how to set the variable.
    .EXAMPLE
    Get-RackStackExePath

    Shows where RackStack.exe is.
    #>
    [CmdletBinding()] param()
    if ($env:RACKSTACK_EXE -and (Test-Path -LiteralPath $env:RACKSTACK_EXE)) { return $env:RACKSTACK_EXE }
    $regKey = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\RackStack'
    if (Test-Path -LiteralPath $regKey) {
        $loc = (Get-ItemProperty -Path $regKey -ErrorAction SilentlyContinue).InstallLocation
        if ($loc) {
            $candidate = Join-Path $loc 'RackStack.exe'
            if (Test-Path -LiteralPath $candidate) { return $candidate }
        }
    }
    $cmd = Get-Command 'RackStack' -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($cmd -and $cmd.Source) { return $cmd.Source }
    throw "There's no RackStack.exe here. https://github.com/TheAbider/RackStack#install says how to install it. If you have it in a folder of your own, put its path into `$env:RACKSTACK_EXE or add the folder to PATH."
}

function Test-RackStackInstalled {
    <#
    .SYNOPSIS
    Says whether RackStack.exe can be found on this machine.
    .DESCRIPTION
    Returns $true or $false. It looks in the same places as Get-RackStackExePath, but never gives an error.
    .EXAMPLE
    if (-not (Test-RackStackInstalled)) { throw 'Install RackStack first.' }

    Stops a script on a machine without RackStack.
    #>
    [CmdletBinding()] param()
    try { $null = Get-RackStackExePath; return $true } catch { return $false }
}

function Get-RackStackVersion {
    <#
    .SYNOPSIS
    Returns the installed version, or the latest published one.
    .DESCRIPTION
    Asks RackStack.exe for its version. With -Remote it asks GitHub for the latest release instead, and
    RackStack doesn't have to be installed for that.
    .PARAMETER Remote
    Returns the latest version published on GitHub.
    .EXAMPLE
    Get-RackStackVersion

    Returns the installed version, for example 1.123.1.
    .EXAMPLE
    Get-RackStackVersion -Remote

    Returns the latest version there is.
    #>
    [CmdletBinding()] param([switch]$Remote)
    if ($Remote) {
        [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
        $r = Invoke-RestMethod -Uri 'https://api.github.com/repos/TheAbider/RackStack/releases/latest' -Headers @{ 'User-Agent' = 'RackStack-PSGallery' } -UseBasicParsing -TimeoutSec 15 -ErrorAction Stop
        return ([string]$r.tag_name -replace '^v', '')
    }
    $exe = Get-RackStackExePath
    $raw = (& $exe -Version 2>$null | Out-String).Trim()
    if ($raw -match '\bv?(\d+\.\d+\.\d+)') { return $Matches[1] }
    return $raw
}

function Get-RackStackActionList {
    <#
    .SYNOPSIS
    Lists the CLI actions of the installed RackStack.exe.
    .DESCRIPTION
    Returns an object for each action, with its name (Action) and what it does (Description).
    .EXAMPLE
    Get-RackStackActionList | Where-Object Action -like '*Backup*'

    Finds the actions that have to do with backups.
    #>
    [CmdletBinding()] param()
    $exe = Get-RackStackExePath
    $raw = (& $exe -ListActions -OutputFormat JSON -Quiet 2>$null | Out-String)
    if ($raw -and $raw.Trim().StartsWith('[')) {
        return (ConvertFrom-Json -InputObject $raw)
    }
    return @()
}

function Invoke-RackStackAction {
    <#
    .SYNOPSIS
    Runs a CLI action of RackStack and returns what it says.
    .DESCRIPTION
    Runs RackStack.exe with -Action. With -OutputFormat JSON you get objects instead of text, and with -Stream
    an array of events. The exit code is in $LASTEXITCODE afterwards.
    .PARAMETER Name
    The name of the action. Get-RackStackActionList has all of them.
    .PARAMETER Tier
    Light, Standard, or Aggressive for Cleanup and Debloat. Register, Unregister, or Status for ScheduledExport,
    Save or Status for Baseline, and Watch, Diff, or Test for Alert.
    .PARAMETER Config
    The action's own setting, such as a path, a port, or a number.
    .PARAMETER OutputFormat
    Console for text, or JSON for objects.
    .PARAMETER Silent
    Asks nothing, for scripts that nobody watches. Every question gets its default answer, which is often no.
    .PARAMETER Quiet
    Leaves out the banner and the boxes.
    .PARAMETER Stream
    Returns events while the action runs instead of one summary, for actions that support it.
    .PARAMETER OutputFile
    Also saves the output to this file.
    .EXAMPLE
    Invoke-RackStackAction SelfTest -OutputFormat JSON

    Runs the self-test and returns its result as an object.
    .EXAMPLE
    Invoke-RackStackAction Batch -Config C:\configs\prod.json -Silent -OutputFormat JSON -Stream

    Sets up a server from a file without asking anything, and returns an event for each step.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory, Position = 0)][string]$Name,
        [ValidateSet('Light', 'Standard', 'Aggressive', 'Register', 'Unregister', 'Status', 'Save', 'Watch', 'Diff', 'Test')][string]$Tier,
        [string]$Config,
        [ValidateSet('Console', 'JSON')][string]$OutputFormat = 'Console',
        [switch]$Silent,
        [switch]$Quiet,
        [switch]$Stream,
        [string]$OutputFile
    )
    $exe = Get-RackStackExePath
    $exeArgs = @('-Action', $Name)
    if ($Tier) { $exeArgs += @('-Tier', $Tier) }
    if ($Config) { $exeArgs += @('-Config', $Config) }
    if ($OutputFormat) { $exeArgs += @('-OutputFormat', $OutputFormat) }
    if ($Silent) { $exeArgs += '-Silent' }
    if ($Quiet) { $exeArgs += '-Quiet' }
    if ($Stream) { $exeArgs += '-Stream' }
    if ($OutputFile) { $exeArgs += @('-OutputFile', $OutputFile) }

    Write-Verbose "Invoking: $exe $($exeArgs -join ' ')"
    $raw = & $exe @exeArgs
    $rawText = ($raw | Out-String)

    if ($OutputFormat -eq 'JSON') {
        if ($Stream) {
            $events = @()
            foreach ($line in ($rawText -split "`r?`n")) {
                $trimmed = $line.Trim()
                if ($trimmed.StartsWith('{')) {
                    try { $events += (ConvertFrom-Json -InputObject $trimmed -ErrorAction Stop) } catch { }
                }
            }
            return $events
        }
        try {
            return (ConvertFrom-Json -InputObject $rawText -ErrorAction Stop)
        } catch {
            Write-Warning "Could not parse JSON output; returning raw text."
            return $rawText
        }
    }
    return $rawText
}

function Update-RackStack {
    <#
    .SYNOPSIS
    Updates the installed RackStack.exe.
    .DESCRIPTION
    Runs the UpdateSelf action. RackStack must have been installed with Install-RackStack.ps1 -Install, and
    you need administrator rights.
    .PARAMETER Quiet
    Leaves out the banner and the boxes.
    .EXAMPLE
    if ((Test-RackStackUpdate).UpdateAvailable) { Update-RackStack }

    Updates only if there's something newer.
    #>
    [CmdletBinding()] param([switch]$Quiet)
    if ($Quiet) { return Invoke-RackStackAction -Name UpdateSelf -OutputFormat JSON -Quiet }
    return Invoke-RackStackAction -Name UpdateSelf -OutputFormat JSON
}

function Test-RackStackUpdate {
    <#
    .SYNOPSIS
    Says whether there's a newer version of RackStack.
    .DESCRIPTION
    Runs the CheckForUpdate action and returns its result. UpdateAvailable is $true or $false, and Status is
    up-to-date, update-available, or ahead-of-release.
    .EXAMPLE
    (Test-RackStackUpdate).UpdateAvailable

    Returns $true if there's a newer version.
    #>
    [CmdletBinding()] param()
    return Invoke-RackStackAction -Name CheckForUpdate -OutputFormat JSON -Quiet
}

function Invoke-RackStackSelfTest {
    <#
    .SYNOPSIS
    Runs RackStack's self-test.
    .DESCRIPTION
    Returns its result as an object. Success is $true if every check passed, and Checks has each of them with
    Name, Passed, and Detail.
    .EXAMPLE
    (Invoke-RackStackSelfTest).Checks | Where-Object { -not $_.Passed }

    Shows only the checks that failed.
    #>
    [CmdletBinding()] param()
    return Invoke-RackStackAction -Name SelfTest -OutputFormat JSON -Quiet
}

function Export-RackStackLogs {
    <#
    .SYNOPSIS
    Packs the logs, the session, and facts about the machine into a zip for support.
    .DESCRIPTION
    Runs the ExportLogs action and returns the path of the zip.
    .PARAMETER OutputDirectory
    Where the zip goes. Without it, that's the TempPath from the settings.
    .EXAMPLE
    Export-RackStackLogs -OutputDirectory C:\Support

    Leaves the zip in C:\Support and returns its path.
    .OUTPUTS
    System.String. The path of the zip.
    #>
    [CmdletBinding()] param([string]$OutputDirectory)
    $result = if ($OutputDirectory) {
        Invoke-RackStackAction -Name ExportLogs -Config $OutputDirectory -OutputFormat JSON -Quiet
    } else {
        Invoke-RackStackAction -Name ExportLogs -OutputFormat JSON -Quiet
    }
    if ($result -and $result.ZipPath) { return $result.ZipPath }
    return $result
}

Export-ModuleMember -Function @(
    'Get-RackStackExePath'
    'Test-RackStackInstalled'
    'Get-RackStackVersion'
    'Test-RackStackUpdate'
    'Invoke-RackStackAction'
    'Update-RackStack'
    'Invoke-RackStackSelfTest'
    'Export-RackStackLogs'
    'Get-RackStackActionList'
)
