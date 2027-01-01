#region ===== QOL FEATURES (v2.8.0) =====
# Initialize QoL directories and files
function Initialize-AppConfigDir {
    if (-not (Test-Path -LiteralPath $script:AppConfigDir)) {
        try {
            $null = New-Item -Path $script:AppConfigDir -ItemType Directory -Force -ErrorAction Stop
        }
        catch {
            Write-OutputColor "  Warning: Could not create config directory: $($_.Exception.Message)" -color "Warning"
        }
    }
}

# Load favorites from file
function Import-Favorites {
    Initialize-AppConfigDir
    if (Test-Path -LiteralPath $script:FavoritesPath) {
        try {
            $script:Favorites = @(Get-Content -LiteralPath $script:FavoritesPath -Raw | ConvertFrom-Json)
            if (-not $script:Favorites) { $script:Favorites = @() }
        }
        catch {
            Write-OutputColor "  Warning: Favorites file could not be loaded and has been reset." -color "Warning"
            $script:Favorites = @()
        }
    }
}

# Save favorites to file. Write-then-rename so a process kill mid-write doesn't
# truncate the on-disk file to zero bytes (Out-File -Force opens the target before
# writing). Two concurrent RackStack instances still race on the final Move-Item but
# at least each individual write is atomic from the consumer's view.
function Export-Favorites {
    Initialize-AppConfigDir
    try {
        $tmpPath = "$($script:FavoritesPath).tmp"
        $script:Favorites | ConvertTo-Json -Depth 10 | Out-File -LiteralPath $tmpPath -Encoding UTF8 -Force
        Move-Item -LiteralPath $tmpPath -Destination $script:FavoritesPath -Force -ErrorAction Stop
    }
    catch {
        Write-OutputColor "  Warning: Could not save favorites: $($_.Exception.Message)" -color "Warning"
        try { if (Test-Path -LiteralPath "$($script:FavoritesPath).tmp") { Remove-Item -LiteralPath "$($script:FavoritesPath).tmp" -Force -ErrorAction SilentlyContinue } } catch { }
    }
}

# Dispatch map: maps favorite names to executable function names
$script:FavoriteDispatch = @{
    "Configure SET"              = "New-SwitchEmbeddedTeam"
    "Add Virtual NIC"            = "Add-CustomVNIC"
    "Test iSCSI Cabling"         = "Test-iSCSICabling"
    "Set IP Address"             = "Set-VMIPAddress"
    "Set DNS"                    = "Set-VMDNSAddress"
    "Set Hostname"               = "Set-Hostname"
    "Join Domain"                = "Join-Domain"
    "Install Hyper-V"            = "Install-HyperVRole"
    "Install MPIO"               = "Install-MPIOFeature"
    "Enable RDP"                 = "Enable-RDP"
    "Enable WinRM"               = "Enable-PowerShellRemoting"
    "Configure Firewall"         = "Disable-WindowsFirewallDomainPrivate"
    "Defender Exclusions"        = "Set-DefenderExclusions"
    "Add Local Admin"            = "Add-LocalAdminAccount"
    "Host Storage Setup"         = "Initialize-HostStorage"
    "iSCSI Configuration"        = "Set-iSCSIConfiguration"
    "Storage Backend Status"      = "Show-StorageBackendStatus"
    "FC Adapters"                 = "Show-FCAdapters"
    "S2D Status"                  = "Show-S2DStatus"
    "Change Storage Backend"      = "Set-StorageBackendType"
    "VM Deployment"              = "Show-VMDeploymentMenu"
    "Pagefile Configuration"     = "Set-PagefileConfiguration"
    "SNMP Configuration"         = "Set-SNMPConfiguration"
    "Performance Dashboard"      = "Show-PerformanceDashboard"
    "Cluster Dashboard"          = "Show-ClusterDashboard"
    "NTP Configuration"          = "Set-NTPConfiguration"
    "Windows Updates"            = "Install-WindowsUpdates"
    "License Server"             = "Show-LicenseStatus"
    "Set Power Plan"             = "Set-ServerPowerPlan"
    "Storage Manager"            = "Show-StorageManagerMenu"
    "BitLocker Management"       = "Show-BitLockerManagement"
    "Certificate Management"     = "Show-CertificateMenu"
    "Network Diagnostics"        = "Show-NetworkDiagnostics"
    "HTML Health Report"         = "Export-HTMLHealthReport"
    "HTML Readiness Report"      = "Export-HTMLReadinessReport"
    "Windows Server Backup"      = "Install-WindowsServerBackup"
    "VHD Management"             = "Show-VHDManagementMenu"
    "Configuration Drift Check"  = "Start-DriftCheck"
}

# Add a favorite
function Add-Favorite {
    param(
        [string]$Name,
        [string]$MenuPath,
        [string]$Description = "",
        [string]$FunctionName = ""
    )

    Import-Favorites

    # Deduplicate: skip if already favorited
    $existing = $script:Favorites | Where-Object { $_.Name -eq $Name }
    if ($existing) {
        Write-OutputColor "  '$Name' is already in favorites." -color "Info"
        return
    }

    # Auto-detect function name from dispatch map if not provided
    if (-not $FunctionName -and $script:FavoriteDispatch.ContainsKey($Name)) {
        $FunctionName = $script:FavoriteDispatch[$Name]
    }

    $favorite = @{
        Name = $Name
        MenuPath = $MenuPath
        FunctionName = $FunctionName
        Description = $Description
        AddedDate = (Get-Date -Format "yyyy-MM-dd HH:mm:ss")
    }

    $script:Favorites += $favorite
    Export-Favorites
}

# Function to show favorites menu
function Show-Favorites {
    while ($true) {
        if ($script:ReturnToMainMenu) { return }
        Import-Favorites

        Clear-Host
        Write-OutputColor "" -color "Info"
        Write-OutputColor "  ╔════════════════════════════════════════════════════════════════════════╗" -color "Info"
        Write-OutputColor "  ║$(("                          FAVORITES").PadRight(72))║" -color "Info"
        Write-OutputColor "  ╚════════════════════════════════════════════════════════════════════════╝" -color "Info"
        Write-OutputColor "" -color "Info"

        if ($script:Favorites.Count -eq 0) {
            Write-OutputColor "  ┌────────────────────────────────────────────────────────────────────────┐" -color "Info"
            Write-OutputColor "  │$("  No favorites saved yet.".PadRight(72))│" -color "Warning"
            Write-OutputColor "  │$(' '.PadRight(72))│" -color "Info"
            Write-OutputColor "  │$("  To add a favorite, use [A] below.".PadRight(72))│" -color "Info"
            Write-OutputColor "  └────────────────────────────────────────────────────────────────────────┘" -color "Info"
        }
        else {
            Write-OutputColor "  ┌────────────────────────────────────────────────────────────────────────┐" -color "Info"
            Write-OutputColor "  │$("  YOUR FAVORITES".PadRight(72))│" -color "Info"
            Write-OutputColor "  ├────────────────────────────────────────────────────────────────────────┤" -color "Info"

            # Sort favorites by AddedDate descending (most recently added first)
            $sortedFavorites = @($script:Favorites) | Sort-Object {
                if ($null -ne $_.AddedDate) { [datetime]::Parse($_.AddedDate) } else { [datetime]::MinValue }
            } -Descending

            $index = 1
            foreach ($fav in $sortedFavorites) {
                if ($null -eq $fav.Name) { $fav.Name = "Unknown" }
                if ($null -eq $fav.MenuPath) { $fav.MenuPath = "" }
                $favName = if ($fav.Name.Length -gt 40) { $fav.Name.Substring(0,37) + "..." } else { $fav.Name.PadRight(40) }
                $favPath = if ($fav.MenuPath.Length -gt 25) { $fav.MenuPath.Substring(0,22) + "..." } else { $fav.MenuPath.PadRight(25) }
                Write-OutputColor "  │  [$index]  $favName $favPath│" -color "Success"
                $index++
            }
            Write-OutputColor "  └────────────────────────────────────────────────────────────────────────┘" -color "Info"
        }

        Write-OutputColor "" -color "Info"
        Write-OutputColor "  [A] Add Favorite    [D] Delete Favorite    [C] Clear All" -color "Info"
        Write-OutputColor "  [B] ◄ Back" -color "Info"
        Write-OutputColor "" -color "Info"

        $choice = Read-Host "  Select"
        $navResult = Test-NavigationCommand -UserInput $choice
        if ($navResult.ShouldReturn) { return }

        switch -Regex ($choice) {
            '^[Aa]$' {
                Write-OutputColor "" -color "Info"
                Write-OutputColor "  Enter favorite name:" -color "Info"
                $name = Read-Host "  "
                $navResult = Test-NavigationCommand -UserInput $name
                if ($navResult.ShouldReturn) { continue }
                if ([string]::IsNullOrWhiteSpace($name)) { continue }

                Write-OutputColor "  Enter menu path (e.g., 'Configure Server > Network > SET'):" -color "Info"
                $path = Read-Host "  "
                $navResult = Test-NavigationCommand -UserInput $path
                if ($navResult.ShouldReturn) { continue }
                if ([string]::IsNullOrWhiteSpace($path)) { continue }

                Add-Favorite -Name $name -MenuPath $path
                Write-OutputColor "  Favorite added!" -color "Success"
                Start-Sleep -Seconds 1
            }
            '^[Dd]$' {
                if ($script:Favorites.Count -eq 0) { continue }
                Write-OutputColor "" -color "Info"
                Write-OutputColor "  Enter number to delete:" -color "Info"
                $delNum = Read-Host "  "
                $navResult = Test-NavigationCommand -UserInput $delNum
                if ($navResult.ShouldReturn) { continue }
                if ($delNum -notmatch '^\d+$') { continue }
                $delIndex = [int]$delNum - 1
                if ($delIndex -ge 0 -and $delIndex -lt $sortedFavorites.Count) {
                    $targetFav = $sortedFavorites[$delIndex]
                    $tempFavorites = @()
                    foreach ($fav in $script:Favorites) {
                        if ($fav.Name -ne $targetFav.Name -or $fav.AddedDate -ne $targetFav.AddedDate) {
                            $tempFavorites += $fav
                        }
                    }
                    $script:Favorites = $tempFavorites
                    Export-Favorites
                    Write-OutputColor "  Favorite deleted." -color "Success"
                    Start-Sleep -Seconds 1
                }
            }
            '^[Cc]$' {
                if (Confirm-UserAction -Message "Clear all favorites?") {
                    $script:Favorites = @()
                    Export-Favorites
                    Write-OutputColor "  All favorites cleared." -color "Success"
                    Start-Sleep -Seconds 1
                }
            }
            '^[Bb]$' { return }
            '^\d+$' {
                $favIndex = [int]$choice - 1
                if ($favIndex -ge 0 -and $favIndex -lt $sortedFavorites.Count) {
                    $selectedFav = $sortedFavorites[$favIndex]
                    $funcName = $selectedFav.FunctionName
                    if ($funcName -and (Get-Command $funcName -ErrorAction SilentlyContinue)) {
                        & $funcName
                    } else {
                        Write-OutputColor "  Navigate to: $($selectedFav.MenuPath)" -color "Info"
                        Write-PressEnter
                    }
                } else {
                    Write-OutputColor "  Invalid selection. Enter 1-$($sortedFavorites.Count) or B." -color "Error"
                    Start-Sleep -Seconds 1
                }
            }
        }
    }
}

