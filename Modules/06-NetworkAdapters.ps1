#region ===== NETWORK ADAPTER FUNCTIONS =====
function Select-PhysicalAdapters {
    while ($true) {
        if ($script:ReturnToMainMenu) { return }
        Clear-Host
        Write-CenteredOutput "Select Physical Adapters" -color "Info"

        # Show ALL physical adapters (up and down) for SET selection
        $adapters = Get-NetAdapter -ErrorAction SilentlyContinue | Where-Object {
            $_.Name -notlike "vEthernet*" -and
            $_.InterfaceDescription -notlike "*Hyper-V*" -and
            $_.InterfaceDescription -notlike "*Virtual*"
        }

        if ($null -eq $adapters -or @($adapters).Count -eq 0) {
            Write-RackStackError -Code "RS-2001"
            return $null
        }

        # Calculate dynamic column widths
        $columnWidths = @{
            Index = [Math]::Max(5, ($adapters.InterfaceIndex | ForEach-Object { $_.ToString().Length } | Measure-Object -Maximum).Maximum)
            Name = [Math]::Max(12, ($adapters.Name | ForEach-Object { $_.Length } | Measure-Object -Maximum).Maximum)
            Description = [Math]::Max(15, ($adapters.InterfaceDescription | ForEach-Object { $_.Length } | Measure-Object -Maximum).Maximum)
            Status = 8
        }

        Show-AdapterHealthSummary
        Show-AdaptersTable -adapters $adapters -columnWidths $columnWidths

        Write-OutputColor "  Enter adapter index numbers separated by commas (e.g., 1,2) or type 'all' for all adapters:" -color "Warning"
        Write-OutputColor "  (Type 'R' to refresh, 'back' to cancel)" -color "Debug"
        $selection = Read-Host

        # Check for refresh
        if ($selection -match '^[Rr]$' -or $selection -eq 'refresh') {
            continue
        }

        # Check for navigation commands
        $navResult = Test-NavigationCommand -UserInput $selection
        if ($navResult.ShouldReturn) {
            return $null
        }

        if ([string]::IsNullOrWhiteSpace($selection)) {
            return $null
        }

        if ($selection -match '^(all|a)$') {
            return $adapters
        }

        $selectedIndexes = $selection -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ -match '^\d+$' } | ForEach-Object { [int]$_ }
        $selectedAdapters = $adapters | Where-Object { $_.InterfaceIndex -in $selectedIndexes }

        if ($null -eq $selectedAdapters -or @($selectedAdapters).Count -eq 0) {
            Write-OutputColor "  No valid adapters selected." -color "Error"
            Start-Sleep -Seconds 1
            continue
        }

        return $selectedAdapters
    }
}

# Function to select a host network adapter (vEthernet adapters)
function Select-Host-Network-Adapter {
    while ($true) {
        if ($script:ReturnToMainMenu) { return }
        Clear-Host
        Write-CenteredOutput "Select Host Network Adapter" -color "Info"

        # Show ALL vEthernet adapters (up and down)
        $adapters = Get-NetAdapter -ErrorAction SilentlyContinue | Where-Object { $_.Name -like "vEthernet*" }

        if ($null -eq $adapters -or @($adapters).Count -eq 0) {
            Write-OutputColor "  No virtual adapters found. Please create a Switch Embedded Team first." -color "Error"
            return $null
        }

        # Calculate dynamic column widths
        $columnWidths = @{
            Index = [Math]::Max(5, ($adapters.InterfaceIndex | ForEach-Object { $_.ToString().Length } | Measure-Object -Maximum).Maximum)
            Name = [Math]::Max(12, ($adapters.Name | ForEach-Object { $_.Length } | Measure-Object -Maximum).Maximum)
            Description = [Math]::Max(15, ($adapters.InterfaceDescription | ForEach-Object { $_.Length } | Measure-Object -Maximum).Maximum)
            Status = 8
        }

        Show-AdaptersTable -adapters $adapters -columnWidths $columnWidths

        Write-OutputColor "  Enter adapter Index, or 'R' to refresh, 'B' to go back:" -color "Warning"
        $selection = Read-Host

        # Check for refresh
        if ($selection -match '^[Rr]$' -or $selection -ieq 'refresh') {
            continue
        }

        # Check for back using navigation helper
        $navResult = Test-NavigationCommand -UserInput $selection
        if ($navResult.ShouldReturn) {
            return $null
        }

        if ([string]::IsNullOrWhiteSpace($selection)) {
            return $null
        }

        if ($selection -notmatch '^\d+$') {
            Write-OutputColor "  Invalid selection. Press Enter to try again..." -color "Error"
            Read-Host
            continue
        }

        $selectedAdapter = $adapters | Where-Object { $_.InterfaceIndex -eq [int]$selection }

        if ($null -eq $selectedAdapter) {
            Write-OutputColor "  Invalid selection. Press Enter to try again..." -color "Error"
            Read-Host
            continue
        }

        return $selectedAdapter.Name
    }
}

