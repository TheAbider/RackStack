# Copyright (c) 2026 TheAbider. SPDX-License-Identifier: MIT
#
# Takes RackStack off the PATH, as the counterpart of Install-BinFile in
# chocolateyinstall.ps1. Chocolatey deletes the files itself after this.

$ErrorActionPreference = 'Stop'
Uninstall-BinFile -Name 'RackStack' -ErrorAction SilentlyContinue