# Load command history from file
function Import-CommandHistory {
    Initialize-AppConfigDir
    if (Test-Path -LiteralPath $script:HistoryPath) {
        try {
            $script:CommandHistory = @(Get-Content -LiteralPath $script:HistoryPath -Raw | ConvertFrom-Json)
            if (-not $script:CommandHistory) { $script:CommandHistory = @() }
        }
        catch {
            Write-OutputColor "  Warning: Command history file could not be loaded and has been reset." -color "Warning"
            $script:CommandHistory = @()
        }
    }
}

# Save command history to file
function Export-CommandHistory {
    Initialize-AppConfigDir
    try {
        # Keep only last MaxHistoryItems
        if ($script:CommandHistory.Count -gt $script:MaxHistoryItems) {
            $script:CommandHistory = $script:CommandHistory | Select-Object -Last $script:MaxHistoryItems
        }
        # Write-then-rename for atomicity (see Export-Favorites comment)
        $tmpPath = "$($script:HistoryPath).tmp"
        $script:CommandHistory | ConvertTo-Json -Depth 10 | Out-File -LiteralPath $tmpPath -Encoding UTF8 -Force
        Move-Item -LiteralPath $tmpPath -Destination $script:HistoryPath -Force -ErrorAction Stop
    }
    catch {
        Write-OutputColor "  Warning: Could not save command history: $($_.Exception.Message)" -color "Warning"
        try { if (Test-Path -LiteralPath "$($script:HistoryPath).tmp") { Remove-Item -LiteralPath "$($script:HistoryPath).tmp" -Force -ErrorAction SilentlyContinue } } catch { }
    }
}

# Function to show command history
function Show-CommandHistory {
    while ($true) {
        if ($script:ReturnToMainMenu) { return }
        Import-CommandHistory

        Clear-Host
        Write-OutputColor "" -color "Info"
        Write-OutputColor "  ╔════════════════════════════════════════════════════════════════════════╗" -color "Info"
        Write-OutputColor "  ║$(("                       COMMAND HISTORY").PadRight(72))║" -color "Info"
        Write-OutputColor "  ╚════════════════════════════════════════════════════════════════════════╝" -color "Info"
        Write-OutputColor "" -color "Info"

        if ($script:CommandHistory.Count -eq 0) {
            Write-OutputColor "  ┌────────────────────────────────────────────────────────────────────────┐" -color "Info"
            Write-OutputColor "  │$("  No command history yet.".PadRight(72))│" -color "Warning"
            Write-OutputColor "  │$("  History is recorded as you use the tool.".PadRight(72))│" -color "Info"
            Write-OutputColor "  └────────────────────────────────────────────────────────────────────────┘" -color "Info"
        }
        else {
            Write-OutputColor "  ┌────────────────────────────────────────────────────────────────────────┐" -color "Info"
            Write-OutputColor "  │$("  RECENT COMMANDS (last 20)".PadRight(72))│" -color "Info"
            Write-OutputColor "  ├────────────────────────────────────────────────────────────────────────┤" -color "Info"

            # Show last 20
            $recentHistory = $script:CommandHistory | Select-Object -Last 20
            $index = 1
            foreach ($cmd in $recentHistory) {
                $cmdName = if ($cmd.Command) { $cmd.Command } else { "(unknown)" }
                $cmdStr = if ($cmdName.Length -gt 40) { $cmdName.Substring(0,37) + "..." } else { $cmdName.PadRight(40) }
                $timeStr = if ($cmd.Timestamp -and $cmd.Timestamp.Length -ge 16) { $cmd.Timestamp.Substring(5,11) } else { "           " }
                Write-OutputColor "  │  [$($index.ToString().PadLeft(2))] $cmdStr $timeStr│" -color "Info"
                $index++
            }
            Write-OutputColor "  └────────────────────────────────────────────────────────────────────────┘" -color "Info"

            Write-OutputColor "" -color "Info"
            Write-OutputColor "  Total history entries: $($script:CommandHistory.Count)" -color "Info"
        }

        Write-OutputColor "" -color "Info"
        Write-OutputColor "  [C] Clear History    [B] ◄ Back" -color "Info"
        Write-OutputColor "" -color "Info"

        $choice = Read-Host "  Select"
        $navResult = Test-NavigationCommand -UserInput $choice
        if ($navResult.ShouldReturn) { return }

        switch ("$choice".ToUpper()) {
            "C" {
                if (Confirm-UserAction -Message "Clear all command history?") {
                    $script:CommandHistory = @()
                    Export-CommandHistory
                    Write-OutputColor "  History cleared." -color "Success"
                    Start-Sleep -Seconds 1
                }
            }
            "B" { return }
            default {
                Write-OutputColor "  Invalid choice. Enter C or B." -color "Error"
                Start-Sleep -Seconds 1
            }
        }
    }
}

# Save session state for resume
function Save-SessionState {
    param([string]$Description = "Auto-save")

    Initialize-AppConfigDir

    $sessionState = @{
        SavedAt = (Get-Date -Format "yyyy-MM-dd HH:mm:ss")
        VMDeploymentQueue = $script:VMDeploymentQueue
        SelectedHostDrive = $script:SelectedHostDrive
        StorageInitialized = $script:StorageInitialized
        SessionChanges = $script:SessionChanges
        ColorTheme = $script:ColorTheme
    }

    try {
        # Atomic write — THIS is the file Restore-SessionState reads, and its load path deletes the
        # file on a ConvertFrom-Json failure, so a mid-write truncation (process kill / disk full)
        # would lose session state. Write to .tmp then rename so the reader only ever sees a complete
        # file. (The snapshot file below already does this; the consumed file was missing it.)
        $sessionJson = $sessionState | ConvertTo-Json -Depth 10
        $tmpSession = "$($script:SessionStatePath).tmp"
        Set-Content -LiteralPath $tmpSession -Value $sessionJson -Encoding UTF8 -ErrorAction Stop
        Move-Item -LiteralPath $tmpSession -Destination $script:SessionStatePath -Force -ErrorAction Stop
    }
    catch {
        Write-OutputColor "  Warning: Could not save session state: $($_.Exception.Message)" -color "Warning"
    }

    # Also write a snapshot file for session resume detection
    $stateFile = Join-Path $script:TempPath "session-state.json"

    $state = @{
        Timestamp = (Get-Date).ToString('o')
        Description = $Description
        Hostname = $env:COMPUTERNAME
        ScriptVersion = $script:ScriptVersion
        CompletedOperations = @()
        SessionChanges = @()
    }

    # Capture completed operations from session changes
    if ($null -ne $script:SessionChanges) {
        $state.SessionChanges = @($script:SessionChanges | ForEach-Object {
            @{
                Timestamp = $_.Timestamp
                Category = $_.Category
                Description = $_.Description
            }
        })
    }

    try {
        # Atomic write — the load path Catch deletes the file on ConvertFrom-Json failure, so a
        # mid-write truncation (process kill, disk full) causes the next run to lose session
        # state. Write to .tmp first then rename.
        $json = $state | ConvertTo-Json -Depth 4
        $tmpState = "$stateFile.tmp"
        Set-Content -LiteralPath $tmpState -Value $json -Encoding UTF8 -ErrorAction Stop
        Move-Item -LiteralPath $tmpState -Destination $stateFile -Force -ErrorAction Stop
    }
    catch {
        # Non-critical, don't break flow
        if (Test-Path -LiteralPath "$stateFile.tmp") { Remove-Item -LiteralPath "$stateFile.tmp" -Force -ErrorAction SilentlyContinue }
    }
}

