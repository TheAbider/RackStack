<#
.SYNOPSIS
    Installs RackStack with Chocolatey, Scoop, or winget, updates it, and removes it again.

.DESCRIPTION
    It uses the files in dist/ and fills in what a release fills in, so a mistake in them shows up here
    and not at the next release. The EXE is the real starter. The script next to it is a small one that
    only says where it is, and the two versions come from a web server on this computer.

    This really installs things, so it only works on a computer of GitHub Actions.

.PARAMETER With
    Chocolatey, Scoop, or winget.
#>
param([Parameter(Mandatory = $true)][ValidateSet('Chocolatey', 'Scoop', 'winget')][string]$With)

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

# What the release page would have
foreach ($version in '1.0.0', '2.0.0') {
    $folder = "$work\files\v$version"
    $null = New-Item -Path "$work\pack $version", $folder -ItemType Directory -Force
    & "$root\dist\launcher\Build-Launcher.ps1" -Out "$work\pack $version\RackStack.exe" -Version '2027.1.1.0' | Out-Null
    # RackStack finds its folder the same way, and its settings are in there
    Set-Content -LiteralPath "$work\pack $version\RackStack.ps1" -Encoding utf8 -Value @"
param([string]`$Action, [switch]`$Version)
if (`$Action) { exit 7 }
'RackStack v$version in ' + [IO.Path]::GetDirectoryName([Diagnostics.Process]::GetCurrentProcess().MainModule.FileName)
"@
    Copy-Item "$root\rackstack.config.example.json", "$root\LICENSE" "$work\pack $version"
    Compress-Archive -Path "$work\pack $version\*" -DestinationPath "$folder\RackStack.zip" -Force
}
$server = Start-Process python -ArgumentList "-m http.server 8123 --bind 127.0.0.1 --directory `"$work\files`"" -PassThru -WindowStyle Hidden
function Get-ZipHash { param($Version) (Get-FileHash -LiteralPath "$work\files\v$Version\RackStack.zip" -Algorithm SHA256).Hash.ToLower() }

switch ($With) {
    'Chocolatey' {
        # Installs and updates, with the same replacements as in ci.yml
        $install = {
            param($Version)
            $package = "$work\package $Version"
            Copy-Item -LiteralPath "$root\dist\chocolatey" -Destination $package -Recurse
            (Get-Content "$package\rackstack.nuspec" -Raw) -replace '<version>0\.0\.0</version>', "<version>$Version</version>" | Set-Content "$package\rackstack.nuspec"
            (Get-Content "$package\tools\chocolateyinstall.ps1" -Raw) -replace '__VERSION__', $Version -replace '__CHECKSUM_SHA256__', (Get-ZipHash $Version) -replace [regex]::Escape($from), $here |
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
            # The same file both times, because Scoop looks there for the new version
            (Get-Content "$root\dist\scoop\rackstack.json" -Raw) -replace '"version": "0\.0\.0"', "`"version`": `"$Version`"" -replace '/v0\.0\.0/', "/v$Version/" -replace '"0{64}"', "`"$(Get-ZipHash $Version)`"" -replace [regex]::Escape($from), $here |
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
            foreach ($file in Get-ChildItem "$root\dist\winget\template" -Filter *.yaml) {
                (Get-Content $file.FullName -Raw) -replace '(?m)^PackageVersion: .*$', "PackageVersion: $Version" -replace "(?m)^(\s*InstallerUrl: ).*$", "`${1}$here/v$Version/RackStack.zip" -replace '(?m)^(\s*InstallerSha256: ).*$', "`${1}$((Get-ZipHash $Version).ToUpper())" |
                    Set-Content "$manifest\$($file.Name)"
            }
            winget validate --manifest $manifest
            $verb = if ($Version -eq '1.0.0') { 'install' } else { 'upgrade' }
            winget $verb --manifest $manifest --accept-package-agreements --accept-source-agreements --disable-interactivity
        }
        $remove = { winget uninstall --id TheAbider.RackStack --disable-interactivity }
    }
}

# As in a new window: the PATH as it is now
function Get-RackStackCommand {
    $env:PATH = (@([Environment]::GetEnvironmentVariable('PATH', 'Machine'), [Environment]::GetEnvironmentVariable('PATH', 'User'), "$env:USERPROFILE\scoop\shims") -join ';')
    Get-Command RackStack.exe -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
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

    Write-Host "== Update to 2.0.0"
    & $install '2.0.0' | Out-Host
    $second = Get-Answer
    Write-Check 'RackStack starts after an update' ($second.Version -eq '2.0.0') $second.Text
    $settings = if ($second.Folder) { Get-Content -LiteralPath "$($second.Folder)\rackstack.config.json" -Raw -ErrorAction SilentlyContinue }
    Write-Check 'an update keeps the settings' ($settings -match 'mine') "in $($second.Folder): $settings"

    Write-Host "== Remove"
    & $remove | Out-Host
    $left = Get-RackStackCommand
    Write-Check 'after removing it, the command is gone' (-not $left) "$($left.Source)"
}
finally { Stop-Process -Id $server.Id -ErrorAction SilentlyContinue }
if ($failed) { Write-Host "$failed failed"; exit 1 }
exit 0
