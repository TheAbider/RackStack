#region ===== WINDOWS DEFENDER EXCLUSIONS =====
# Returns $true when the supplied process name is a script or command
# interpreter that must never be excluded from Defender.
#
# A process exclusion does not exempt one application — it exempts every
# payload that process will ever execute. Excluding powershell.exe therefore
# stops Defender inspecting *all* PowerShell on the host, permanently, which
# is why it is a documented attacker technique (MITRE T1562.001 Impair
# Defenses) and why security scanners flag any script capable of offering it.
# The correct way to exempt one application is a PATH exclusion scoped to that
# application's own directory, which Set-DefenderExclusions already guards
# against pointing at an OS directory.
#
# Matching is on the leaf name only, so a full path, a quoted value, or a bare
# name without the extension all resolve to the same decision.
function Test-InterpreterProcessName {
    param([string]$Name)

    if ([string]::IsNullOrWhiteSpace($Name)) { return $false }

    $leaf = $Name.Trim().Trim('"', "'")
    $leaf = $leaf -replace '.*[\\/]', ''
    if ($leaf -notmatch '\.exe$') { $leaf = "$leaf.exe" }

    $interpreters = @(
        'powershell.exe', 'pwsh.exe', 'powershell_ise.exe',
        'cmd.exe', 'wscript.exe', 'cscript.exe', 'mshta.exe',
        'rundll32.exe', 'regsvr32.exe',
        'msbuild.exe', 'installutil.exe', 'regasm.exe', 'regsvcs.exe'
    )
    return $interpreters -contains $leaf.ToLowerInvariant()
}