# Restore session state
function Restore-SessionState {
    if (-not (Test-Path -LiteralPath $script:SessionStatePath)) { return $false }

    try {
        $sessionState = Get-Content -LiteralPath $script:SessionStatePath -Raw | ConvertFrom-Json

        # Check if session is recent (within 24 hours)
        $savedTime = [datetime]::ParseExact($sessionState.SavedAt, "yyyy-MM-dd HH:mm:ss", $null)
        $hoursSinceSave = ((Get-Date) - $savedTime).TotalHours

        if ($hoursSinceSave -gt 24) {
            # Session too old, delete it
            Remove-Item -LiteralPath $script:SessionStatePath -Force -ErrorAction SilentlyContinue
            return $false
        }

        # Check if there's anything worth restoring
        $queueCount = if ($sessionState.VMDeploymentQueue) { $sessionState.VMDeploymentQueue.Count } else { 0 }
        $changesCount = if ($sessionState.SessionChanges) { $sessionState.SessionChanges.Count } else { 0 }

        if ($queueCount -eq 0 -and $changesCount -eq 0) {
            Remove-Item -LiteralPath $script:SessionStatePath -Force -ErrorAction SilentlyContinue
            return $false
        }

        Write-OutputColor "" -color "Info"
        Write-OutputColor "  ┌────────────────────────────────────────────────────────────────────────┐" -color "Info"
        Write-OutputColor "  │$("  PREVIOUS SESSION FOUND".PadRight(72))│" -color "Warning"
        Write-OutputColor "  ├────────────────────────────────────────────────────────────────────────┤" -color "Info"
        Write-OutputColor "  │$("  Saved: $($sessionState.SavedAt)".PadRight(72))│" -color "Info"
        if ($queueCount -gt 0) {
            Write-OutputColor "  │$("  VM Deployment Queue: $queueCount VM(s) pending".PadRight(72))│" -color "Success"
        }
        if ($changesCount -gt 0) {
            Write-OutputColor "  │$("  Session Changes: $changesCount change(s) recorded".PadRight(72))│" -color "Info"
        }
        Write-OutputColor "  └────────────────────────────────────────────────────────────────────────┘" -color "Info"
        Write-OutputColor "" -color "Info"

        if (Confirm-UserAction -Message "Restore previous session?") {
            if ($sessionState.VMDeploymentQueue) {
                $script:VMDeploymentQueue = @($sessionState.VMDeploymentQueue)
            }
            if ($sessionState.SelectedHostDrive) {
                $script:SelectedHostDrive = $sessionState.SelectedHostDrive
            }
            if ($sessionState.StorageInitialized) {
                $script:StorageInitialized = $sessionState.StorageInitialized
            }
            if ($sessionState.ColorTheme) {
                $script:ColorTheme = $sessionState.ColorTheme
            }
            if ($sessionState.SessionChanges -and $sessionState.SessionChanges.Count -gt 0) {
                # MUST stay a [List[object]] — Add-SessionChange in 04-Navigation calls
                # `$script:SessionChanges.Add(...)`. Re-binding to `@(...)` produces a fixed-size
                # Object[] whose .Add() either throws or no-ops, silently dropping every audit
                # entry made AFTER a session resume. Rebuild a new list and copy in the restored
                # entries so post-resume audit logging keeps working.
                $restoredList = [System.Collections.Generic.List[object]]::new()
                foreach ($entry in $sessionState.SessionChanges) {
                    $null = $restoredList.Add($entry)
                }
                $script:SessionChanges = $restoredList
            }

            Write-OutputColor "  Session restored!" -color "Success"
            Start-Sleep -Seconds 1

            # Clear the saved session
            Remove-Item -LiteralPath $script:SessionStatePath -Force -ErrorAction SilentlyContinue
            return $true
        }
        else {
            # User declined, clear the session
            Remove-Item -LiteralPath $script:SessionStatePath -Force -ErrorAction SilentlyContinue
            return $false
        }
    }
    catch {
        Remove-Item -LiteralPath $script:SessionStatePath -Force -ErrorAction SilentlyContinue
        return $false
    }
}

