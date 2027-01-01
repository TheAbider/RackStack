# Copyright (c) 2026 TheAbider. SPDX-License-Identifier: MIT
#
# Chocolatey install script for RackStack.
# Downloads RackStack.zip from the matching GitHub Release, compares it with the
# SHA-256 from release-hashes.txt, and unpacks it into the package's tools folder.
# It isn't an installer, so nothing gets started here.

$ErrorActionPreference = 'Stop'
$toolsDir = Split-Path -Parent $MyInvocation.MyCommand.Definition

$packageArgs = @{
    packageName    = 'rackstack'
    unzipLocation  = $toolsDir
    url64bit       = 'https://github.com/TheAbider/RackStack/releases/download/v__VERSION__/RackStack.zip'
    checksum64     = '__CHECKSUM_SHA256__'
    checksumType64 = 'sha256'
}
Install-ChocolateyZipPackage @packageArgs

# RackStack keeps its settings next to the EXE. To Chocolatey, every file that's here after an update is
# part of the package, so it deletes them with the next one. What was here is in lib-bkp until this is done.
$last = Get-ChildItem -Path "$env:ChocolateyInstall\lib-bkp\rackstack" -ErrorAction SilentlyContinue | Sort-Object LastWriteTime | Select-Object -Last 1
if ($last) {
    foreach ($file in Get-ChildItem -LiteralPath $last.FullName -Filter '*.json' -Recurse) {
        $here = Join-Path $toolsDir $file.Name
        if (-not (Test-Path -LiteralPath $here)) { Copy-Item -LiteralPath $file.FullName -Destination $here }
    }
}

# Puts RackStack on the PATH. Chocolatey does that for each EXE in tools by itself,
# and this makes sure of it.
Install-BinFile -Name 'RackStack' -Path (Join-Path $toolsDir 'RackStack.exe')
