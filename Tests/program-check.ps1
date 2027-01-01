<#
.SYNOPSIS
    Starts the finished programs the way people start them: the EXE, and the one in RackStack.zip.

.DESCRIPTION
    The other tests load the modules, or start the EXE with a small script inside. This one runs the real
    thing, so it only works on a computer of GitHub Actions. It asks for the version and the list of
    actions, runs one action that only reads, and one that doesn't exist.

.PARAMETER Exe
    RackStack.exe with the script inside.

.PARAMETER Zip
    RackStack.zip.
#>
param(
    [Parameter(Mandatory = $true)][string]$Exe,
    [Parameter(Mandatory = $true)][string]$Zip
)

$ErrorActionPreference = 'Stop'
if ($env:GITHUB_ACTIONS -ne 'true') { throw 'This starts RackStack for real, so it only runs on GitHub Actions.' }

$failed = 0
function Write-Check {
    param([string]$Name, [bool]$Passed, [string]$Detail)
    if ($Passed) { Write-Host "[PASS] $Name" -ForegroundColor Green; return }
    $script:failed++
    Write-Host "[FAIL] $Name" -ForegroundColor Red
    Write-Host "       $Detail" -ForegroundColor Red
}

# Each in a folder of its own, as after a download
$work = Join-Path ([System.IO.Path]::GetTempPath()) "rackstack-check-$([guid]::NewGuid().ToString('N').Substring(0, 8))"
$null = New-Item -Path "$work\one file", "$work\zip" -ItemType Directory -Force
Copy-Item -LiteralPath $Exe -Destination "$work\one file\RackStack.exe"
Expand-Archive -LiteralPath $Zip -DestinationPath "$work\zip"

$root = Split-Path $PSScriptRoot
$version = [regex]::Match((Get-Content -LiteralPath "$root\Header.ps1" -Raw), '(?m)^\.VERSION\s*\r?\n\s+(\d+\.\d+\.\d+)').Groups[1].Value
$files = @(Get-ChildItem -LiteralPath "$work\zip" -Recurse -File | ForEach-Object { $_.FullName.Substring("$work\zip\".Length) } | Sort-Object)
Write-Check 'RackStack.zip: has these files and no others' (($files -join ', ') -eq 'LICENSE, rackstack.config.example.json, RackStack.exe, RackStack.ps1') ($files -join ', ')
$script = Get-ChildItem -Path "$root\builds\RackStack v$version.ps1"
Write-Check 'RackStack.zip: the script is the one of this version' ((Get-FileHash -LiteralPath "$work\zip\RackStack.ps1").Hash -eq (Get-FileHash -LiteralPath $script.FullName).Hash)

foreach ($form in 'one file', 'zip') {
    $program = "$work\$form\RackStack.exe"
    $run = {
        $text = (& $program @args 2>&1 | ForEach-Object { "$_" }) -join "`n"
        $json = try { $text | ConvertFrom-Json -ErrorAction Stop } catch { $null }
        [pscustomobject]@{ Text = $text; Code = $LASTEXITCODE; Json = $json; Told = "exit code $LASTEXITCODE, $($text -replace '^((?s).{600}).*$', '$1...')" }
    }

    $said = & $run -Version
    Write-Check "$form`: says its version" ($said.Code -eq 0 -and $said.Text -match "v$([regex]::Escape($version))\s*$") $said.Told
    $said = & $run -ListActions -OutputFormat JSON
    $actions = @($said.Json | ForEach-Object { $_.Action })
    Write-Check "$form`: lists its actions ($($actions.Count))" ($said.Code -eq 0 -and $actions.Count -ge 200 -and $actions -contains 'Uptime') $said.Told
    $said = & $run -Action Uptime -Silent -OutputFormat JSON
    Write-Check "$form`: runs an action" ($said.Code -eq 0 -and $said.Json.Action -eq 'Uptime' -and $said.Json.Version -eq $version) $said.Told
    $said = & $run -Action NoSuchAction -Silent
    Write-Check "$form`: an action that doesn't exist ends with exit code 1" ($said.Code -eq 1) $said.Told
}

# The script in a window that stays open, or in somebody's own script: nothing of it goes on afterwards.
# What RackStack shows comes out of that window too, so the answers start with a mark.
$twice = @"
foreach (`$i in 1, 2) { `$null = & '$work\zip\RackStack.ps1' -Action Uptime -Silent -OutputFile '$work\out.txt'; "> exit code `$LASTEXITCODE" }
try { `$null = Stop-Transcript; '> the transcript goes on' } catch { '> no transcript' }
try { [System.IO.File]::Open('$work\out.txt', 'Open', 'ReadWrite', 'None').Dispose(); '> the file is closed' } catch { '> the file is open' }
"@
$said = @(& "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy Bypass -EncodedCommand ([Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($twice))))
$told = @($said | Where-Object { "$_".StartsWith('> ') } | ForEach-Object { "$_".Substring(2) }) -join ', '
Write-Check 'RackStack.ps1: twice in the same window, and nothing of it stays behind' ($told -eq 'exit code 0, exit code 0, no transcript, the file is closed') "$told; the end of the rest: $(($said | Select-Object -Last 12) -join ', ')"

Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue
if ($failed) { Write-Host "$failed failed"; exit 1 }
exit 0