# Configure pagefile settings (system managed, custom size, or move to different drive)
function Set-PagefileConfiguration {
    # --- Section: Main Configuration Loop ---
    while ($true) {
        if ($script:ReturnToMainMenu) { return }
        Clear-Host

        Write-OutputColor "" -color "Info"
        Write-OutputColor "  ╔════════════════════════════════════════════════════════════════════════╗" -color "Info"
        Write-OutputColor "  ║$(("                      PAGEFILE CONFIGURATION").PadRight(72))║" -color "Info"
        Write-OutputColor "  ╚════════════════════════════════════════════════════════════════════════╝" -color "Info"
        Write-OutputColor "" -color "Info"

        # --- Section: Retrieve Current Pagefile Status ---
        # Read current pagefile settings (batch CIM with timeout)
        $pfCim = Invoke-WithTimeout -ScriptBlock {
            @{
                Settings = Get-CimInstance Win32_PageFileSetting -OperationTimeoutSec 8 -ErrorAction SilentlyContinue
                Usage    = @(Get-CimInstance Win32_PageFileUsage -OperationTimeoutSec 8 -ErrorAction SilentlyContinue)
                CompSys  = Get-CimInstance Win32_ComputerSystem -OperationTimeoutSec 8 -ErrorAction SilentlyContinue
            }
        } -TimeoutSeconds 10 -Activity "Querying pagefile info"
        if ($pfCim.TimedOut) {
            $pagefileSettings = $null; $pagefileUsage = @(); $compSys = $null
        } else {
            $pagefileSettings = $pfCim.Result.Settings
            $pagefileUsage = $pfCim.Result.Usage
            $compSys = $pfCim.Result.CompSys
        }
        $autoManaged = if ($null -ne $compSys) { $compSys.AutomaticManagedPagefile } else { $false }

        Write-OutputColor "  ┌────────────────────────────────────────────────────────────────────────┐" -color "Info"
        Write-OutputColor "  │$("  CURRENT PAGEFILE STATUS".PadRight(72))│" -color "Info"
        Write-OutputColor "  ├────────────────────────────────────────────────────────────────────────┤" -color "Info"

        if ($autoManaged) {
            Write-OutputColor "  │$("  Mode:       System Managed (Automatic)".PadRight(72))│" -color "Success"
        }
        else {
            Write-OutputColor "  │$("  Mode:       Custom / Manual".PadRight(72))│" -color "Info"
        }

        if ($null -ne $pagefileUsage) {
            foreach ($pf in $pagefileUsage) {
                $pfPath = "$($pf.Name)"
                $pfAllocated = "$($pf.AllocatedBaseSize) MB"
                $pfCurrent = "$($pf.CurrentUsage) MB"
                $pfPeak = "$($pf.PeakUsage) MB"
                Write-OutputColor "  │$("  Location:   $pfPath".PadRight(72))│" -color "Info"
                Write-OutputColor "  │$("  Allocated:  $pfAllocated".PadRight(72))│" -color "Info"
                Write-OutputColor "  │$("  Current:    $pfCurrent".PadRight(72))│" -color "Info"
                Write-OutputColor "  │$("  Peak:       $pfPeak".PadRight(72))│" -color "Info"
            }
        }
        else {
            Write-OutputColor "  │$("  No pagefile information available.".PadRight(72))│" -color "Warning"
        }

        if (-not $autoManaged -and $null -ne $pagefileSettings) {
            foreach ($pfs in $pagefileSettings) {
                $initMB = $pfs.InitialSize
                $maxMB = $pfs.MaximumSize
                if ($initMB -eq 0 -and $maxMB -eq 0) {
                    Write-OutputColor "  │$("  Size:       System managed on $($pfs.Name)".PadRight(72))│" -color "Info"
                }
                else {
                    Write-OutputColor "  │$("  Initial:    $initMB MB  /  Maximum: $maxMB MB".PadRight(72))│" -color "Info"
                }
            }
        }

        Write-OutputColor "  └────────────────────────────────────────────────────────────────────────┘" -color "Info"
        Write-OutputColor "" -color "Info"

        # --- Section: Display Menu Options ---
        Write-OutputColor "  ┌────────────────────────────────────────────────────────────────────────┐" -color "Info"
        Write-OutputColor "  │$("  OPTIONS".PadRight(72))│" -color "Info"
        Write-OutputColor "  ├────────────────────────────────────────────────────────────────────────┤" -color "Info"
        Write-MenuItem "[1]  System Managed (Automatic)"
        Write-MenuItem "[2]  Custom Size"
        Write-MenuItem "[3]  Move to Different Drive"
        Write-OutputColor "  └────────────────────────────────────────────────────────────────────────┘" -color "Info"
        Write-OutputColor "" -color "Info"
        Write-OutputColor "  [B] ◄ Back" -color "Info"
        Write-OutputColor "" -color "Info"

        $choice = Read-Host "  Select"
        $navResult = Test-NavigationCommand -UserInput $choice
        if ($navResult.ShouldReturn) { return }

        if ($choice -in '1', '2', '3' -and (Test-DryRunStop 'changing the page file' -Pause)) { continue }

        # --- Section: Option Dispatch ---
        switch ("$choice".ToUpper()) {
            "1" {
                # Set to system managed
                if ($autoManaged) {
                    Write-OutputColor "  Pagefile is already system managed." -color "Info"
                    Write-PressEnter
                    continue
                }
                if (-not (Confirm-UserAction -Message "Set pagefile to System Managed? (requires reboot)")) { continue }

                try {
                    # Enable automatic managed pagefile
                    $pfSysCim = Invoke-WithTimeout -ScriptBlock {
                        Get-CimInstance Win32_ComputerSystem -OperationTimeoutSec 8 -ErrorAction Stop
                    } -TimeoutSeconds 10 -Activity "Querying pagefile settings"
                    if ($pfSysCim.TimedOut) {
                        Write-OutputColor "  CIM query timed out." -color "Error"
                        Write-PressEnter
                        continue
                    }
                    $compSysObj = $pfSysCim.Result
                    Set-CimInstance -InputObject $compSysObj -Property @{ AutomaticManagedPagefile = $true } -ErrorAction Stop
                    Write-OutputColor "  Pagefile set to System Managed (Automatic)." -color "Success"
                    Write-OutputColor "  A reboot is required for changes to take effect." -color "Warning"
                    $script:RebootNeeded = $true
                    Add-SessionChange -Category "System" -Description "Set pagefile to System Managed (Automatic)"
                    Clear-MenuCache
                }
                catch {
                    Write-OutputColor "  Failed to set pagefile: $_" -color "Error"
                }
                Write-PressEnter
            }
            "2" {
                # Custom size
                Write-OutputColor "" -color "Info"
                Write-OutputColor "  Enter initial size in MB (minimum 1024):" -color "Info"
                $initialInput = Read-Host "  "
                $navResult = Test-NavigationCommand -UserInput $initialInput
                if ($navResult.ShouldReturn) { continue }
                if (-not ($initialInput -match '^\d+$')) {
                    Write-OutputColor "  Invalid input. Must be a number." -color "Error"
                    Write-PressEnter
                    continue
                }
                $initialMB = 0
                if (-not [int]::TryParse($initialInput, [ref]$initialMB)) {
                    Write-OutputColor "  Value too large or invalid." -color "Error"
                    Write-PressEnter
                    continue
                }
                if ($initialMB -lt 1024) {
                    Write-OutputColor "  Minimum initial size is 1024 MB." -color "Error"
                    Write-PressEnter
                    continue
                }

                Write-OutputColor "  Enter maximum size in MB (must be >= initial size):" -color "Info"
                $maxInput = Read-Host "  "
                $navResult = Test-NavigationCommand -UserInput $maxInput
                if ($navResult.ShouldReturn) { continue }
                if (-not ($maxInput -match '^\d+$')) {
                    Write-OutputColor "  Invalid input. Must be a number." -color "Error"
                    Write-PressEnter
                    continue
                }
                $maxMB = 0
                if (-not [int]::TryParse($maxInput, [ref]$maxMB)) {
                    Write-OutputColor "  Value too large or invalid." -color "Error"
                    Write-PressEnter
                    continue
                }
                if ($maxMB -lt $initialMB) {
                    Write-OutputColor "  Maximum size must be >= initial size ($initialMB MB)." -color "Error"
                    Write-PressEnter
                    continue
                }

                # Validate against available disk space on current pagefile drive. If we can't
                # detect the existing pagefile location, require the operator to pick a target
                # instead of silently defaulting to C: — past pattern would write to C: even
                # when the operator's actual pagefile lived on D:, then the wipe loop below would
                # delete the D: pagefile and the system drive would exhaust under memory pressure.
                $currentDrive = $null
                if ($null -ne $pagefileUsage -and $pagefileUsage.Count -gt 0) {
                    $pfName = "$($pagefileUsage[0].Name)"
                    if ($pfName -match '^([A-Z]:)') {
                        $regexMatches = $matches
                        $currentDrive = $regexMatches[1]
                    }
                }
                if (-not $currentDrive) {
                    Write-OutputColor "" -color "Warning"
                    Write-OutputColor "  Could not detect existing pagefile drive." -color "Warning"
                    Write-OutputColor "  Use option [3] Move pagefile to pick a drive explicitly, or set up a pagefile" -color "Info"
                    Write-OutputColor "  via System Properties → Advanced → Performance → Virtual Memory first." -color "Info"
                    Write-PressEnter
                    continue
                }
                # Invoke-WithTimeout runs in a fresh runspace, so $currentDrive isn't visible
                # via closure. Pass it explicitly via -ArgumentList and a param() block.
                $diskCim = Invoke-WithTimeout -ScriptBlock {
                    param($drive)
                    Get-CimInstance -ClassName Win32_LogicalDisk -Filter "DeviceID='$drive'" -OperationTimeoutSec 8 -ErrorAction SilentlyContinue
                } -TimeoutSeconds 10 -Activity "Checking disk space" -ArgumentList $currentDrive
                $disk = if ($diskCim.TimedOut) { $null } else { $diskCim.Result }
                if ($null -ne $disk) {
                    $freeSpaceMB = [math]::Floor($disk.FreeSpace / 1MB)
                    if ($maxMB -gt $freeSpaceMB) {
                        Write-OutputColor "  Maximum size ($maxMB MB) exceeds available space on $currentDrive ($freeSpaceMB MB free)." -color "Error"
                        Write-PressEnter
                        continue
                    }
                }

                if (-not (Confirm-UserAction -Message "Set pagefile to ${initialMB}MB - ${maxMB}MB on $currentDrive ? (requires reboot)")) { continue }

                try {
                    # Disable automatic management first
                    $compSysObj = Get-CimInstance Win32_ComputerSystem -ErrorAction Stop
                    if ($compSysObj.AutomaticManagedPagefile) {
                        Set-CimInstance -InputObject $compSysObj -Property @{ AutomaticManagedPagefile = $false } -ErrorAction Stop
                    }

                    # Surface ALL existing pagefile settings before wiping them — multi-drive
                    # pagefile configs are common on hypervisors (small one on C:, large on a
                    # fast NVMe scratch volume). The previous code silently removed every drive's
                    # setting and recreated only on $currentDrive, collapsing a 68 GB pagefile
                    # to 8 GB without warning. Now: only remove the setting on $currentDrive,
                    # leaving other drives' pagefiles intact.
                    $existingSettings = @(Get-CimInstance Win32_PageFileSetting -ErrorAction SilentlyContinue)
                    if ($existingSettings.Count -gt 1) {
                        Write-OutputColor "" -color "Warning"
                        Write-OutputColor "  This host has pagefiles on multiple drives:" -color "Warning"
                        foreach ($s in $existingSettings) {
                            Write-OutputColor "    - $($s.Name) (init $($s.InitialSize)MB / max $($s.MaximumSize)MB)" -color "Info"
                        }
                        Write-OutputColor "  Only the $currentDrive pagefile will be modified. Others stay as-is." -color "Info"
                        Write-OutputColor "  Type CONTINUE to confirm:" -color "Warning"
                        $confirm = Read-Host
                        if ($confirm -ne 'CONTINUE') {
                            Write-OutputColor "  Cancelled." -color "Info"
                            continue
                        }
                    }
                    foreach ($existing in $existingSettings) {
                        if ($existing.Name -like "$currentDrive*") {
                            Remove-CimInstance -InputObject $existing -ErrorAction Stop
                        }
                    }

                    # Create new pagefile setting
                    $pfPath = "$currentDrive\pagefile.sys"
                    $null = New-CimInstance -ClassName Win32_PageFileSetting -Property @{
                        Name = $pfPath
                        InitialSize = $initialMB
                        MaximumSize = $maxMB
                    } -ErrorAction Stop

                    Write-OutputColor "  Pagefile set to ${initialMB}MB - ${maxMB}MB on $currentDrive." -color "Success"
                    Write-OutputColor "  A reboot is required for changes to take effect." -color "Warning"
                    $script:RebootNeeded = $true
                    Add-SessionChange -Category "System" -Description "Set custom pagefile: ${initialMB}MB - ${maxMB}MB on $currentDrive"
                    Clear-MenuCache
                }
                catch {
                    Write-OutputColor "  Failed to configure pagefile: $_" -color "Error"
                }
                Write-PressEnter
            }
            "3" {
                # Move to different drive
                Write-OutputColor "" -color "Info"
                Write-OutputColor "  Available drives:" -color "Info"
                Write-OutputColor "" -color "Info"

                $drives = @(Get-CimInstance -ClassName Win32_LogicalDisk -Filter "DriveType=3" -ErrorAction SilentlyContinue)
                if ($drives.Count -eq 0) {
                    Write-OutputColor "  No fixed drives found." -color "Error"
                    Write-PressEnter
                    continue
                }

                $driveIndex = 1
                foreach ($drv in $drives) {
                    $freeGB = [math]::Round($drv.FreeSpace / 1GB, 1)
                    $totalGB = [math]::Round($drv.Size / 1GB, 1)
                    Write-OutputColor "  [$driveIndex] $($drv.DeviceID)  Free: ${freeGB} GB / Total: ${totalGB} GB" -color "Info"
                    $driveIndex++
                }

                Write-OutputColor "" -color "Info"
                Write-OutputColor "  Select target drive number:" -color "Info"
                $driveChoice = Read-Host "  "
                $navResult = Test-NavigationCommand -UserInput $driveChoice
                if ($navResult.ShouldReturn) { continue }
                if (-not ($driveChoice -match '^\d+$') -or [int]$driveChoice -lt 1 -or [int]$driveChoice -gt $drives.Count) {
                    Write-OutputColor "  Invalid selection. Enter 1-$($drives.Count) or B." -color "Error"
                    Write-PressEnter
                    continue
                }

                $targetDrive = $drives[[int]$driveChoice - 1]
                $targetLetter = $targetDrive.DeviceID

                # Check free space (at least 4 GB for pagefile)
                $targetFreeGB = [math]::Round($targetDrive.FreeSpace / 1GB, 1)
                if ($targetFreeGB -lt 4) {
                    Write-OutputColor "  Insufficient free space on $targetLetter (${targetFreeGB} GB). Need at least 4 GB." -color "Error"
                    Write-PressEnter
                    continue
                }

                # Show ALL existing pagefiles before wiping them — same multi-drive concern as
                # the Custom Size path. Move semantics intentionally consolidate to one drive,
                # but the operator deserves to see what they're collapsing.
                $existingSettings = @(Get-CimInstance Win32_PageFileSetting -ErrorAction SilentlyContinue)
                if ($existingSettings.Count -gt 0) {
                    Write-OutputColor "" -color "Info"
                    Write-OutputColor "  Existing pagefile(s) that will be REMOVED:" -color "Warning"
                    foreach ($s in $existingSettings) {
                        Write-OutputColor "    - $($s.Name) (init $($s.InitialSize)MB / max $($s.MaximumSize)MB)" -color "Info"
                    }
                    Write-OutputColor "  Move will consolidate to a single pagefile on $targetLetter." -color "Info"
                }
                if (-not (Confirm-UserAction -Message "Move/consolidate pagefile to $targetLetter ? (requires reboot)")) { continue }

                try {
                    # Disable automatic management
                    $compSysObj = Get-CimInstance Win32_ComputerSystem -ErrorAction Stop
                    if ($compSysObj.AutomaticManagedPagefile) {
                        Set-CimInstance -InputObject $compSysObj -Property @{ AutomaticManagedPagefile = $false } -ErrorAction Stop
                    }

                    # Remove existing pagefile settings (intentional consolidation for Move)
                    if ($null -ne $existingSettings) {
                        foreach ($existing in $existingSettings) {
                            Remove-CimInstance -InputObject $existing -ErrorAction Stop
                        }
                    }

                    # Create new pagefile on target drive (system managed size: 0/0)
                    $pfPath = "$targetLetter\pagefile.sys"
                    $null = New-CimInstance -ClassName Win32_PageFileSetting -Property @{
                        Name = $pfPath
                        InitialSize = 0
                        MaximumSize = 0
                    } -ErrorAction Stop

                    Write-OutputColor "  Pagefile moved to $targetLetter (system managed size)." -color "Success"
                    Write-OutputColor "  A reboot is required for changes to take effect." -color "Warning"
                    $script:RebootNeeded = $true
                    Add-SessionChange -Category "System" -Description "Moved pagefile to $targetLetter"
                    Clear-MenuCache
                }
                catch {
                    Write-OutputColor "  Failed to move pagefile: $_" -color "Error"
                }
                Write-PressEnter
            }
            "B" { return }
            default {
                Write-OutputColor "  Invalid choice. Enter 1-3 or B." -color "Error"
                Start-Sleep -Seconds 1
            }
        }
    }
}

