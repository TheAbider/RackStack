<#
.SYNOPSIS
    Installs RackStack with Chocolatey, Scoop, winget, or Install-RackStack.ps1, and removes it again.

.DESCRIPTION
    It uses the files in dist/ and fills in what a release fills in, so a mistake in them shows up here
    and not at the next release. The EXE is the real one. Its script is a small one that only says where it
    is, and the versions come from a web server on this computer.

    Up to 1.123.2, a package had one EXE with the script inside. Everybody who has one of those gets
    RackStack.zip with the next update, so the first version here is made with the files of 1.123.2.

    Install-RackStack.ps1 is different: it always takes the latest release from GitHub, and everybody gets
    that script from the master branch. So this shows that a change in it works with the release that's out.

    This really installs things, so it only works on a computer of GitHub Actions.

.PARAMETER With
    Chocolatey, Scoop, winget, or Installer for Install-RackStack.ps1.
#>
param([Parameter(Mandatory = $true)][ValidateSet('Chocolatey', 'Scoop', 'winget', 'Installer')][string]$With)

$ErrorActionPreference = 'Stop'
if ($env:GITHUB_ACTIONS -ne 'true') { throw 'This installs programs, so it only runs on GitHub Actions.' }

$root = Split-Path $PSScriptRoot
$work = Join-Path $env:RUNNER_TEMP "packages-$With"
$null = New-Item -Path $work -ItemType Directory -Force
$from = 'https://github.com/TheAbider/RackStack/releases/download'
$here = 'http://127.0.0.1:8123'

$failed = 0
function Write-Check {
    param([string]$Name, [bool]$Passed, $Detail)
    if ($Passed) { Write-Host "[PASS] ${With}: $Name" -ForegroundColor Green; return }
    $script:failed++
    Write-Host "[FAIL] ${With}: $Name" -ForegroundColor Red
    Write-Host "       $(@($Detail) -join "`n       ")" -ForegroundColor Red
}

# As in a new window: the PATH as it is now
function Get-RackStackCommand {
    $env:PATH = (@([Environment]::GetEnvironmentVariable('PATH', 'Machine'), [Environment]::GetEnvironmentVariable('PATH', 'User'), "$env:USERPROFILE\scoop\shims") -join ';')
    Get-Command RackStack.exe -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
}

if ($With -eq 'Installer') {
    $entry = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\RackStack'
    # In Windows PowerShell, because that's where people run it
    $run = {
        $text = (powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$root\Install-RackStack.ps1" @args 2>&1 | ForEach-Object { "$_" }) -join "`n"
        Write-Host $text
        [pscustomobject]@{ Code = $LASTEXITCODE; Text = $text }
    }

    Write-Host "== Install"
    $said = & $run -Install
    $listed = "$((Get-ItemProperty -Path $entry -ErrorAction SilentlyContinue).DisplayVersion)"
    Write-Check "it installs the latest release ($listed), and Windows lists it" ($said.Code -eq 0 -and $listed -match '^\d+\.\d+\.\d+$') "exit code $($said.Code), listed: $listed"
    $command = Get-RackStackCommand
    $version = if ($command) { (& $command.Source -Version 2>&1 | Out-String).Trim() }
    Write-Check 'RackStack starts after installing' ($listed -and "$version" -match "v$([regex]::Escape($listed))$") "$($command.Source) says: $version"

    Write-Host "== Install it again"
    $said = & $run -Install
    Write-Check 'the second time it downloads nothing' ($said.Code -eq 0 -and $said.Text -match 'Already downloaded') "exit code $($said.Code)"

    Write-Host "== Run an action without installing"
    $said = & $run -Action Uptime -Silent
    Write-Check 'it runs an action and ends with its exit code' ($said.Code -eq 0 -and $said.Text -match 'uptime') "exit code $($said.Code)"
    $said = & $run -Action NoSuchAction -Silent
    Write-Check "an action that doesn't exist ends with exit code 1" ($said.Code -eq 1) "exit code $($said.Code)"

    Write-Host "== Remove"
    $said = & $run -Uninstall
    $left = @(Get-RackStackCommand; Get-Item -Path $entry, "$env:ProgramFiles\RackStack" -ErrorAction SilentlyContinue)
    Write-Check 'after removing it, nothing is left in Program Files and under Apps' ($said.Code -eq 0 -and $left.Count -eq 0) "exit code $($said.Code), left: $($left -join ', ')"
    if ($failed) { Write-Host "$failed failed"; exit 1 }
    exit 0
}