# Function to select a physical network adapter (non-vEthernet adapters)
function Select-Physical-Network-Adapter {
    while ($true) {
        if ($script:ReturnToMainMenu) { return }
        Clear-Host
        Write-CenteredOutput "Select Physical Network Adapter" -color "Info"

        # Show ALL non-vEthernet adapters (up and down)
        $adapters = Get-NetAdapter -ErrorAction SilentlyContinue | Where-Object { $_.Name -notlike "vEthernet*" }

        if ($null -eq $adapters -or @($adapters).Count -eq 0) {
            Write-OutputColor "  No network adapters found." -color "Error"
            return $null
        }

        # Calculate dynamic column widths
        $columnWidths = @{
            Index = [Math]::Max(5, ($adapters.InterfaceIndex | ForEach-Object { $_.ToString().Length } | Measure-Object -Maximum).Maximum)
            Name = [Math]::Max(12, ($adapters.Name | ForEach-Object { $_.Length } | Measure-Object -Maximum).Maximum)
            Description = [Math]::Max(15, ($adapters.InterfaceDescription | ForEach-Object { $_.Length } | Measure-Object -Maximum).Maximum)
            Status = 8
        }

        Show-AdaptersTable -adapters $adapters -columnWidths $columnWidths

        Write-OutputColor "  Enter adapter Index, or 'R' to refresh, 'B' to go back:" -color "Warning"
        $selection = Read-Host

        # Check for refresh
        if ($selection -match '^[Rr]$' -or $selection -ieq 'refresh') {
            continue
        }

        # Check for back using navigation helper
        $navResult = Test-NavigationCommand -UserInput $selection
        if ($navResult.ShouldReturn) {
            return $null
        }

        if ([string]::IsNullOrWhiteSpace($selection)) {
            return $null
        }

        if ($selection -notmatch '^\d+$') {
            Write-OutputColor "  Invalid selection. Press Enter to try again..." -color "Error"
            Read-Host
            continue
        }

        $selectedAdapter = $adapters | Where-Object { $_.InterfaceIndex -eq [int]$selection }

        if ($null -eq $selectedAdapter) {
            Write-OutputColor "  Invalid selection. Press Enter to try again..." -color "Error"
            Read-Host
            continue
        }

        return $selectedAdapter.Name
    }
}

# Function to select iSCSI adapters (shows all adapters including down)
function Select-iSCSI-Adapters {
    while ($true) {
        if ($script:ReturnToMainMenu) { return }
        Clear-Host
        Write-CenteredOutput "Select iSCSI Adapters" -color "Info"

        # Show ALL physical adapters regardless of status (up and down)
        $adapters = Get-NetAdapter -ErrorAction SilentlyContinue | Where-Object {
            $_.Name -notlike "vEthernet*" -and
            $_.InterfaceDescription -notlike "*Hyper-V*"
        }

        if ($null -eq $adapters -or @($adapters).Count -eq 0) {
            Write-OutputColor "  No adapters found for iSCSI configuration." -color "Error"
            return $null
        }

        # Calculate dynamic column widths
        $columnWidths = @{
            Index = [Math]::Max(5, ($adapters.InterfaceIndex | ForEach-Object { $_.ToString().Length } | Measure-Object -Maximum).Maximum)
            Name = [Math]::Max(12, ($adapters.Name | ForEach-Object { $_.Length } | Measure-Object -Maximum).Maximum)
            Description = [Math]::Max(15, ($adapters.InterfaceDescription | ForEach-Object { $_.Length } | Measure-Object -Maximum).Maximum)
            Status = 8
        }

        Show-AdaptersTable -adapters $adapters -columnWidths $columnWidths

        Write-OutputColor "  Enter adapter index numbers for iSCSI (comma-separated, e.g., 1,2):" -color "Warning"
        Write-OutputColor "(Type 'R' to refresh, 'back' to cancel)" -color "Debug"
        $selection = Read-Host

        # Check for refresh
        if ($selection -match '^[Rr]$' -or $selection -eq 'refresh') {
            continue
        }

        # Check for navigation commands
        $navResult = Test-NavigationCommand -UserInput $selection
        if ($navResult.ShouldReturn) {
            return $null
        }

        if ([string]::IsNullOrWhiteSpace($selection)) {
            return $null
        }

        $selectedIndexes = $selection -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ -match '^\d+$' } | ForEach-Object { [int]$_ }
        $selectedAdapters = $adapters | Where-Object { $_.InterfaceIndex -in $selectedIndexes }

        if ($null -eq $selectedAdapters -or @($selectedAdapters).Count -eq 0) {
            Write-OutputColor "  No valid adapters selected." -color "Error"
            Start-Sleep -Seconds 1
            continue
        }

        return $selectedAdapters
    }
}

