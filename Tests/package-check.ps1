<#
.SYNOPSIS
    Installs RackStack with Chocolatey, Scoop, winget, or Install-RackStack.ps1, and removes it again.

.DESCRIPTION
    First it installs 1.123.2 the way everybody has it: with the package files from then and the EXE from the
    release page, which has the script inside. Then it updates to two versions that don't exist yet, made from
    what's here: RackStack.zip with the real RackStack in it, and the package files in dist/, filled in as a
    release does it. So a mistake in them shows up here and not at the next release. Two updates, because a
    package manager can treat files differently once it has seen them. The settings have to get through both.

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

# The release people have now, and its hash
$now = '1.123.2'
$next = '1000.0.0', '1001.0.0', '1002.0.0'
git -C $root fetch --quiet --depth 1 origin "refs/tags/v${now}:refs/tags/v$now"
$hash = @{ $now = [regex]::Match((Get-Content "$root\dist\winget\$now\TheAbider.RackStack.installer.yaml" -Raw), 'InstallerSha256: (\w{64})').Groups[1].Value.ToLower() }

# What the release page would have for the next three. RackStack is the real one, and only its number is made up.
& "$root\sync-to-monolithic.ps1" | Out-Null
$script = Get-Content -Path "$root\builds\RackStack v*.ps1" -Raw
foreach ($version in $next) {
    $pack = "$work\pack $version"
    $null = New-Item -Path $pack, "$work\files\v$version" -ItemType Directory -Force
    & "$root\dist\launcher\Build-Launcher.ps1" -Out "$pack\RackStack.exe" -Version '2027.1.1.0' | Out-Null
    $script -replace '(\$script:ScriptVersion = ")[\d.]+', "`${1}$version" | Set-Content "$pack\RackStack.ps1" -Encoding utf8BOM
    Copy-Item "$root\rackstack.config.example.json", "$root\LICENSE" $pack
    Compress-Archive -Path "$pack\*" -DestinationPath "$work\files\v$version\RackStack.zip"
    $hash[$version] = (Get-FileHash "$work\files\v$version\RackStack.zip" -Algorithm SHA256).Hash.ToLower()
}
$server = Start-Process python -ArgumentList "-m http.server 8123 --bind 127.0.0.1 --directory `"$work\files`"" -PassThru -WindowStyle Hidden

# For each of them: how to install a version or update to it, how to remove it, and where RackStack is
switch ($With) {
    'Chocolatey' {
        $install = {
            param($Version)
            $package = "$work\package $Version"
            Copy-Item -LiteralPath "$root\dist\chocolatey" -Destination $package -Recurse
            if ($Version -eq $now) {
                foreach ($file in 'rackstack.nuspec', 'tools/chocolateyinstall.ps1', 'tools/chocolateyuninstall.ps1') { git -C $root show "v${now}:dist/chocolatey/$file" | Set-Content "$package\$file" }
            }
            # The same replacements as in ci.yml
            (Get-Content "$package\rackstack.nuspec" -Raw) -replace '<version>0\.0\.0</version>', "<version>$Version</version>" | Set-Content "$package\rackstack.nuspec"
            $text = (Get-Content "$package\tools\chocolateyinstall.ps1" -Raw) -replace '__VERSION__', $Version -replace '__CHECKSUM_SHA256__', $hash[$Version]
            if ($Version -ne $now) { $text = $text.Replace($from, $here) }
            $text | Set-Content "$package\tools\chocolateyinstall.ps1"
            Push-Location $package
            choco pack rackstack.nuspec --limit-output
            choco upgrade rackstack --source $package --yes --no-progress
            Pop-Location
        }
        $remove = { choco uninstall rackstack --yes }
        $folder = { "$env:ChocolateyInstall\lib\rackstack\tools" }
    }
    'Scoop' {
        Invoke-RestMethod https://get.scoop.sh -OutFile "$work\scoop.ps1"
        & "$work\scoop.ps1" -RunAsAdmin
        $env:PATH = "$env:USERPROFILE\scoop\shims;$env:PATH"
        $install = {
            param($Version)
            $json = if ($Version -eq $now) { git -C $root show "v${now}:dist/scoop/rackstack.json" | Out-String } else { (Get-Content "$root\dist\scoop\rackstack.json" -Raw).Replace($from, $here) }
            # The same file each time, because Scoop looks there for the new version
            $json -replace '"version": "0\.0\.0"', "`"version`": `"$Version`"" -replace '/v0\.0\.0/', "/v$Version/" -replace '"0{64}"', "`"$($hash[$Version])`"" | Set-Content "$work\rackstack.json"
            if ($Version -eq $now) { scoop install "$work\rackstack.json" } else { scoop update rackstack }
        }
        $remove = { scoop uninstall rackstack }
        $folder = { scoop prefix rackstack }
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
            param($Version, [string[]]$More)
            $manifest = "$root\dist\winget\$now"
            if ($Version -ne $now) {
                $manifest = "$work\manifest $Version"
                $null = New-Item -Path $manifest -ItemType Directory -Force
                foreach ($file in Get-ChildItem "$root\dist\winget\template" -Filter *.yaml) {
                    (Get-Content $file.FullName -Raw).Replace($from, $here) -replace '(?m)^PackageVersion: 0\.0\.0', "PackageVersion: $Version" -replace '/v0\.0\.0/', "/v$Version/" -replace '\b0{64}\b', $hash[$Version].ToUpper() |
                        Set-Content "$manifest\$($file.Name)"
                }
            }
            winget validate --manifest $manifest
            $verb = if ($Version -eq $now) { 'install' } else { 'upgrade' }
            winget $verb --manifest $manifest --accept-package-agreements --accept-source-agreements --disable-interactivity @More
        }
        $remove = { winget uninstall --id TheAbider.RackStack --disable-interactivity }
        # Either a link to the EXE, and RackStack looks next to that one, or its own folder
        $folder = { Split-Path (Get-RackStackCommand).Source }
    }
}

# The name comes from the settings, so this also shows whether RackStack has found them
function Get-Answer {
    $command = Get-RackStackCommand
    if (-not $command) { return 'RackStack is not on the PATH' }
    # 1.123.2 says more than that
    (& $command.Source -Version 2>&1 | Out-String).Trim() -split '\r?\n' | Select-Object -Last 1
}

try {
    Write-Host "== Install $now"
    & $install $now | Out-Host
    $said = Get-Answer
    Write-Check 'RackStack starts after installing' ($said -eq "RackStack v$now") $said
    $null = & (Get-RackStackCommand).Source -Action NoSuchAction -Silent 2>&1
    Write-Check 'its exit code comes back' ($LASTEXITCODE -eq 1) "exit code $LASTEXITCODE"
    Set-Content -LiteralPath "$(& $folder)\rackstack.config.json" -Value '{ "ToolFullName": "Mine" }'
    Set-Content -LiteralPath "$(& $folder)\acme.rackstack.config.json" -Value '{ "SupportContact": "Ours" }'
    $said = Get-Answer
    Write-Check "it uses the settings in $(& $folder)" ($said -eq "Mine v$now") $said

    foreach ($version in $next[0..1]) {
        $what = if ($version -eq $next[0]) { 'the update to RackStack.zip' } else { 'the update after that' }
        Write-Host "== Update to $version"
        & $install $version | Out-Host
        $said = Get-Answer
        Write-Check "RackStack starts after $what" ($said -match "v$version$") $said
        $files = (Get-ChildItem -LiteralPath (& $folder) -ErrorAction SilentlyContinue).Name -join ', '
        Write-Check "$what keeps the settings" ($said -like 'Mine *' -and $files -match 'acme\.rackstack\.config\.json') "$said, and in $(& $folder): $files"
    }

    Write-Host "== RackStack updates itself, and then comes $($next[2])"
    $mine = & $folder
    Rename-Item -LiteralPath "$mine\RackStack.ps1" -NewName 'RackStack.ps1.old'
    (Get-Content -LiteralPath "$mine\RackStack.ps1.old" -Raw).Replace($next[1], '1001.5.0') | Set-Content -LiteralPath "$mine\RackStack.ps1" -Encoding utf8BOM
    $said = Get-Answer
    Write-Check 'RackStack starts after it has updated itself' ($said -eq 'Mine v1001.5.0') $said
    & $install $next[2] | Out-Host
    if ($With -eq 'winget') {
        $said = Get-Answer
        Write-Check 'winget leaves files alone that it did not install' ($said -eq 'Mine v1001.5.0') $said
        & $install $next[2] '--force' | Out-Host
    }
    $said = Get-Answer
    $files = (Get-ChildItem -LiteralPath (& $folder) -ErrorAction SilentlyContinue).Name -join ', '
    Write-Check 'the next update works all the same, and keeps the settings' ($said -eq "Mine v$($next[2])" -and $files -match 'acme\.rackstack\.config\.json') "$said, and in $(& $folder): $files"

    Write-Host "== Remove"
    & $remove | Out-Host
    $left = Get-RackStackCommand
    Write-Check 'after removing it, the command is gone' (-not $left) "$($left.Source)"
}
finally { Stop-Process -Id $server.Id -ErrorAction SilentlyContinue }
if ($failed) { Write-Host "$failed failed"; exit 1 }
exit 0