# Function to configure Windows Defender exclusions for Hyper-V
function Set-DefenderExclusions {
    # Check if Windows Defender cmdlets are available (Server 2016+ only)
    if (-not (Get-Command Get-MpComputerStatus -ErrorAction SilentlyContinue)) {
        Write-OutputColor "  Windows Defender PowerShell module is not available." -color "Error"
        Write-OutputColor "  This feature requires Windows Server 2016 or later." -color "Warning"
        return
    }
    try {
        $null = Get-MpComputerStatus -ErrorAction Stop
    }
    catch {
        Write-OutputColor "  Windows Defender is not available or not running." -color "Error"
        return
    }

    while ($true) {
        if ($script:ReturnToMainMenu) { return }
        Clear-Host
        Write-OutputColor "" -color "Info"
        Write-OutputColor "  ╔════════════════════════════════════════════════════════════════════════╗" -color "Info"
        Write-OutputColor "  ║$(("                    WINDOWS DEFENDER EXCLUSIONS").PadRight(72))║" -color "Info"
        Write-OutputColor "  ╚════════════════════════════════════════════════════════════════════════╝" -color "Info"
        Write-OutputColor "" -color "Info"

        # Show current exclusions
        Write-OutputColor "  ┌────────────────────────────────────────────────────────────────────────┐" -color "Info"
        Write-OutputColor "  │$("  CURRENT EXCLUSIONS".PadRight(72))│" -color "Info"
        Write-OutputColor "  ├────────────────────────────────────────────────────────────────────────┤" -color "Info"

        $prefs = Get-MpPreference -ErrorAction SilentlyContinue
        if ($null -eq $prefs) {
            Write-OutputColor "  │$("  Unable to read Defender preferences".PadRight(72))│" -color "Warning"
            Write-OutputColor "  └────────────────────────────────────────────────────────────────────────┘" -color "Info"
            Write-PressEnter
            continue
        }
        $pathExclusions = if ($null -ne $prefs.ExclusionPath) { @($prefs.ExclusionPath) } else { @() }
        $processExclusions = if ($null -ne $prefs.ExclusionProcess) { @($prefs.ExclusionProcess) } else { @() }
        $null = $prefs.ExclusionExtension  # Suppress unused warning

        if ($pathExclusions) {
            Write-OutputColor "  │$("  Path Exclusions:".PadRight(72))│" -color "Info"
            foreach ($path in $pathExclusions | Select-Object -First 5) {
                $displayPath = if ($path.Length -gt 66) { $path.Substring(0,63) + "..." } else { $path }
                Write-OutputColor "  │$("    $displayPath".PadRight(72))│" -color "Success"
            }
            if ($pathExclusions.Count -gt 5) {
                Write-OutputColor "  │$("    ... and $($pathExclusions.Count - 5) more".PadRight(72))│" -color "Info"
            }
        } else {
            Write-OutputColor "  │$("  No path exclusions configured".PadRight(72))│" -color "Warning"
        }

        if ($processExclusions) {
            Write-OutputColor "  │$("  Process Exclusions:".PadRight(72))│" -color "Info"
            foreach ($proc in $processExclusions | Select-Object -First 3) {
                $lineStr = "    $proc"
                if ($lineStr.Length -gt 72) { $lineStr = $lineStr.Substring(0, 69) + "..." }
                Write-OutputColor "  │$($lineStr.PadRight(72))│" -color "Success"
            }
            if ($processExclusions.Count -gt 3) {
                Write-OutputColor "  │$("    ... and $($processExclusions.Count - 3) more".PadRight(72))│" -color "Info"
            }
        }
        Write-OutputColor "  └────────────────────────────────────────────────────────────────────────┘" -color "Info"
        Write-OutputColor "" -color "Info"

        # Menu options
        Write-OutputColor "  ┌────────────────────────────────────────────────────────────────────────┐" -color "Info"
        Write-OutputColor "  │$("  OPTIONS".PadRight(72))│" -color "Info"
        Write-OutputColor "  ├────────────────────────────────────────────────────────────────────────┤" -color "Info"
        Write-MenuItem -Text "[1]  Add Hyper-V Exclusions (Recommended)"
        Write-MenuItem -Text "[2]  Add Custom Path Exclusion"
        Write-MenuItem -Text "[3]  Add Custom Process Exclusion"
        Write-MenuItem -Text "[4]  View All Current Exclusions"
        Write-MenuItem -Text "[5]  Remove an Exclusion"
        Write-MenuItem -Text "[6]  Exclusion Status Report"
        Write-OutputColor "  └────────────────────────────────────────────────────────────────────────┘" -color "Info"
        Write-OutputColor "" -color "Info"
        Write-OutputColor "  [B] ◄ Back" -color "Info"
        Write-OutputColor "" -color "Info"

        $choice = Read-Host "  Select"
        $navResult = Test-NavigationCommand -UserInput $choice
        if ($navResult.ShouldReturn) { return }

        switch ("$choice".ToUpper()) {
            "1" {
                Add-HyperVDefenderExclusions
                Write-PressEnter
            }
            "2" {
                if (Test-DryRunStop 'adding a path' -Pause) { continue }
                Write-OutputColor "" -color "Info"
                $customPath = Read-Host "  Enter path to exclude"
                $navResult = Test-NavigationCommand -UserInput $customPath
                if ($navResult.ShouldReturn) { return }
                if ($customPath) { $customPath = $customPath.Trim('"') }
                if ($customPath -and (Test-Path -LiteralPath $customPath -IsValid)) {
                    # Warn on sensitive paths that would disable scanning on critical OS
                    # directories. Check exact-match AND prefix-match — `C:\Windows\System32\Foo`
                    # should trigger the warning even though it isn't itself an exact-listed
                    # sensitive path (the previous `-contains` check missed every sub-path).
                    $normalized = $customPath.TrimEnd('\').ToLowerInvariant()
                    $sensitivePaths = @(
                        'c:', 'c:\', 'c:\windows', 'c:\program files', 'c:\program files (x86)',
                        'c:\programdata', 'c:\users', 'c:\windows\system32', 'c:\windows\syswow64',
                        $env:SystemRoot.TrimEnd('\').ToLowerInvariant(),
                        $env:SystemDrive.TrimEnd('\').ToLowerInvariant()
                    ) | Select-Object -Unique
                    $isSensitive = $false
                    foreach ($sp in $sensitivePaths) {
                        if ($normalized -eq $sp -or $normalized.StartsWith("$sp\")) {
                            $isSensitive = $true
                            break
                        }
                    }
                    $proceed = $true
                    if ($isSensitive) {
                        Write-OutputColor "" -color "Warning"
                        Write-OutputColor "  WARNING: '$customPath' is a critical OS directory." -color "Error"
                        Write-OutputColor "  Excluding it disables Defender scanning across the system." -color "Error"
                        $proceed = Confirm-UserAction -Message "Add this exclusion anyway?"
                    }
                    if (-not $proceed) {
                        Write-OutputColor "  Exclusion cancelled." -color "Info"
                    } else {
                        try {
                            Add-MpPreference -ExclusionPath $customPath -ErrorAction Stop
                            Write-OutputColor "  Added path exclusion: $customPath" -color "Success"
                            Add-SessionChange -Category "Security" -Description "Added Defender exclusion: $customPath"
                            Clear-MenuCache
                            Add-UndoAction -Category "Security" -Description "Added Defender exclusion: $customPath" -UndoScript {
                                param($Path)
                                Remove-MpPreference -ExclusionPath $Path -ErrorAction SilentlyContinue
                            }.GetNewClosure() -UndoParams @{ Path = $customPath }
                        }
                        catch {
                            Write-RackStackError -Code "RS-3007" -Detail "Defender exclusion failed for path '$customPath': $($_.Exception.Message)"
                            Write-OutputColor "  Failed to add exclusion: $_" -color "Error"
                        }
                    }
                } else {
                    Write-OutputColor "  Invalid path." -color "Error"
                }
                Write-PressEnter
            }
            "3" {
                if (Test-DryRunStop 'adding a process' -Pause) { continue }
                Write-OutputColor "" -color "Info"
                $customProc = Read-Host "  Enter process name to exclude (e.g., myapp.exe)"
                $navResult = Test-NavigationCommand -UserInput $customProc
                if ($navResult.ShouldReturn) { return }
                if ($customProc) {
                    if (Test-InterpreterProcessName -Name $customProc) {
                        # Fail closed. Unlike the path guard above there is no
                        # "add it anyway" prompt here: excluding an interpreter
                        # has no legitimate server use case, and the blast
                        # radius is every script that interpreter ever runs.
                        Write-OutputColor "" -color "Info"
                        Write-OutputColor "  REFUSED: '$customProc' is a script or command interpreter." -color "Error"
                        Write-OutputColor "  Excluding it would stop Defender inspecting everything that" -color "Error"
                        Write-OutputColor "  interpreter runs from now on, not just one application." -color "Error"
                        Write-OutputColor "" -color "Info"
                        Write-OutputColor "  To exempt a specific application, add a Path exclusion for" -color "Warning"
                        Write-OutputColor "  that application's own folder instead." -color "Warning"
                    }
                    else {
                        try {
                            Add-MpPreference -ExclusionProcess $customProc -ErrorAction Stop
                            Write-OutputColor "  Added process exclusion: $customProc" -color "Success"
                            Add-SessionChange -Category "Security" -Description "Added Defender process exclusion: $customProc"
                            Clear-MenuCache
                            Add-UndoAction -Category "Security" -Description "Added Defender process exclusion: $customProc" -UndoScript {
                                param($Proc)
                                Remove-MpPreference -ExclusionProcess $Proc -ErrorAction SilentlyContinue
                            }.GetNewClosure() -UndoParams @{ Proc = $customProc }
                        }
                        catch {
                            Write-OutputColor "  Failed to add exclusion: $_" -color "Error"
                        }
                    }
                }
                Write-PressEnter
            }
            "4" {
                Show-AllDefenderExclusions
                Write-PressEnter
            }
            "5" {
                Remove-DefenderExclusion
                Write-PressEnter
            }
            "6" {
                Show-DefenderExclusionStatus
                Write-PressEnter
            }
            "B" { return }
            default {
                Write-OutputColor "  Invalid choice. Enter 1-6 or B." -color "Error"
                Start-Sleep -Seconds 1
            }
        }
    }
}

# Function to add recommended Hyper-V exclusions
function Add-HyperVDefenderExclusions {
    Write-OutputColor "" -color "Info"
    Write-OutputColor "  ┌────────────────────────────────────────────────────────────────────────┐" -color "Info"
    Write-OutputColor "  │$("  HYPER-V RECOMMENDED EXCLUSIONS".PadRight(72))│" -color "Info"
    Write-OutputColor "  ├────────────────────────────────────────────────────────────────────────┤" -color "Info"
    Write-OutputColor "  │$("  Paths:".PadRight(72))│" -color "Info"
    Write-OutputColor "  │$("    - Default VM location (C:\ProgramData\Microsoft\Windows\Hyper-V)".PadRight(72))│" -color "Info"
    Write-OutputColor "  │$("    - VM storage paths (D:\Virtual Machines, etc.)".PadRight(72))│" -color "Info"
    Write-OutputColor "  │$("    - Cluster storage (C:\ClusterStorage)".PadRight(72))│" -color "Info"
    Write-OutputColor "  │$("  ".PadRight(72))│" -color "Info"
    Write-OutputColor "  │$("  Processes:".PadRight(72))│" -color "Info"
    Write-OutputColor "  │$("    - vmms.exe (VM Management Service)".PadRight(72))│" -color "Info"
    Write-OutputColor "  │$("    - vmwp.exe (VM Worker Process)".PadRight(72))│" -color "Info"
    Write-OutputColor "  │$("    - vmsp.exe (VM Security Process)".PadRight(72))│" -color "Info"
    Write-OutputColor "  │$("    - vmcompute.exe (VM Compute)".PadRight(72))│" -color "Info"
    Write-OutputColor "  │$("  ".PadRight(72))│" -color "Info"
    Write-OutputColor "  │$("  Extensions: .vhd, .vhdx, .avhd, .avhdx, .vsv, .iso".PadRight(72))│" -color "Info"
    Write-OutputColor "  └────────────────────────────────────────────────────────────────────────┘" -color "Info"
    Write-OutputColor "" -color "Info"

    # Pre-check: warn if Hyper-V is not installed
    if (-not (Test-HyperVInstalled)) {
        Write-OutputColor "  Note: Hyper-V is not currently installed on this system." -color "Warning"
        Write-OutputColor "  These exclusions are only useful if Hyper-V will be installed." -color "Warning"
        Write-OutputColor "" -color "Info"
    }

    if (-not (Confirm-UserAction -Message "Add all recommended Hyper-V exclusions?")) {
        return
    }

    if ($script:DryRunMode -and -not $script:ApplyingDryRunQueue) {
        # Snapshot the resolved list now so the queue view shows what
        # will actually be added, not the symbolic config-time hint.
        $capPaths = @($script:DefenderExclusionPaths)
        if ($script:HostVMStoragePath -and (Test-Path -LiteralPath $script:HostVMStoragePath)) {
            $capPaths += $script:HostVMStoragePath
        }
        foreach ($vmPath in $script:DefenderCommonVMPaths) {
            if (Test-Path -LiteralPath $vmPath) { $capPaths += $vmPath }
        }
        # Without what's excluded already: undoing the step would take that away too
        $prefs = Get-MpPreference -ErrorAction SilentlyContinue
        $capPaths = @($capPaths | Select-Object -Unique | Where-Object { $_ -notin $prefs.ExclusionPath })
        $capProcs = @("vmms.exe", "vmwp.exe", "vmsp.exe", "vmcompute.exe" | Where-Object { $_ -notin $prefs.ExclusionProcess })
        $capExts  = @(".vhd", ".vhdx", ".avhd", ".avhdx", ".vsv", ".iso", ".vhds" | Where-Object { $_ -notin $prefs.ExclusionExtension })
        if ($capPaths.Count + $capProcs.Count + $capExts.Count -eq 0) {
            Write-OutputColor "  All of them are excluded already." -color "Info"
            return
        }
        Push-DryRunStep -Label "Add Hyper-V Defender exclusions ($($capPaths.Count) paths, $($capProcs.Count) processes, $($capExts.Count) extensions)" -Category "Security" -OneWay $false `
            -Params @{ Paths = $capPaths; Processes = $capProcs; Extensions = $capExts } `
            -Preflight {
                if (Get-Command Add-MpPreference -ErrorAction SilentlyContinue) { $true }
                else { "Add-MpPreference cmdlet unavailable — Defender module not present" }
            } `
            -Apply {
                foreach ($p in $capPaths) { Add-MpPreference -ExclusionPath $p -ErrorAction Stop }
                foreach ($p in $capProcs) { Add-MpPreference -ExclusionProcess $p -ErrorAction Stop }
                foreach ($e in $capExts)  { Add-MpPreference -ExclusionExtension $e -ErrorAction Stop }
            }.GetNewClosure() `
            -Undo {
                foreach ($p in $capPaths) { Remove-MpPreference -ExclusionPath $p -ErrorAction SilentlyContinue }
                foreach ($p in $capProcs) { Remove-MpPreference -ExclusionProcess $p -ErrorAction SilentlyContinue }
                foreach ($e in $capExts)  { Remove-MpPreference -ExclusionExtension $e -ErrorAction SilentlyContinue }
            }.GetNewClosure()
        Write-OutputColor "  Queued (Dry-Run): Hyper-V Defender exclusions ($($capPaths.Count) paths)." -color "Warning"
        Add-SessionChange -Category "DryRun" -Description "Queued Hyper-V Defender exclusions"
        return
    }

    $added = 0
    $errors = 0
    $addedPaths = @()
    $addedProcesses = @()
    $addedExtensions = @()

    # Path exclusions (configurable via rackstack.config.json DefenderExclusionPaths)
    $pathsToExclude = @($script:DefenderExclusionPaths)

    # Add custom VM storage path if set
    if ($script:HostVMStoragePath -and (Test-Path -LiteralPath $script:HostVMStoragePath)) {
        $pathsToExclude += $script:HostVMStoragePath
    }

    # Check common VM storage locations (configurable via rackstack.config.json DefenderCommonVMPaths)
    foreach ($vmPath in $script:DefenderCommonVMPaths) {
        if (Test-Path -LiteralPath $vmPath) {
            $pathsToExclude += $vmPath
        }
    }

    # Get unique paths
    $pathsToExclude = $pathsToExclude | Select-Object -Unique

    # Pre-query existing exclusions so we can skip duplicates without relying on the localized
    # "already exists" error message — that string is English-only and non-EN Server SKUs
    # would report "Failed to add" on every re-run. Pre-checking against $prefs is locale-neutral.
    $prefs = Get-MpPreference -ErrorAction SilentlyContinue
    $existingPaths = if ($prefs -and $prefs.ExclusionPath) { @($prefs.ExclusionPath) } else { @() }
    $existingProcs = if ($prefs -and $prefs.ExclusionProcess) { @($prefs.ExclusionProcess) } else { @() }
    $existingExts  = if ($prefs -and $prefs.ExclusionExtension) { @($prefs.ExclusionExtension) } else { @() }

    foreach ($path in $pathsToExclude) {
        if ($existingPaths -contains $path) {
            Write-OutputColor "  Already excluded: $path" -color "Info"
            continue
        }
        try {
            Add-MpPreference -ExclusionPath $path -ErrorAction Stop
            Write-OutputColor "  Added path: $path" -color "Success"
            $addedPaths += $path
            $added++
        }
        catch {
            Write-OutputColor "  Failed to add path $path : $_" -color "Error"
            $errors++
        }
    }

    # Process exclusions
    $processesToExclude = @(
        "vmms.exe"
        "vmwp.exe"
        "vmsp.exe"
        "vmcompute.exe"
    )

    foreach ($proc in $processesToExclude) {
        if ($existingProcs -contains $proc) {
            Write-OutputColor "  Already excluded: $proc" -color "Info"
            continue
        }
        try {
            Add-MpPreference -ExclusionProcess $proc -ErrorAction Stop
            Write-OutputColor "  Added process: $proc" -color "Success"
            $addedProcesses += $proc
            $added++
        }
        catch {
            Write-OutputColor "  Failed to add process $proc : $_" -color "Error"
            $errors++
        }
    }

    # Extension exclusions
    $extensionsToExclude = @(".vhd", ".vhdx", ".avhd", ".avhdx", ".vsv", ".iso", ".vhds")

    foreach ($ext in $extensionsToExclude) {
        if ($existingExts -contains $ext) {
            Write-OutputColor "  Already excluded: $ext" -color "Info"
            continue
        }
        try {
            Add-MpPreference -ExclusionExtension $ext -ErrorAction Stop
            Write-OutputColor "  Added extension: $ext" -color "Success"
            $addedExtensions += $ext
            $added++
        }
        catch {
            Write-OutputColor "  Failed to add extension $ext : $_" -color "Error"
            $errors++
        }
    }

    Write-OutputColor "" -color "Info"
    if ($errors -eq 0) {
        Write-OutputColor "  Hyper-V exclusions configured successfully! ($added items)" -color "Success"
    } else {
        Write-OutputColor "  Completed with $errors errors. $added items added." -color "Warning"
    }
    Add-SessionChange -Category "Security" -Description "Configured Windows Defender Hyper-V exclusions"
    Clear-MenuCache
    if ($added -gt 0) {
        Add-UndoAction -Category "Security" -Description "Added Hyper-V Defender exclusions ($added items)" -UndoScript {
            param($Paths, $Processes, $Extensions)
            foreach ($p in $Paths) { Remove-MpPreference -ExclusionPath $p -ErrorAction SilentlyContinue }
            foreach ($p in $Processes) { Remove-MpPreference -ExclusionProcess $p -ErrorAction SilentlyContinue }
            foreach ($e in $Extensions) { Remove-MpPreference -ExclusionExtension $e -ErrorAction SilentlyContinue }
        }.GetNewClosure() -UndoParams @{ Paths = $addedPaths; Processes = $addedProcesses; Extensions = $addedExtensions }
    }
}

# Function to show all Defender exclusions
function Show-AllDefenderExclusions {
    Clear-Host
    Write-OutputColor "" -color "Info"
    Write-OutputColor "  ╔════════════════════════════════════════════════════════════════════════╗" -color "Info"
    Write-OutputColor "  ║$(("                    ALL DEFENDER EXCLUSIONS").PadRight(72))║" -color "Info"
    Write-OutputColor "  ╚════════════════════════════════════════════════════════════════════════╝" -color "Info"
    Write-OutputColor "" -color "Info"

    try {
        $prefs = Get-MpPreference -ErrorAction Stop
    }
    catch {
        Write-OutputColor "  Failed to read Defender preferences: $_" -color "Error"
        return
    }

    # Path exclusions
    Write-OutputColor "  ┌────────────────────────────────────────────────────────────────────────┐" -color "Info"
    Write-OutputColor "  │$("  PATH EXCLUSIONS".PadRight(72))│" -color "Info"
    Write-OutputColor "  ├────────────────────────────────────────────────────────────────────────┤" -color "Info"
    if ($prefs.ExclusionPath) {
        $idx = 1
        foreach ($path in $prefs.ExclusionPath) {
            $displayPath = if ($path.Length -gt 64) { $path.Substring(0,61) + "..." } else { $path }
            Write-OutputColor "  │$("  $idx. $displayPath".PadRight(72))│" -color "Success"
            $idx++
        }
    } else {
        Write-OutputColor "  │$("  (none)".PadRight(72))│" -color "Info"
    }
    Write-OutputColor "  └────────────────────────────────────────────────────────────────────────┘" -color "Info"
    Write-OutputColor "" -color "Info"

    # Process exclusions
    Write-OutputColor "  ┌────────────────────────────────────────────────────────────────────────┐" -color "Info"
    Write-OutputColor "  │$("  PROCESS EXCLUSIONS".PadRight(72))│" -color "Info"
    Write-OutputColor "  ├────────────────────────────────────────────────────────────────────────┤" -color "Info"
    if ($prefs.ExclusionProcess) {
        foreach ($proc in $prefs.ExclusionProcess) {
            $lineStr = "  - $proc"
            if ($lineStr.Length -gt 72) { $lineStr = $lineStr.Substring(0, 69) + "..." }
            Write-OutputColor "  │$($lineStr.PadRight(72))│" -color "Success"
        }
    } else {
        Write-OutputColor "  │$("  (none)".PadRight(72))│" -color "Info"
    }
    Write-OutputColor "  └────────────────────────────────────────────────────────────────────────┘" -color "Info"
    Write-OutputColor "" -color "Info"

    # Extension exclusions
    Write-OutputColor "  ┌────────────────────────────────────────────────────────────────────────┐" -color "Info"
    Write-OutputColor "  │$("  EXTENSION EXCLUSIONS".PadRight(72))│" -color "Info"
    Write-OutputColor "  ├────────────────────────────────────────────────────────────────────────┤" -color "Info"
    if ($prefs.ExclusionExtension) {
        $extList = $prefs.ExclusionExtension -join ", "
        $lineStr = "  $extList"
        if ($lineStr.Length -gt 72) { $lineStr = $lineStr.Substring(0, 69) + "..." }
        Write-OutputColor "  │$($lineStr.PadRight(72))│" -color "Success"
    } else {
        Write-OutputColor "  │$("  (none)".PadRight(72))│" -color "Info"
    }
    Write-OutputColor "  └────────────────────────────────────────────────────────────────────────┘" -color "Info"
}

# Function to remove a Defender exclusion
function Remove-DefenderExclusion {
    if (Test-DryRunStop 'removing an exclusion') { return }

    try {
        $prefs = Get-MpPreference -ErrorAction Stop
    }
    catch {
        Write-OutputColor "  Failed to read Defender preferences: $_" -color "Error"
        return
    }
    $allExclusions = @()

    # Build list of all exclusions
    if ($prefs.ExclusionPath) {
        foreach ($path in $prefs.ExclusionPath) {
            $allExclusions += @{ Type = "Path"; Value = $path }
        }
    }
    if ($prefs.ExclusionProcess) {
        foreach ($proc in $prefs.ExclusionProcess) {
            $allExclusions += @{ Type = "Process"; Value = $proc }
        }
    }
    if ($prefs.ExclusionExtension) {
        foreach ($ext in $prefs.ExclusionExtension) {
            $allExclusions += @{ Type = "Extension"; Value = $ext }
        }
    }

    if ($allExclusions.Count -eq 0) {
        Write-OutputColor "  No exclusions to remove." -color "Info"
        return
    }

    Write-OutputColor "" -color "Info"
    Write-OutputColor "  Select exclusion to remove:" -color "Info"
    $idx = 1
    foreach ($excl in $allExclusions) {
        $display = if ($excl.Value -and $excl.Value.Length -gt 55) { $excl.Value.Substring(0,52) + "..." } elseif ($excl.Value) { $excl.Value } else { "(empty)" }
        Write-OutputColor "  [$idx] ($($excl.Type)) $display" -color "Info"
        $idx++
    }
    Write-OutputColor "  [B] ◄ Back" -color "Info"
    Write-OutputColor "" -color "Info"

    $choice = Read-Host "  Select"
    $navResult = Test-NavigationCommand -UserInput $choice
    if ($navResult.ShouldReturn) { return }

    if ($choice -match '^\d+$') {
        $selIdx = [int]$choice - 1
        if ($selIdx -ge 0 -and $selIdx -lt $allExclusions.Count) {
            $selected = $allExclusions[$selIdx]
            try {
                switch ($selected.Type) {
                    "Path" { Remove-MpPreference -ExclusionPath $selected.Value -ErrorAction Stop }
                    "Process" { Remove-MpPreference -ExclusionProcess $selected.Value -ErrorAction Stop }
                    "Extension" { Remove-MpPreference -ExclusionExtension $selected.Value -ErrorAction Stop }
                }
                Write-OutputColor "  Removed $($selected.Type) exclusion: $($selected.Value)" -color "Success"
                Add-SessionChange -Category "Security" -Description "Removed Defender exclusion: $($selected.Value)"
                Clear-MenuCache
                Add-UndoAction -Category "Security" -Description "Removed Defender $($selected.Type) exclusion: $($selected.Value)" -UndoScript {
                    param($ExclType, $ExclValue)
                    switch ($ExclType) {
                        "Path" { Add-MpPreference -ExclusionPath $ExclValue -ErrorAction SilentlyContinue }
                        "Process" { Add-MpPreference -ExclusionProcess $ExclValue -ErrorAction SilentlyContinue }
                        "Extension" { Add-MpPreference -ExclusionExtension $ExclValue -ErrorAction SilentlyContinue }
                    }
                }.GetNewClosure() -UndoParams @{ ExclType = $selected.Type; ExclValue = $selected.Value }
            }
            catch {
                Write-OutputColor "  Failed to remove exclusion: $_" -color "Error"
            }
        }
    }
}

# Windows Defender Status Dashboard
function Show-DefenderStatus {
    Clear-Host
    Write-OutputColor "" -color "Info"
    Write-OutputColor "  ╔════════════════════════════════════════════════════════════════════════╗" -color "Info"
    Write-OutputColor "  ║$(("                    WINDOWS DEFENDER STATUS").PadRight(72))║" -color "Info"
    Write-OutputColor "  ╚════════════════════════════════════════════════════════════════════════╝" -color "Info"
    Write-OutputColor "" -color "Info"

    # Get Defender status
    try {
        $mpStatus = Get-MpComputerStatus -ErrorAction Stop
    } catch {
        Write-OutputColor "  Windows Defender is not available: $_" -color "Error"
        return
    }

    # Protection status
    $rtColor = if ($mpStatus.RealTimeProtectionEnabled) { "Success" } else { "Error" }
    $bhColor = if ($mpStatus.BehaviorMonitorEnabled) { "Success" } else { "Warning" }
    $ioColor = if ($mpStatus.IoavProtectionEnabled) { "Success" } else { "Warning" }
    $niColor = if ($mpStatus.NISEnabled) { "Success" } else { "Warning" }
    $amColor = if ($mpStatus.AntispywareEnabled) { "Success" } else { "Warning" }

    Write-OutputColor "  ┌────────────────────────────────────────────────────────────────────────┐" -color "Info"
    Write-OutputColor "  │$("  PROTECTION STATUS".PadRight(72))│" -color "Info"
    Write-OutputColor "  ├────────────────────────────────────────────────────────────────────────┤" -color "Info"
    $rtText = if ($mpStatus.RealTimeProtectionEnabled) { "Enabled" } else { "DISABLED" }
    $bhText = if ($mpStatus.BehaviorMonitorEnabled) { "Enabled" } else { "Disabled" }
    $ioText = if ($mpStatus.IoavProtectionEnabled) { "Enabled" } else { "Disabled" }
    $niText = if ($mpStatus.NISEnabled) { "Enabled" } else { "Disabled" }
    $amText = if ($mpStatus.AntispywareEnabled) { "Enabled" } else { "Disabled" }
    Write-OutputColor "  │$("  Real-time Protection:  $rtText".PadRight(72))│" -color $rtColor
    Write-OutputColor "  │$("  Behavior Monitor:      $bhText".PadRight(72))│" -color $bhColor
    Write-OutputColor "  │$("  Download Scanning:     $ioText".PadRight(72))│" -color $ioColor
    Write-OutputColor "  │$("  Network Inspection:    $niText".PadRight(72))│" -color $niColor
    Write-OutputColor "  │$("  Antispyware:           $amText".PadRight(72))│" -color $amColor
    Write-OutputColor "  └────────────────────────────────────────────────────────────────────────┘" -color "Info"
    Write-OutputColor "" -color "Info"

    # Signature info
    $sigAge = if ($null -ne $mpStatus.AntivirusSignatureAge) { $mpStatus.AntivirusSignatureAge } else { "Unknown" }
    $sigColor = if ($sigAge -is [int] -and $sigAge -le 1) { "Success" } elseif ($sigAge -is [int] -and $sigAge -le 7) { "Warning" } else { "Error" }
    $sigDate = if ($null -ne $mpStatus.AntivirusSignatureLastUpdated) { $mpStatus.AntivirusSignatureLastUpdated.ToString("MM/dd/yyyy HH:mm") } else { "Unknown" }
    $sigVer = if ($mpStatus.AntivirusSignatureVersion) { $mpStatus.AntivirusSignatureVersion } else { "Unknown" }

    Write-OutputColor "  ┌────────────────────────────────────────────────────────────────────────┐" -color "Info"
    Write-OutputColor "  │$("  SIGNATURE STATUS".PadRight(72))│" -color "Info"
    Write-OutputColor "  ├────────────────────────────────────────────────────────────────────────┤" -color "Info"
    Write-OutputColor "  │$("  Signature Version:     $sigVer".PadRight(72))│" -color "Info"
    Write-OutputColor "  │$("  Last Updated:          $sigDate".PadRight(72))│" -color $sigColor
    Write-OutputColor "  │$("  Signature Age:         $sigAge day(s)".PadRight(72))│" -color $sigColor
    Write-OutputColor "  │$("  Engine Version:        $($mpStatus.AMEngineVersion)".PadRight(72))│" -color "Info"
    Write-OutputColor "  └────────────────────────────────────────────────────────────────────────┘" -color "Info"
    Write-OutputColor "" -color "Info"

    # Scan history
    $lastFull = if ($null -ne $mpStatus.FullScanEndTime -and $mpStatus.FullScanEndTime.Year -gt 2000) { $mpStatus.FullScanEndTime.ToString("MM/dd/yyyy HH:mm") } else { "Never" }
    $lastQuick = if ($null -ne $mpStatus.QuickScanEndTime -and $mpStatus.QuickScanEndTime.Year -gt 2000) { $mpStatus.QuickScanEndTime.ToString("MM/dd/yyyy HH:mm") } else { "Never" }
    $fullAge = if ($null -ne $mpStatus.FullScanAge) { $mpStatus.FullScanAge } else { "Unknown" }
    $quickAge = if ($null -ne $mpStatus.QuickScanAge) { $mpStatus.QuickScanAge } else { "Unknown" }

    Write-OutputColor "  ┌────────────────────────────────────────────────────────────────────────┐" -color "Info"
    Write-OutputColor "  │$("  SCAN HISTORY".PadRight(72))│" -color "Info"
    Write-OutputColor "  ├────────────────────────────────────────────────────────────────────────┤" -color "Info"
    Write-OutputColor "  │$("  Last Full Scan:        $lastFull ($fullAge day(s) ago)".PadRight(72))│" -color "Info"
    Write-OutputColor "  │$("  Last Quick Scan:       $lastQuick ($quickAge day(s) ago)".PadRight(72))│" -color "Info"
    Write-OutputColor "  └────────────────────────────────────────────────────────────────────────┘" -color "Info"
    Write-OutputColor "" -color "Info"

    # Threat detection history
    $threats = @()
    try {
        $threats = @(Get-MpThreatDetection -ErrorAction Stop)
        if ($threats.Count -gt 0) {
            $recent = @($threats | Sort-Object InitialDetectionTime -Descending | Select-Object -First 10)
            Write-OutputColor "  ┌────────────────────────────────────────────────────────────────────────┐" -color "Warning"
            Write-OutputColor "  │$("  RECENT THREAT DETECTIONS ($($threats.Count) total)".PadRight(72))│" -color "Warning"
            Write-OutputColor "  ├────────────────────────────────────────────────────────────────────────┤" -color "Warning"
            # A detection only has the threat's number. The names are in the list of threats.
            $threatNames = @{}
            foreach ($known in Get-MpThreat -ErrorAction SilentlyContinue) { $threatNames["$($known.ThreatID)"] = $known.ThreatName }
            foreach ($threat in $recent) {
                $tName = $threatNames["$($threat.ThreatID)"]
                if (-not $tName) { $tName = "Unknown (ID $($threat.ThreatID))" }
                if ($tName.Length -gt 42) { $tName = $tName.Substring(0, 39) + "..." }
                $tDate = if ($null -ne $threat.InitialDetectionTime) { $threat.InitialDetectionTime.ToString("MM/dd HH:mm") } else { "N/A" }
                $line = "  $($tName.PadRight(44)) $tDate"
                Write-OutputColor "  │$($line.PadRight(72))│" -color "Warning"
            }
            Write-OutputColor "  └────────────────────────────────────────────────────────────────────────┘" -color "Warning"
        } else {
            Write-OutputColor "  ┌────────────────────────────────────────────────────────────────────────┐" -color "Success"
            Write-OutputColor "  │$("  No threat detections found.".PadRight(72))│" -color "Success"
            Write-OutputColor "  └────────────────────────────────────────────────────────────────────────┘" -color "Success"
        }
    } catch {
        Write-OutputColor "  Could not query threat history: $_" -color "Warning"
    }

    Add-SessionChange -Category "Security" -Description "Viewed Defender status: RT=$rtText, Sig age=$sigAge days, Threats=$(@($threats).Count)"
}

# Function to show all current Defender exclusions with validation
function Show-DefenderExclusionStatus {
    Write-OutputColor "`n  Windows Defender Exclusion Status:" -color "Info"

    try {
        $prefs = Get-MpPreference -ErrorAction Stop

        $pathExclusions = @($prefs.ExclusionPath | Where-Object { $null -ne $_ })
        $extExclusions = @($prefs.ExclusionExtension | Where-Object { $null -ne $_ })
        $procExclusions = @($prefs.ExclusionProcess | Where-Object { $null -ne $_ })

        if ($pathExclusions.Count -gt 0) {
            Write-OutputColor "`n  Path Exclusions ($($pathExclusions.Count)):" -color "Info"
            foreach ($path in $pathExclusions) {
                $exists = Test-Path -LiteralPath $path -ErrorAction SilentlyContinue
                $color = if ($exists) { "Success" } else { "Warning" }
                $tag = if (-not $exists) { " [PATH NOT FOUND]" } else { "" }
                Write-OutputColor "    $path$tag" -color $color
            }
        }

        if ($extExclusions.Count -gt 0) {
            Write-OutputColor "`n  Extension Exclusions ($($extExclusions.Count)):" -color "Info"
            foreach ($ext in $extExclusions) {
                $displayExt = if ($ext.StartsWith('.')) { $ext } else { ".$ext" }
                Write-OutputColor "    $displayExt" -color "Info"
            }
        }

        if ($procExclusions.Count -gt 0) {
            Write-OutputColor "`n  Process Exclusions ($($procExclusions.Count)):" -color "Info"
            foreach ($proc in $procExclusions) {
                Write-OutputColor "    $proc" -color "Info"
            }
        }

        $total = $pathExclusions.Count + $extExclusions.Count + $procExclusions.Count
        if ($total -eq 0) {
            Write-OutputColor "  No exclusions configured" -color "Info"
        } else {
            Write-OutputColor "`n  Total exclusions: $total" -color "Info"
        }
    } catch {
        Write-OutputColor "  Cannot read Defender preferences: $($_.Exception.Message)" -color "Warning"
    }
}
#endregion