# Function to format link speed for display
function Format-LinkSpeed {
    param (
        [Parameter(Mandatory=$true)]
        $SpeedBps
    )

    if ($null -eq $SpeedBps -or $SpeedBps -eq 0 -or $SpeedBps -eq "") {
        return "N/A"
    }

    try {
        # Convert from bps to readable format
        $speed = [decimal]$SpeedBps

        if ($speed -ge 1000000000000) {
            return "{0:N0} Tbps" -f ($speed / 1000000000000)
        }
        elseif ($speed -ge 1000000000) {
            return "{0:N0} Gbps" -f ($speed / 1000000000)
        }
        elseif ($speed -ge 1000000) {
            return "{0:N0} Mbps" -f ($speed / 1000000)
        }
        elseif ($speed -ge 1000) {
            return "{0:N0} Kbps" -f ($speed / 1000)
        }
        else {
            return "{0:N0} bps" -f $speed
        }
    }
    catch {
        return "N/A"
    }
}

# Function to show overall network adapter health summary
function Show-AdapterHealthSummary {
    Write-OutputColor "`n  Network Adapter Health:" -color "Info"

    try {
        $adapters = Get-NetAdapter -ErrorAction SilentlyContinue
        $physical = @($adapters | Where-Object { $_.Virtual -eq $false })
        $virtual = @($adapters | Where-Object { $_.Virtual -eq $true })

        Write-OutputColor "  Physical: $($physical.Count), Virtual: $($virtual.Count)" -color "Info"

        foreach ($adapter in $physical) {
            $status = $adapter.Status.ToString()
            $color = switch ($status) {
                'Up'           { "Success" }
                'Disconnected' { "Error" }
                'Disabled'     { "Warning" }
                default        { "Info" }
            }

            $name = if ($adapter.Name.Length -gt 20) { $adapter.Name.Substring(0, 17) + "..." } else { $adapter.Name }
            $driver = if (-not [string]::IsNullOrWhiteSpace($adapter.DriverVersion)) { " (Driver: $($adapter.DriverVersion))" } else { "" }

            Write-OutputColor "  $name  $($adapter.LinkSpeed)  $status$driver" -color $color

            # Check for errors (best-effort — some virtual/loopback adapters don't expose stats)
            try {
                foreach ($count in Get-AdapterErrorCount -Name $adapter.Name -ErrorAction Stop) {
                    $errors = $count.InErrors + $count.OutErrors
                    if ($errors -gt 0) {
                        Write-OutputColor "    Errors: $errors (In: $($count.InErrors), Out: $($count.OutErrors))" -color "Warning"
                    }
                }
            } catch {
                Write-OutputColor "    Stats unavailable: $($_.Exception.Message)" -color "Debug"
            }
        }
    } catch {
        Write-OutputColor "  Could not check adapters: $($_.Exception.Message)" -color "Warning"
    }
}

# Errors and dropped packets of each adapter since it started. In Windows, they're called
# ReceivedPacketErrors, OutboundPacketErrors, ReceivedDiscardedPackets, and OutboundDiscardedPackets.
# A busy adapter drops a packet now and then, so that's only too many from 1 in 1,000.
function Get-AdapterErrorCount {
    [CmdletBinding()]
    param([string]$Name)

    $which = @{ ErrorAction = $ErrorActionPreference }
    if ($Name) { $which.Name = $Name }
    foreach ($stat in Get-NetAdapterStatistics @which) {
        $errors = 0 + $stat.ReceivedPacketErrors + $stat.OutboundPacketErrors
        $dropped = 0 + $stat.ReceivedDiscardedPackets + $stat.OutboundDiscardedPackets
        $packets = 0 + $stat.ReceivedUnicastPackets + $stat.ReceivedMulticastPackets + $stat.ReceivedBroadcastPackets + $stat.SentUnicastPackets + $stat.SentMulticastPackets + $stat.SentBroadcastPackets
        [PSCustomObject]@{
            Name        = $stat.Name
            InErrors    = 0 + $stat.ReceivedPacketErrors
            OutErrors   = 0 + $stat.OutboundPacketErrors
            InDiscards  = 0 + $stat.ReceivedDiscardedPackets
            OutDiscards = 0 + $stat.OutboundDiscardedPackets
            TooMany     = $errors -gt 100 -or ($dropped -gt 100 -and $dropped * 1000 -gt $packets)
        }
    }
}