# Configure SNMP service (Server OS only)
function Set-SNMPConfiguration {
    # --- Section: OS Validation ---
    if (-not (Test-WindowsServer)) {
        Write-OutputColor "  SNMP configuration requires Windows Server." -color "Warning"
        return
    }

    # --- Section: Main Configuration Loop ---
    while ($true) {
        if ($script:ReturnToMainMenu) { return }
        Clear-Host

        Write-OutputColor "" -color "Info"
        Write-OutputColor "  ╔════════════════════════════════════════════════════════════════════════╗" -color "Info"
        Write-OutputColor "  ║$(("                       SNMP CONFIGURATION").PadRight(72))║" -color "Info"
        Write-OutputColor "  ╚════════════════════════════════════════════════════════════════════════╝" -color "Info"
        Write-OutputColor "" -color "Info"

        # --- Section: Feature Installation Check ---
        # Check if SNMP feature is installed
        $snmpFeature = Get-WindowsFeature -Name "SNMP-Service" -ErrorAction SilentlyContinue
        $snmpInstalled = ($null -ne $snmpFeature -and $snmpFeature.InstallState -eq "Installed")

        if (-not $snmpInstalled) {
            Write-OutputColor "  ┌────────────────────────────────────────────────────────────────────────┐" -color "Info"
            Write-OutputColor "  │$("  SNMP Service is not installed.".PadRight(72))│" -color "Warning"
            Write-OutputColor "  └────────────────────────────────────────────────────────────────────────┘" -color "Info"
            Write-OutputColor "" -color "Info"

            if (Test-DryRunStop 'installing SNMP' -Pause) { return }
            if (Confirm-UserAction -Message "Install SNMP Service now?") {
                $installResult = Install-WindowsFeatureWithTimeout -FeatureName "SNMP-Service" -DisplayName "SNMP Service" -IncludeManagementTools

                if ($installResult.TimedOut) {
                    Write-OutputColor "  SNMP installation timed out." -color "Error"
                    Add-SessionChange -Category "System" -Description "SNMP Service installation timed out"
                    Clear-MenuCache
                    Write-PressEnter
                    return
                }
                elseif ($installResult.Success) {
                    Write-OutputColor "  SNMP Service installed successfully!" -color "Success"
                    Add-SessionChange -Category "System" -Description "Installed SNMP Service"
                    Clear-MenuCache
                }
                else {
                    Write-OutputColor "  SNMP Service installation failed." -color "Error"
                    Add-SessionChange -Category "System" -Description "SNMP Service installation failed"
                    Clear-MenuCache
                    Write-PressEnter
                    return
                }
            }
            else {
                return
            }
        }

        # --- Section: Configuration Menu Display ---
        # SNMP is installed - show configuration menu
        Write-OutputColor "  ┌────────────────────────────────────────────────────────────────────────┐" -color "Info"
        Write-OutputColor "  │$("  SNMP MANAGEMENT".PadRight(72))│" -color "Info"
        Write-OutputColor "  ├────────────────────────────────────────────────────────────────────────┤" -color "Info"
        Write-MenuItem "[1]  Add Community String"
        Write-MenuItem "[2]  Remove Community String"
        Write-MenuItem "[3]  Configure Permitted Managers"
        Write-MenuItem "[4]  View Current Configuration"
        Write-OutputColor "  └────────────────────────────────────────────────────────────────────────┘" -color "Info"
        Write-OutputColor "" -color "Info"
        Write-OutputColor "  [B] ◄ Back" -color "Info"
        Write-OutputColor "" -color "Info"

        $choice = Read-Host "  Select"
        $navResult = Test-NavigationCommand -UserInput $choice
        if ($navResult.ShouldReturn) { return }

        if ($choice -in '1', '2', '3' -and (Test-DryRunStop 'changing the SNMP settings' -Pause)) { continue }

        # --- Section: Option Dispatch ---
        switch ("$choice".ToUpper()) {
            "1" {
                # Add community string
                $regPath = "HKLM:\SYSTEM\CurrentControlSet\Services\SNMP\Parameters\ValidCommunities"
                if (-not (Test-Path $regPath)) {
                    try {
                        $null = New-Item -Path $regPath -Force -ErrorAction Stop
                    }
                    catch {
                        Write-OutputColor "  Failed to create SNMP registry key: $_" -color "Error"
                        Write-PressEnter
                        continue
                    }
                }

                Write-OutputColor "" -color "Info"
                Write-OutputColor "  Enter community string name:" -color "Info"
                $communityName = Read-Host "  "
                $navResult = Test-NavigationCommand -UserInput $communityName
                if ($navResult.ShouldReturn) { continue }
                if ([string]::IsNullOrWhiteSpace($communityName)) {
                    Write-OutputColor "  Community string name cannot be empty." -color "Error"
                    Write-PressEnter
                    continue
                }

                Write-OutputColor "" -color "Info"
                Write-OutputColor "  Permission level:" -color "Info"
                Write-OutputColor "  [1] READ ONLY  (4)  - Recommended for monitoring" -color "Info"
                Write-OutputColor "  [2] READ WRITE (8)" -color "Info"
                $permChoice = Read-Host "  Select"
                $navResult = Test-NavigationCommand -UserInput $permChoice
                if ($navResult.ShouldReturn) { return }

                $permValue = switch ($permChoice) {
                    "1" { 4 }
                    "2" { 8 }
                    default { 4 }
                }
                $permName = if ($permValue -eq 4) { "READ ONLY" } else { "READ WRITE" }

                try {
                    New-ItemProperty -Path $regPath -Name $communityName -Value $permValue -PropertyType DWord -Force -ErrorAction Stop | Out-Null
                    Write-OutputColor "  Community string '$communityName' added with $permName permission." -color "Success"
                    Add-SessionChange -Category "System" -Description "Added SNMP community string '$communityName' ($permName)"
                    Clear-MenuCache

                    # Restart SNMP service to apply
                    Restart-Service -Name "SNMP" -Force -ErrorAction Stop
                    Write-OutputColor "  SNMP service restarted." -color "Info"
                }
                catch {
                    Write-OutputColor "  Failed to add community string: $_" -color "Error"
                }
                Write-PressEnter
            }
            "2" {
                # Remove community string
                $regPath = "HKLM:\SYSTEM\CurrentControlSet\Services\SNMP\Parameters\ValidCommunities"
                if (-not (Test-Path $regPath)) {
                    Write-OutputColor "  No community strings configured." -color "Info"
                    Write-PressEnter
                    continue
                }

                $communities = Get-ItemProperty -Path $regPath -ErrorAction SilentlyContinue
                $propNames = @($communities.PSObject.Properties | Where-Object { $_.Name -notmatch '^PS' } | Select-Object -ExpandProperty Name)

                if ($propNames.Count -eq 0) {
                    Write-OutputColor "  No community strings configured." -color "Info"
                    Write-PressEnter
                    continue
                }

                Write-OutputColor "" -color "Info"
                Write-OutputColor "  Current community strings:" -color "Info"
                $csIndex = 1
                foreach ($prop in $propNames) {
                    $permVal = $communities.$prop
                    $permStr = if ($permVal -eq 4) { "READ ONLY" } elseif ($permVal -eq 8) { "READ WRITE" } else { "Value=$permVal" }
                    Write-OutputColor "  [$csIndex] $prop ($permStr)" -color "Info"
                    $csIndex++
                }

                Write-OutputColor "" -color "Info"
                Write-OutputColor "  Enter number to remove (or B to cancel):" -color "Info"
                $removeChoice = Read-Host "  "
                $navResult = Test-NavigationCommand -UserInput $removeChoice
                if ($navResult.ShouldReturn) { continue }
                if ([string]::IsNullOrWhiteSpace($removeChoice)) { continue }

                if (-not ($removeChoice -match '^\d+$') -or [int]$removeChoice -lt 1 -or [int]$removeChoice -gt $propNames.Count) {
                    Write-OutputColor "  Invalid selection. Enter 1-$($propNames.Count) or B." -color "Error"
                    Write-PressEnter
                    continue
                }

                $removeName = $propNames[[int]$removeChoice - 1]
                if (Confirm-UserAction -Message "Remove community string '$removeName'?") {
                    try {
                        Remove-ItemProperty -Path $regPath -Name $removeName -Force -ErrorAction Stop
                        Write-OutputColor "  Community string '$removeName' removed." -color "Success"
                        Add-SessionChange -Category "System" -Description "Removed SNMP community string '$removeName'"
                        Clear-MenuCache
                        Restart-Service -Name "SNMP" -Force -ErrorAction Stop
                        Write-OutputColor "  SNMP service restarted." -color "Info"
                    }
                    catch {
                        Write-OutputColor "  Failed to remove community string: $_" -color "Error"
                    }
                }
                Write-PressEnter
            }
            "3" {
                # Configure permitted managers
                $regPath = "HKLM:\SYSTEM\CurrentControlSet\Services\SNMP\Parameters\PermittedManagers"
                if (-not (Test-Path $regPath)) {
                    try {
                        $null = New-Item -Path $regPath -Force -ErrorAction Stop
                    }
                    catch {
                        Write-OutputColor "  Failed to create SNMP registry key: $_" -color "Error"
                        Write-PressEnter
                        continue
                    }
                }

                # Show current permitted managers
                $managers = Get-ItemProperty -Path $regPath -ErrorAction SilentlyContinue
                $managerProps = @($managers.PSObject.Properties | Where-Object { $_.Name -notmatch '^PS' } | Select-Object -ExpandProperty Name)

                Write-OutputColor "" -color "Info"
                if ($managerProps.Count -eq 0) {
                    Write-OutputColor "  No permitted managers configured (all hosts can poll)." -color "Warning"
                }
                else {
                    Write-OutputColor "  Current permitted managers:" -color "Info"
                    foreach ($mgr in $managerProps) {
                        Write-OutputColor "    $mgr = $($managers.$mgr)" -color "Info"
                    }
                }

                Write-OutputColor "" -color "Info"
                Write-OutputColor "  [A] Add Manager    [R] Remove All    [B] ◄ Back" -color "Info"
                $mgrChoice = Read-Host "  Select"
                $navResult = Test-NavigationCommand -UserInput $mgrChoice
                if ($navResult.ShouldReturn) { return }

                switch ("$mgrChoice".ToUpper()) {
                    "A" {
                        Write-OutputColor "  Enter manager IP or hostname:" -color "Info"
                        $mgrHost = Read-Host "  "
                        $navResult = Test-NavigationCommand -UserInput $mgrHost
                        if ($navResult.ShouldReturn) { continue }
                        if ([string]::IsNullOrWhiteSpace($mgrHost)) { continue }
                        # Validate hostname/IP format
                        if ($mgrHost -notmatch '^[a-zA-Z0-9._-]+$') {
                            Write-OutputColor "  Invalid hostname or IP address format." -color "Error"
                            Write-PressEnter
                            continue
                        }

                        # Find next available number
                        $nextNum = 1
                        while ($managerProps -contains "$nextNum") { $nextNum++ }

                        try {
                            New-ItemProperty -Path $regPath -Name "$nextNum" -Value $mgrHost -PropertyType String -Force -ErrorAction Stop | Out-Null
                            Write-OutputColor "  Permitted manager '$mgrHost' added." -color "Success"
                            Add-SessionChange -Category "System" -Description "Added SNMP permitted manager '$mgrHost'"
                            Clear-MenuCache
                            Restart-Service -Name "SNMP" -Force -ErrorAction Stop
                        }
                        catch {
                            Write-OutputColor "  Failed to add manager: $_" -color "Error"
                        }
                        Write-PressEnter
                    }
                    "R" {
                        if ($managerProps.Count -eq 0) { continue }
                        if (Confirm-UserAction -Message "Remove all permitted managers? (all hosts will be able to poll)") {
                            try {
                                foreach ($prop in $managerProps) {
                                    Remove-ItemProperty -Path $regPath -Name $prop -Force -ErrorAction Stop
                                }
                                Write-OutputColor "  All permitted managers removed." -color "Success"
                                Add-SessionChange -Category "System" -Description "Removed all SNMP permitted managers"
                                Clear-MenuCache
                                Restart-Service -Name "SNMP" -Force -ErrorAction Stop
                            }
                            catch {
                                Write-OutputColor "  Failed to remove managers: $_" -color "Error"
                            }
                            Write-PressEnter
                        }
                    }
                    default {
                        Write-OutputColor "  Invalid choice. Enter A, R, or B." -color "Error"
                        Start-Sleep -Seconds 1
                    }
                }
            }
            "4" {
                # View current configuration
                Write-OutputColor "" -color "Info"
                Write-OutputColor "  ┌────────────────────────────────────────────────────────────────────────┐" -color "Info"
                Write-OutputColor "  │$("  SNMP SERVICE STATUS".PadRight(72))│" -color "Info"
                Write-OutputColor "  ├────────────────────────────────────────────────────────────────────────┤" -color "Info"

                # Service status
                $snmpSvc = Get-Service -Name "SNMP" -ErrorAction SilentlyContinue
                $svcStatus = if ($null -ne $snmpSvc) { "$($snmpSvc.Status)" } else { "Not Found" }
                $svcColor = if ($svcStatus -eq "Running") { "Success" } else { "Warning" }
                Write-OutputColor "  │$("  Service:    $svcStatus".PadRight(72))│" -color $svcColor

                # Community strings
                $commRegPath = "HKLM:\SYSTEM\CurrentControlSet\Services\SNMP\Parameters\ValidCommunities"
                if (Test-Path $commRegPath) {
                    $commProps = Get-ItemProperty -Path $commRegPath -ErrorAction SilentlyContinue
                    $commNames = @($commProps.PSObject.Properties | Where-Object { $_.Name -notmatch '^PS' } | Select-Object -ExpandProperty Name)
                    Write-OutputColor "  │$(' '.PadRight(72))│" -color "Info"
                    Write-OutputColor "  │$("  COMMUNITY STRINGS ($($commNames.Count))".PadRight(72))│" -color "Info"
                    foreach ($cName in $commNames) {
                        $cPermVal = $commProps.$cName
                        $cPermStr = if ($cPermVal -eq 4) { "READ ONLY" } elseif ($cPermVal -eq 8) { "READ WRITE" } else { "Permission=$cPermVal" }
                        $lineStr = "    $cName ($cPermStr)"
                        if ($lineStr.Length -gt 69) { $lineStr = $lineStr.Substring(0, 69) + "..." }
                        Write-OutputColor "  │$($lineStr.PadRight(72))│" -color "Info"
                    }
                }
                else {
                    Write-OutputColor "  │$("  No community strings configured.".PadRight(72))│" -color "Warning"
                }

                # Permitted managers
                $mgrRegPath = "HKLM:\SYSTEM\CurrentControlSet\Services\SNMP\Parameters\PermittedManagers"
                if (Test-Path $mgrRegPath) {
                    $mgrProps = Get-ItemProperty -Path $mgrRegPath -ErrorAction SilentlyContinue
                    $mgrNames = @($mgrProps.PSObject.Properties | Where-Object { $_.Name -notmatch '^PS' } | Select-Object -ExpandProperty Name)
                    Write-OutputColor "  │$(' '.PadRight(72))│" -color "Info"
                    Write-OutputColor "  │$("  PERMITTED MANAGERS ($($mgrNames.Count))".PadRight(72))│" -color "Info"
                    if ($mgrNames.Count -eq 0) {
                        Write-OutputColor "  │$("    (none - all hosts can poll)".PadRight(72))│" -color "Warning"
                    }
                    else {
                        foreach ($mName in $mgrNames) {
                            $lineStr = "    $($mgrProps.$mName)"
                            if ($lineStr.Length -gt 69) { $lineStr = $lineStr.Substring(0, 69) + "..." }
                            Write-OutputColor "  │$($lineStr.PadRight(72))│" -color "Info"
                        }
                    }
                }

                Write-OutputColor "  └────────────────────────────────────────────────────────────────────────┘" -color "Info"
                Write-PressEnter
            }
            "B" { return }
            default {
                Write-OutputColor "  Invalid choice. Enter 1-4 or B." -color "Error"
                Start-Sleep -Seconds 1
            }
        }
    }
}

