<#
.SYNOPSIS
    Builds RackStack.exe with the C# compiler that is part of Windows.

.DESCRIPTION
    Nothing is downloaded for it. It needs Windows with Windows PowerShell 5.1, and it only
    writes the one file. Nothing gets started.

.PARAMETER Out
    Where the EXE goes.

.PARAMETER Version
    The version in the file's properties, with four parts: 1.124.0.0

.PARAMETER Script
    The script that goes inside. Without it, this builds the starter, which runs the
    RackStack.ps1 next to it.
#>
param(
    [Parameter(Mandatory = $true)][string]$Out,
    [Parameter(Mandatory = $true)][ValidatePattern('^\d+\.\d+\.\d+\.\d+$')][string]$Version,
    [string]$Script
)

$ErrorActionPreference = 'Stop'
$root = Split-Path (Split-Path $PSScriptRoot)
# The compiler and .NET don't know the folder PowerShell is in
$Out = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Out)

$csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
if (-not (Test-Path -LiteralPath $csc)) { throw "There's no C# compiler at $csc" }
$gac = Join-Path $env:WINDIR 'Microsoft.Net\assembly\GAC_MSIL'
$references = foreach ($name in 'System.Management.Automation', 'Microsoft.PowerShell.ConsoleHost') {
    $dll = Get-ChildItem -LiteralPath (Join-Path $gac $name) -Recurse -Filter "$name.dll" -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $dll) { throw "Windows PowerShell 5.1 isn't here: $name.dll is missing" }
    "/r:$($dll.FullName)"
}

# The version goes into the source, because the compiler takes it from there
$source = [System.IO.File]::ReadAllText((Join-Path $PSScriptRoot 'RackStack.Launcher.cs'))
if (-not $source.Contains('Version = "0.0.0.0"')) { throw 'The place for the version is missing in RackStack.Launcher.cs' }
$work = Join-Path ([System.IO.Path]::GetTempPath()) "rackstack-build-$([guid]::NewGuid().ToString('N'))"
$null = New-Item -Path $work -ItemType Directory
try {
    $stamped = Join-Path $work 'RackStack.Launcher.cs'
    [System.IO.File]::WriteAllText($stamped, $source.Replace('Version = "0.0.0.0"', "Version = `"$Version`""))

    $options = @(
        '/nologo', '/target:exe', '/platform:anycpu', '/optimize+', '/debug-', '/warnaserror+'
        "/win32icon:$(Join-Path $root 'RackStack.ico')"
        "/win32manifest:$(Join-Path $PSScriptRoot 'app.manifest')"
        "/out:$Out"
    )
    # RackStack.Launcher.cs looks for it under this name
    if ($Script) { $options += "/resource:$((Resolve-Path -LiteralPath $Script).ProviderPath),RackStack.ps1" }
    & $csc @options @references $stamped
    if ($LASTEXITCODE -ne 0) { throw "The compiler ended with $LASTEXITCODE" }
}
finally { Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue }

$made = Get-Item -LiteralPath $Out
if ($made.VersionInfo.FileVersion -ne $Version) { throw "The file says version $($made.VersionInfo.FileVersion), not $Version" }
if ([string]::IsNullOrWhiteSpace($made.VersionInfo.CompanyName)) { throw 'The file has no company name' }
"$($made.FullName): $([math]::Round($made.Length / 1KB)) KB, version $($made.VersionInfo.FileVersion), $($made.VersionInfo.FileDescription)"