# Function to display adapters in a formatted table
function Show-AdaptersTable {
    param (
        [Parameter(Mandatory=$true)]
        $adapters,
        [Parameter(Mandatory=$true)]
        [hashtable]$columnWidths
    )

    # Add Speed and MAC column widths; widen Status for "Disconnected"
    $speedWidth = 10
    $statusWidth = 12  # Wide enough for "Disconnected"
    $macWidth = 17     # "AA-BB-CC-DD-EE-FF"
    $totalWidth = $columnWidths.Index + $columnWidths.Name + $columnWidths.Description + $statusWidth + $speedWidth + $macWidth + 20
    $separator = "-" * $totalWidth

    $headerFormat = "| {0,-$($columnWidths.Index)} | {1,-$($columnWidths.Name)} | {2,-$($columnWidths.Description)} | {3,-$($statusWidth)} | {4,-$($speedWidth)} | {5,-$($macWidth)} |"

    Write-OutputColor $separator -color "Info"
    Write-OutputColor ($headerFormat -f "Index", "Name", "Description", "Status", "Speed", "MAC Address") -color "Info"
    Write-OutputColor $separator -color "Info"

    foreach ($adapter in $adapters) {
        $desc = if ($adapter.InterfaceDescription) { $adapter.InterfaceDescription } else { "" }
        if ($desc.Length -gt $columnWidths.Description) {
            $desc = $desc.Substring(0, $columnWidths.Description - 3) + "..."
        }

        # Get link speed - use Speed property (in bps), not LinkSpeed
        $speedValue = $adapter.Speed
        if ($adapter.Status -ne "Up") {
            $speed = "N/A"
        }
        else {
            $speed = Format-LinkSpeed -SpeedBps $speedValue
        }

        # MAC address
        $mac = if ($adapter.MacAddress) { $adapter.MacAddress } else { "N/A" }

        # Color based on status
        $statusColor = switch ($adapter.Status) {
            "Up" { "Success" }
            "Down" { "Error" }
            "Disabled" { "Error" }
            default { "Warning" }
        }

        Write-OutputColor "| $("$($adapter.InterfaceIndex)".PadRight($columnWidths.Index)) | $("$($adapter.Name)".PadRight($columnWidths.Name)) | $($desc.PadRight($columnWidths.Description)) | $("$($adapter.Status)".PadRight($statusWidth)) | $($speed.PadRight($speedWidth)) | $($mac.PadRight($macWidth)) |" -color $statusColor
    }

    Write-OutputColor $separator -color "Info"
}

# Function to show current adapter status after configuration
function Show-AdapterStatus {
    param (
        [Parameter(Mandatory=$true)]
        [ValidateNotNullOrEmpty()]
        [string]$AdapterName
    )

    Write-OutputColor "`n--- Updated Configuration ---" -color "Info"

    $adapter = Get-NetAdapter -Name $AdapterName -ErrorAction SilentlyContinue
    if (-not $adapter) {
        Write-OutputColor "  Could not retrieve adapter status." -color "Warning"
        return
    }

    Write-OutputColor "  Adapter: $AdapterName" -color "Info"
    Write-OutputColor "  Status: $($adapter.Status)" -color $(if ($adapter.Status -eq "Up") { "Success" } else { "Warning" })

    $ipConfig = Get-NetIPAddress -InterfaceAlias $AdapterName -AddressFamily IPv4 -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($ipConfig) {
        Write-OutputColor "  IPv4: $($ipConfig.IPAddress)/$($ipConfig.PrefixLength)" -color "Success"
    }

    $gateway = Get-NetRoute -InterfaceAlias $AdapterName -DestinationPrefix "0.0.0.0/0" -ErrorAction SilentlyContinue
    if ($gateway) {
        Write-OutputColor "  Gateway: $($gateway.NextHop)" -color "Success"
    }

    $dns = Get-DnsClientServerAddress -InterfaceAlias $AdapterName -AddressFamily IPv4 -ErrorAction SilentlyContinue
    if ($dns -and $dns.ServerAddresses) {
        Write-OutputColor "  DNS: $($dns.ServerAddresses -join ', ')" -color "Success"
    }

    Write-OutputColor "-----------------------------" -color "Info"
}
#endregion