# Install Windows Server Backup feature (Server OS only)
function Install-WindowsServerBackup {
    Clear-Host

    Write-OutputColor "" -color "Info"
    Write-OutputColor "  ╔════════════════════════════════════════════════════════════════════════╗" -color "Info"
    Write-OutputColor "  ║$(("                    WINDOWS SERVER BACKUP").PadRight(72))║" -color "Info"
    Write-OutputColor "  ╚════════════════════════════════════════════════════════════════════════╝" -color "Info"
    Write-OutputColor "" -color "Info"

    if (-not (Test-WindowsServer)) {
        Write-OutputColor "  ┌────────────────────────────────────────────────────────────────────────┐" -color "Info"
        Write-OutputColor "  │$("  Windows Server Backup requires Windows Server OS.".PadRight(72))│" -color "Warning"
        Write-OutputColor "  └────────────────────────────────────────────────────────────────────────┘" -color "Info"
        return
    }

    # Check if already installed
    $wsbFeature = Get-WindowsFeature -Name "Windows-Server-Backup" -ErrorAction SilentlyContinue
    if ($null -ne $wsbFeature -and $wsbFeature.InstallState -eq "Installed") {
        Write-OutputColor "  ┌────────────────────────────────────────────────────────────────────────┐" -color "Info"
        Write-OutputColor "  │$("  Windows Server Backup is already installed.".PadRight(72))│" -color "Success"
        Write-OutputColor "  ├────────────────────────────────────────────────────────────────────────┤" -color "Info"
        Write-OutputColor "  │$(' '.PadRight(72))│" -color "Info"
        Write-OutputColor "  │$("  Use 'wbadmin' from an elevated command prompt to manage backups:".PadRight(72))│" -color "Info"
        Write-OutputColor "  │$("    wbadmin get versions     - List available backups".PadRight(72))│" -color "Info"
        Write-OutputColor "  │$("    wbadmin get items        - List items in a backup".PadRight(72))│" -color "Info"
        Write-OutputColor "  │$("    wbadmin start backup     - Start a one-time backup".PadRight(72))│" -color "Info"
        Write-OutputColor "  │$("    wbadmin start recovery   - Start a recovery operation".PadRight(72))│" -color "Info"
        Write-OutputColor "  │$(' '.PadRight(72))│" -color "Info"
        Write-OutputColor "  │$("  Or open 'Windows Server Backup' from Server Manager > Tools.".PadRight(72))│" -color "Info"
        Write-OutputColor "  └────────────────────────────────────────────────────────────────────────┘" -color "Info"
        return
    }

    Write-OutputColor "  ┌────────────────────────────────────────────────────────────────────────┐" -color "Info"
    Write-OutputColor "  │$("  Windows Server Backup is not installed.".PadRight(72))│" -color "Warning"
    Write-OutputColor "  │$(' '.PadRight(72))│" -color "Info"
    Write-OutputColor "  │$("  This feature provides backup and recovery capabilities for".PadRight(72))│" -color "Info"
    Write-OutputColor "  │$("  Windows Server including volumes, files, and system state.".PadRight(72))│" -color "Info"
    Write-OutputColor "  └────────────────────────────────────────────────────────────────────────┘" -color "Info"
    Write-OutputColor "" -color "Info"

    if (Test-DryRunStop 'installing Windows Server Backup') { return }
    if (-not (Confirm-UserAction -Message "Install Windows Server Backup?")) {
        Write-OutputColor "  Installation cancelled." -color "Info"
        return
    }

    try {
        Write-OutputColor "  Installing Windows Server Backup... This may take several minutes." -color "Info"

        $installResult = Install-WindowsFeatureWithTimeout -FeatureName "Windows-Server-Backup" -DisplayName "Windows Server Backup" -IncludeManagementTools

        if ($installResult.TimedOut) {
            Write-OutputColor "  Installation timed out." -color "Error"
            Add-SessionChange -Category "System" -Description "Windows Server Backup installation timed out"
            Clear-MenuCache
            return
        }
        elseif ($installResult.Success) {
            Write-OutputColor "" -color "Info"
            Write-OutputColor "  ┌────────────────────────────────────────────────────────────────────────┐" -color "Info"
            Write-OutputColor "  │$("  Windows Server Backup installed successfully!".PadRight(72))│" -color "Success"
            Write-OutputColor "  ├────────────────────────────────────────────────────────────────────────┤" -color "Info"
            Write-OutputColor "  │$(' '.PadRight(72))│" -color "Info"
            Write-OutputColor "  │$("  Getting started with wbadmin:".PadRight(72))│" -color "Info"
            Write-OutputColor "  │$("    wbadmin get versions     - List available backups".PadRight(72))│" -color "Info"
            Write-OutputColor "  │$("    wbadmin get items        - List items in a backup".PadRight(72))│" -color "Info"
            Write-OutputColor "  │$("    wbadmin start backup     - Start a one-time backup".PadRight(72))│" -color "Info"
            Write-OutputColor "  │$("    wbadmin start recovery   - Start a recovery operation".PadRight(72))│" -color "Info"
            Write-OutputColor "  │$(' '.PadRight(72))│" -color "Info"
            Write-OutputColor "  │$("  Or open 'Windows Server Backup' from Server Manager > Tools.".PadRight(72))│" -color "Info"
            Write-OutputColor "  └────────────────────────────────────────────────────────────────────────┘" -color "Info"
            Add-SessionChange -Category "System" -Description "Installed Windows Server Backup"
            Clear-MenuCache
        }
        else {
            Write-OutputColor "  Windows Server Backup installation failed." -color "Error"
            Add-SessionChange -Category "System" -Description "Windows Server Backup installation failed"
            Clear-MenuCache
        }
    }
    catch {
        Write-OutputColor "  Failed to install Windows Server Backup: $_" -color "Error"
    }
}