# What the release page would have: 1.0.0 is from before RackStack.zip
git -C $root fetch --quiet --depth 1 origin refs/tags/v1.123.2:refs/tags/v1.123.2
foreach ($version in '1.0.0', '2.0.0', '3.0.0') {
    $folder = "$work\files\v$version"
    $null = New-Item -Path "$work\pack $version", $folder -ItemType Directory -Force
    # RackStack finds its folder the same way, and its settings are in there
    Set-Content -LiteralPath "$work\pack $version\RackStack.ps1" -Encoding utf8 -Value @"
param([string]`$Action, [switch]`$Version)
if (`$Action) { exit 7 }
'RackStack v$version in ' + [IO.Path]::GetDirectoryName([Diagnostics.Process]::GetCurrentProcess().MainModule.FileName)
"@
    if ($version -eq '1.0.0') {
        & "$root\dist\launcher\Build-Launcher.ps1" -Out "$folder\RackStack.exe" -Version '1.0.0.0' -Script "$work\pack $version\RackStack.ps1" | Out-Null
        continue
    }
    & "$root\dist\launcher\Build-Launcher.ps1" -Out "$work\pack $version\RackStack.exe" -Version '2027.1.1.0' | Out-Null
    Copy-Item "$root\rackstack.config.example.json", "$root\LICENSE" "$work\pack $version"
    Compress-Archive -Path "$work\pack $version\*" -DestinationPath "$folder\RackStack.zip" -Force
}
$server = Start-Process python -ArgumentList "-m http.server 8123 --bind 127.0.0.1 --directory `"$work\files`"" -PassThru -WindowStyle Hidden
function Get-PackageHash { param($Version) (Get-ChildItem "$work\files\v$Version" | Get-FileHash -Algorithm SHA256).Hash.ToLower() }

switch ($With) {
    'Chocolatey' {
        # Installs and updates, with the same replacements as in ci.yml
        $install = {
            param($Version)
            $package = "$work\package $Version"
            Copy-Item -LiteralPath "$root\dist\chocolatey" -Destination $package -Recurse
            if ($Version -eq '1.0.0') {
                foreach ($file in 'rackstack.nuspec', 'tools/chocolateyinstall.ps1', 'tools/chocolateyuninstall.ps1') { git -C $root show "v1.123.2:dist/chocolatey/$file" | Set-Content "$package\$file" }
            }
            (Get-Content "$package\rackstack.nuspec" -Raw) -replace '<version>0\.0\.0</version>', "<version>$Version</version>" | Set-Content "$package\rackstack.nuspec"
            (Get-Content "$package\tools\chocolateyinstall.ps1" -Raw) -replace '__VERSION__', $Version -replace '__CHECKSUM_SHA256__', (Get-PackageHash $Version) -replace [regex]::Escape($from), $here |
                Set-Content "$package\tools\chocolateyinstall.ps1"
            Push-Location $package
            choco pack rackstack.nuspec --limit-output
            choco upgrade rackstack --source $package --yes --no-progress
            Pop-Location
        }
        $remove = { choco uninstall rackstack --yes }
    }
    'Scoop' {
        Invoke-RestMethod https://get.scoop.sh -OutFile "$work\scoop.ps1"
        & "$work\scoop.ps1" -RunAsAdmin
        $env:PATH = "$env:USERPROFILE\scoop\shims;$env:PATH"
        $install = {
            param($Version)
            $json = if ($Version -eq '1.0.0') { git -C $root show v1.123.2:dist/scoop/rackstack.json | Out-String } else { Get-Content "$root\dist\scoop\rackstack.json" -Raw }
            # The same file each time, because Scoop looks there for the new version
            $json -replace '"version": "0\.0\.0"', "`"version`": `"$Version`"" -replace '/v0\.0\.0/', "/v$Version/" -replace '"0{64}"', "`"$(Get-PackageHash $Version)`"" -replace [regex]::Escape($from), $here |
                Set-Content "$work\rackstack.json"
            if ($Version -eq '1.0.0') { scoop install "$work\rackstack.json" } else { scoop update rackstack }
        }
        $remove = { scoop uninstall rackstack }
    }
    'winget' {
        if (-not (Get-Command winget -ErrorAction SilentlyContinue)) {
            Install-Module Microsoft.WinGet.Client -Force -Scope CurrentUser
            Repair-WinGetPackageManager -AllUsers -Latest
            $env:PATH += ";$env:LOCALAPPDATA\Microsoft\WindowsApps"
        }
        winget --version
        winget settings --enable LocalManifestFiles
        $install = {
            param($Version)
            $manifest = "$work\manifest $Version"
            $null = New-Item -Path $manifest -ItemType Directory
            foreach ($file in Get-ChildItem "$root\dist\winget\$(if ($Version -eq '1.0.0') { '1.123.2' } else { 'template' })" -Filter *.yaml) {
                (Get-Content $file.FullName -Raw) -replace '(?m)^PackageVersion: .*$', "PackageVersion: $Version" -replace "(?m)^(\s*InstallerUrl: ).*$", "`${1}$here/v$Version/$((Get-ChildItem "$work\files\v$Version").Name)" -replace '(?m)^(\s*InstallerSha256: ).*$', "`${1}$((Get-PackageHash $Version).ToUpper())" |
                    Set-Content "$manifest\$($file.Name)"
            }
            winget validate --manifest $manifest
            $verb = if ($Version -eq '1.0.0') { 'install' } else { 'upgrade' }
            winget $verb --manifest $manifest --accept-package-agreements --accept-source-agreements --disable-interactivity
        }
        $remove = { winget uninstall --id TheAbider.RackStack --disable-interactivity }
    }
}

function Get-Answer {
    $command = Get-RackStackCommand
    if (-not $command) { return [pscustomobject]@{ Text = 'RackStack is not on the PATH'; Version = ''; Folder = '' } }
    $text = (& $command.Source -Version 2>&1 | Out-String).Trim()
    $null = $text -match '^RackStack v(\S+) in (.+)$'
    [pscustomobject]@{ Text = "$($command.Source) says: $text"; Version = "$($matches[1])"; Folder = "$($matches[2])" }
}

try {
    Write-Host "== Install 1.0.0"
    & $install '1.0.0' | Out-Host
    $first = Get-Answer
    Write-Check 'RackStack starts after installing' ($first.Version -eq '1.0.0') $first.Text
    $null = & (Get-RackStackCommand).Source -Action Something
    Write-Check 'its exit code comes back' ($LASTEXITCODE -eq 7) "exit code $LASTEXITCODE"
    if ($first.Folder) {
        Write-Host "It's in $($first.Folder):"
        Get-ChildItem -LiteralPath $first.Folder | ForEach-Object { Write-Host "  $($_.Name)" }
        Set-Content -LiteralPath "$($first.Folder)\rackstack.config.json" -Value '{ "Domain": "mine" }'
    }

    foreach ($version in '2.0.0', '3.0.0') {
        $what = if ($version -eq '2.0.0') { 'the update to RackStack.zip' } else { 'the update after that' }
        Write-Host "== Update to $version"
        & $install $version | Out-Host
        $next = Get-Answer
        Write-Check "RackStack starts after $what" ($next.Version -eq $version) $next.Text
        $settings = if ($next.Folder) { Get-Content -LiteralPath "$($next.Folder)\rackstack.config.json" -Raw -ErrorAction SilentlyContinue }
        Write-Check "$what keeps the settings" ("$settings" -match 'mine') "in $($next.Folder): $settings"
        if ($next.Folder) { Write-Host "In $($next.Folder): $((Get-ChildItem -LiteralPath $next.Folder).Name -join ', ')" }
    }

    Write-Host "== Remove"
    & $remove | Out-Host
    $left = Get-RackStackCommand
    Write-Check 'after removing it, the command is gone' (-not $left) "$($left.Source)"
}
finally { Stop-Process -Id $server.Id -ErrorAction SilentlyContinue }
if ($failed) { Write-Host "$failed failed"; exit 1 }
exit 0