# Certificate management submenu
function Show-CertificateMenu {
    while ($true) {
        if ($script:ReturnToMainMenu) { return }
        Clear-Host

        Write-OutputColor "" -color "Info"
        Write-OutputColor "  ╔════════════════════════════════════════════════════════════════════════╗" -color "Info"
        Write-OutputColor "  ║$(("                      CERTIFICATE MANAGEMENT").PadRight(72))║" -color "Info"
        Write-OutputColor "  ╚════════════════════════════════════════════════════════════════════════╝" -color "Info"
        Write-OutputColor "" -color "Info"

        Write-OutputColor "  ┌────────────────────────────────────────────────────────────────────────┐" -color "Info"
        Write-OutputColor "  │$("  ACTIONS".PadRight(72))│" -color "Info"
        Write-OutputColor "  ├────────────────────────────────────────────────────────────────────────┤" -color "Info"
        Write-MenuItem "[1]  View Certificates"
        Write-MenuItem "[2]  Check Expiring Certificates (30 days)"
        Write-MenuItem "[3]  Export Certificate"
        Write-OutputColor "  └────────────────────────────────────────────────────────────────────────┘" -color "Info"
        Write-OutputColor "" -color "Info"
        Write-OutputColor "  [B] ◄ Back" -color "Info"
        Write-OutputColor "" -color "Info"

        $choice = Read-Host "  Select"
        $navResult = Test-NavigationCommand -UserInput $choice
        if ($navResult.ShouldReturn) { return }

        switch ("$choice".ToUpper()) {
            "1" {
                # View certificates
                Clear-Host
                Write-OutputColor "" -color "Info"
                Write-OutputColor "  ╔════════════════════════════════════════════════════════════════════════╗" -color "Info"
                Write-OutputColor "  ║$(("                    LOCAL MACHINE CERTIFICATES").PadRight(72))║" -color "Info"
                Write-OutputColor "  ╚════════════════════════════════════════════════════════════════════════╝" -color "Info"
                Write-OutputColor "" -color "Info"

                $certs = @(Get-ChildItem Cert:\LocalMachine\My -ErrorAction SilentlyContinue)

                if ($certs.Count -eq 0) {
                    Write-OutputColor "  ┌────────────────────────────────────────────────────────────────────────┐" -color "Info"
                    Write-OutputColor "  │$("  No certificates found in LocalMachine\My store.".PadRight(72))│" -color "Warning"
                    Write-OutputColor "  └────────────────────────────────────────────────────────────────────────┘" -color "Info"
                }
                else {
                    Write-OutputColor "  Found $($certs.Count) certificate(s) in LocalMachine\My:" -color "Info"
                    Write-OutputColor "" -color "Info"

                    $certIndex = 1
                    foreach ($cert in $certs) {
                        $subject = if ($cert.Subject -and $cert.Subject.Length -gt 50) { $cert.Subject.Substring(0, 47) + "..." } elseif ($cert.Subject) { "$($cert.Subject)" } else { "(no subject)" }
                        $thumbprint = "$($cert.Thumbprint)"
                        $expiry = $cert.NotAfter.ToString("yyyy-MM-dd")
                        $isExpired = ($cert.NotAfter -lt (Get-Date))
                        $statusText = if ($isExpired) { "EXPIRED" } else { "Valid" }
                        $statusColor = if ($isExpired) { "Error" } else { "Success" }

                        Write-OutputColor "  ┌────────────────────────────────────────────────────────────────────────┐" -color "Info"
                        Write-OutputColor "  │$("  [$certIndex] $subject".PadRight(72))│" -color "Info"
                        Write-OutputColor "  │$("      Thumbprint: $thumbprint".PadRight(72))│" -color "Info"
                        Write-OutputColor "  │$("      Expires:    $expiry  [$statusText]".PadRight(72))│" -color $statusColor
                        Write-OutputColor "  └────────────────────────────────────────────────────────────────────────┘" -color "Info"
                        $certIndex++
                    }
                }
                Write-PressEnter
            }
            "2" {
                # Check expiring certificates
                Clear-Host
                Write-OutputColor "" -color "Info"
                Write-OutputColor "  ╔════════════════════════════════════════════════════════════════════════╗" -color "Info"
                Write-OutputColor "  ║$(("                   EXPIRING CERTIFICATES (30 DAYS)").PadRight(72))║" -color "Info"
                Write-OutputColor "  ╚════════════════════════════════════════════════════════════════════════╝" -color "Info"
                Write-OutputColor "" -color "Info"

                $certs = @(Get-ChildItem Cert:\LocalMachine\My -ErrorAction SilentlyContinue)
                $thresholdDate = (Get-Date).AddDays(30)
                $expiringCerts = @($certs | Where-Object { $_.NotAfter -le $thresholdDate })
                $expiredCerts = @($expiringCerts | Where-Object { $_.NotAfter -lt (Get-Date) })
                $soonExpiring = @($expiringCerts | Where-Object { $_.NotAfter -ge (Get-Date) })

                Write-OutputColor "  ┌────────────────────────────────────────────────────────────────────────┐" -color "Info"
                Write-OutputColor "  │$("  SUMMARY".PadRight(72))│" -color "Info"
                Write-OutputColor "  ├────────────────────────────────────────────────────────────────────────┤" -color "Info"
                Write-OutputColor "  │$("  Total certificates:    $($certs.Count)".PadRight(72))│" -color "Info"

                $expiredColor = if ($expiredCerts.Count -gt 0) { "Error" } else { "Success" }
                Write-OutputColor "  │$("  Already expired:       $($expiredCerts.Count)".PadRight(72))│" -color $expiredColor

                $soonColor = if ($soonExpiring.Count -gt 0) { "Warning" } else { "Success" }
                Write-OutputColor "  │$("  Expiring within 30d:   $($soonExpiring.Count)".PadRight(72))│" -color $soonColor
                Write-OutputColor "  └────────────────────────────────────────────────────────────────────────┘" -color "Info"

                if ($expiringCerts.Count -gt 0) {
                    Write-OutputColor "" -color "Info"
                    foreach ($cert in $expiringCerts) {
                        $subject = if ($cert.Subject -and $cert.Subject.Length -gt 50) { $cert.Subject.Substring(0, 47) + "..." } elseif ($cert.Subject) { "$($cert.Subject)" } else { "(no subject)" }
                        $expiry = $cert.NotAfter.ToString("yyyy-MM-dd HH:mm")
                        $isExpired = ($cert.NotAfter -lt (Get-Date))
                        $daysLeft = [math]::Ceiling(($cert.NotAfter - (Get-Date)).TotalDays)
                        $statusText = if ($isExpired) { "EXPIRED" } else { "$daysLeft days left" }
                        $statusColor = if ($isExpired) { "Error" } else { "Warning" }

                        Write-OutputColor "  ┌────────────────────────────────────────────────────────────────────────┐" -color "Info"
                        Write-OutputColor "  │$("  $subject".PadRight(72))│" -color $statusColor
                        Write-OutputColor "  │$("    Thumbprint: $($cert.Thumbprint)".PadRight(72))│" -color "Info"
                        Write-OutputColor "  │$("    Expires:    $expiry  [$statusText]".PadRight(72))│" -color $statusColor
                        Write-OutputColor "  └────────────────────────────────────────────────────────────────────────┘" -color "Info"
                    }
                }
                else {
                    Write-OutputColor "" -color "Info"
                    Write-OutputColor "  No certificates expiring within 30 days." -color "Success"
                }
                Write-PressEnter
            }
            "3" {
                # Export certificate
                $certs = @(Get-ChildItem Cert:\LocalMachine\My -ErrorAction SilentlyContinue)
                if ($certs.Count -eq 0) {
                    Write-OutputColor "  No certificates found to export." -color "Warning"
                    Write-PressEnter
                    continue
                }

                Write-OutputColor "" -color "Info"
                Write-OutputColor "  Certificates available for export:" -color "Info"
                Write-OutputColor "" -color "Info"

                $certIndex = 1
                foreach ($cert in $certs) {
                    $subject = if ($cert.Subject -and $cert.Subject.Length -gt 50) { $cert.Subject.Substring(0, 47) + "..." } elseif ($cert.Subject) { "$($cert.Subject)" } else { "(no subject)" }
                    Write-OutputColor "  [$certIndex] $subject" -color "Info"
                    Write-OutputColor "       Thumbprint: $($cert.Thumbprint)" -color "Info"
                    $certIndex++
                }

                Write-OutputColor "" -color "Info"
                Write-OutputColor "  Enter certificate number to export (or B to cancel):" -color "Info"
                $certChoice = Read-Host "  "
                $navResult = Test-NavigationCommand -UserInput $certChoice
                if ($navResult.ShouldReturn) { continue }
                if ([string]::IsNullOrWhiteSpace($certChoice)) { continue }

                if (-not ($certChoice -match '^\d+$') -or [int]$certChoice -lt 1 -or [int]$certChoice -gt $certs.Count) {
                    Write-OutputColor "  Invalid selection. Enter 1-$($certs.Count) or B." -color "Error"
                    Write-PressEnter
                    continue
                }

                $selectedCert = $certs[[int]$certChoice - 1]

                # Determine export path
                $exportDir = $script:TempPath
                if (-not (Test-Path -LiteralPath $exportDir)) {
                    $null = New-Item -Path $exportDir -ItemType Directory -Force -ErrorAction SilentlyContinue
                }

                $safeName = if ($selectedCert.Thumbprint -and $selectedCert.Thumbprint.Length -ge 8) { $selectedCert.Thumbprint.Substring(0, 8) } else { "cert_export" }
                $exportPath = Join-Path $exportDir "$safeName.cer"

                Write-OutputColor "" -color "Info"
                Write-OutputColor "  Export path: $exportPath" -color "Info"
                Write-OutputColor "  (Certificate will be exported as DER-encoded .cer, no private key)" -color "Info"

                if (-not (Confirm-UserAction -Message "Export this certificate?")) { continue }

                try {
                    $null = Export-Certificate -Cert $selectedCert -FilePath $exportPath -Type CERT -Force -ErrorAction Stop
                    Write-OutputColor "  Certificate exported to: $exportPath" -color "Success"
                    Add-SessionChange -Category "System" -Description "Exported certificate $($selectedCert.Thumbprint) to $exportPath"
                }
                catch {
                    Write-OutputColor "  Failed to export certificate: $_" -color "Error"
                }
                Write-PressEnter
            }
            "B" { return }
            default {
                Write-OutputColor "  Invalid choice. Enter 1-3 or B." -color "Error"
                Start-Sleep -Seconds 1
            }
        }
    }
}

# Show Operations submenu — continued in 56-OperationsMenu.ps1 (same QOL region)
#endregion