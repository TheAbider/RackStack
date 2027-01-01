#region ===== iSCSI CONFIGURATION =====
# Function to test which iSCSI side a single adapter connects to
function Test-iSCSIAdapterSide {
    param(
        [Parameter(Mandatory=$true)]
        [string]$AdapterName,
        [Parameter(Mandatory=$true)]
        [string]$TempIP,
        [string]$Subnet = $script:iSCSISubnet
    )

    $result = @{
        Adapter    = $AdapterName
        AReachable = 0
        BReachable = 0
        ATotal     = 0
        BTotal     = 0
        Side       = "None"
    }

    # Determine A-side and B-side targets from SANTargetMappings
    $aSideTargets = @()
    $bSideTargets = @()
    foreach ($mapping in $script:SANTargetMappings) {
        $ip = "$Subnet.$($mapping.Suffix)"
        if ($mapping.Label -match '^A') {
            $aSideTargets += $ip
        } else {
            $bSideTargets += $ip
        }
    }
    $result.ATotal = $aSideTargets.Count
    $result.BTotal = $bSideTargets.Count

    # Save original adapter configuration before any IP manipulation
    $originalIPs = Get-NetIPAddress -InterfaceAlias $AdapterName -AddressFamily IPv4 -ErrorAction SilentlyContinue
    $originalGateway = Get-NetIPConfiguration -InterfaceAlias $AdapterName -ErrorAction SilentlyContinue

    # Restore original IP configuration if side detection fails
    $restoreOriginalConfig = {
        if ($null -ne $originalIPs) {
            foreach ($origIP in @($originalIPs)) {
                try {
                    New-NetIPAddress -InterfaceAlias $AdapterName -IPAddress $origIP.IPAddress -PrefixLength $origIP.PrefixLength -ErrorAction SilentlyContinue | Out-Null
                }
                catch {
                    # Best-effort restore - log but continue
                }
            }
        }
        if ($null -ne $originalGateway -and $null -ne $originalGateway.IPv4DefaultGateway) {
            foreach ($gw in @($originalGateway.IPv4DefaultGateway)) {
                try {
                    New-NetRoute -InterfaceAlias $AdapterName -DestinationPrefix "0.0.0.0/0" -NextHop $gw.NextHop -ErrorAction SilentlyContinue | Out-Null
                }
                catch {
                    # Best-effort restore - log but continue
                }
            }
        }
    }

    # Refuse to run on an adapter that owns the default route. The original
    # implementation wiped all IPv4 from the target NIC and assigned a temp IP for
    # ping testing; if the target was the operator's management/RDP NIC this kicked
    # them off the box. Side detection is intended for dedicated iSCSI NICs only.
    try {
        $defaultRouteIfs = @(Get-NetRoute -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue | ForEach-Object { $_.InterfaceAlias })
        if ($AdapterName -in $defaultRouteIfs) {
            Write-OutputColor "    REFUSING to wipe IPs on '$AdapterName': it owns the default route (likely your management/RDP NIC)." -color "Error"
            Write-OutputColor "    Side detection runs on dedicated iSCSI adapters only. Disable management on this NIC or pick a different one." -color "Warning"
            $result.Side = "Skipped"
            return $result
        }
    } catch {
        # If Get-NetRoute fails (older OS, restricted role), continue — the original
        # restore-on-exit path still rebuilds IPs from the snapshot taken at function start.
    }

    # Also refuse if the adapter has any IP outside the iSCSI subnet — that IP is likely
    # carrying SMB/cluster/heartbeat/management traffic on a multi-IP NIC, and wiping it
    # would disrupt those services even when the NIC isn't the default-route owner.
    # The default-route refusal above only covers single-route NICs; a non-default-route
    # NIC with an additional management IP would still get wiped.
    try {
        $existingIPs = @(Get-NetIPAddress -InterfaceAlias $AdapterName -AddressFamily IPv4 -ErrorAction SilentlyContinue |
            Where-Object { $_.IPAddress -and $_.IPAddress -ne '169.254' -and $_.PrefixOrigin -ne 'WellKnown' })
        $iscsiSubnetPrefix = "$($script:iSCSISubnet)."
        $nonIscsiIPs = @($existingIPs | Where-Object { $_.IPAddress -notlike "${iscsiSubnetPrefix}*" })
        if ($nonIscsiIPs.Count -gt 0) {
            Write-OutputColor "    REFUSING to wipe IPs on '$AdapterName': adapter has non-iSCSI IP(s): $(($nonIscsiIPs | ForEach-Object { $_.IPAddress }) -join ', ')" -color "Error"
            Write-OutputColor "    These IPs likely carry SMB / cluster / heartbeat traffic. Use a dedicated iSCSI NIC." -color "Warning"
            $result.Side = "Skipped"
            return $result
        }
    } catch {
        # Get-NetIPAddress failures: continue — restore-on-exit will rebuild from the snapshot
    }

    # Temporarily assign IP on the adapter
    $tempIPAssigned = $false
    try {
        Remove-NetIPAddress -InterfaceAlias $AdapterName -Confirm:$false -ErrorAction SilentlyContinue
        Remove-NetRoute -InterfaceAlias $AdapterName -Confirm:$false -ErrorAction SilentlyContinue
        New-NetIPAddress -InterfaceAlias $AdapterName -IPAddress $TempIP -PrefixLength 24 -ErrorAction Stop | Out-Null
        $tempIPAssigned = $true
        Start-Sleep -Seconds 2  # Allow ARP/routing to settle

        # Ping A-side targets
        foreach ($target in $aSideTargets) {
            $reachable = Test-Connection -ComputerName $target -Count 1 -Quiet -ErrorAction SilentlyContinue
            if ($reachable) { $result.AReachable++ }
        }

        # Ping B-side targets
        foreach ($target in $bSideTargets) {
            $reachable = Test-Connection -ComputerName $target -Count 1 -Quiet -ErrorAction SilentlyContinue
            if ($reachable) { $result.BReachable++ }
        }
    }
    catch {
        Write-OutputColor "    Failed to assign temp IP $TempIP to $AdapterName`: $_" -color "Error"
        Write-OutputColor "    Attempting to restore original adapter configuration..." -color "Warning"
        & $restoreOriginalConfig
        return $result
    }
    finally {
        # Always clean up temporary IP to avoid leaving adapter misconfigured
        if ($tempIPAssigned) {
            Remove-NetIPAddress -InterfaceAlias $AdapterName -Confirm:$false -ErrorAction SilentlyContinue
            Remove-NetRoute -InterfaceAlias $AdapterName -Confirm:$false -ErrorAction SilentlyContinue
        }
        # Restore original IP configuration after side detection
        & $restoreOriginalConfig
    }

    # Determine side
    $hasA = $result.AReachable -gt 0
    $hasB = $result.BReachable -gt 0

    if ($hasA -and $hasB) {
        $result.Side = "Both"
    } elseif ($hasA) {
        $result.Side = "A"
    } elseif ($hasB) {
        $result.Side = "B"
    } else {
        $result.Side = "None"
    }

    return $result
}

# Function to test iSCSI cabling by checking both adapters
function Test-iSCSICabling {
    param(
        [array]$Adapters
    )

    $returnResult = @{ AdapterA = $null; AdapterB = $null; Valid = $false; Results = @() }

    # The test gives both adapters other addresses for a moment
    if (Test-DryRunStop 'the cabling test') { return $returnResult }

    if (-not $Adapters -or $Adapters.Count -lt 2) {
        # Find iSCSI candidate adapters
        $Adapters = @(Get-NetAdapter -ErrorAction SilentlyContinue | Where-Object {
            $_.Name -notlike "vEthernet*" -and
            $_.InterfaceDescription -notlike "*Hyper-V*" -and
            $_.InterfaceDescription -notlike "*Virtual*"
        })
    }

    if ($Adapters.Count -lt 2) {
        Write-OutputColor "  Not enough physical adapters for cabling test (need 2, found $($Adapters.Count))." -color "Error"
        return $returnResult
    }

    $subnet = $script:iSCSISubnet
    # Use high addresses unlikely to conflict: .253 and .254
    $tempIPs = @("$subnet.253", "$subnet.254")

    Write-OutputColor "" -color "Info"
    Write-OutputColor "  Testing iSCSI adapter connectivity..." -color "Info"
    Write-OutputColor "  Subnet: $subnet.x  |  Temp IPs: $($tempIPs[0]), $($tempIPs[1])" -color "Info"
    Write-OutputColor "" -color "Info"

    $allResults = @()
    $adapterIndex = 0

    foreach ($adapter in @($Adapters[0], $Adapters[1])) {
        $adapterName = $adapter.Name
        Write-OutputColor "  Testing $adapterName..." -color "Info"
        $sideResult = Test-iSCSIAdapterSide -AdapterName $adapterName -TempIP $tempIPs[$adapterIndex] -Subnet $subnet
        $allResults += $sideResult
        $adapterIndex++
    }

    $returnResult.Results = $allResults

    # Display results table
    Write-OutputColor "" -color "Info"
    Write-OutputColor "  ┌──────────────────────────┬─────────┬─────────┬──────────┐" -color "Info"
    Write-OutputColor "  │ Adapter                  │ A-Side  │ B-Side  │ Result   │" -color "Info"
    Write-OutputColor "  ├──────────────────────────┼─────────┼─────────┼──────────┤" -color "Info"

    foreach ($res in $allResults) {
        $name = $res.Adapter
        if ($name.Length -gt 24) { $name = $name.Substring(0, 21) + "..." }
        $aStr = "$($res.AReachable)/$($res.ATotal)"
        $bStr = "$($res.BReachable)/$($res.BTotal)"
        $sideStr = switch ($res.Side) {
            "A"    { "A-SIDE" }
            "B"    { "B-SIDE" }
            "Both" { "BOTH!" }
            default { "NONE" }
        }
        $color = switch ($res.Side) {
            "A"    { "Success" }
            "B"    { "Success" }
            "Both" { "Warning" }
            default { "Error" }
        }
        Write-OutputColor "  │ $($name.PadRight(24)) │ $($aStr.PadRight(7)) │ $($bStr.PadRight(7)) │ $($sideStr.PadRight(8)) │" -color $color
    }

    Write-OutputColor "  └──────────────────────────┴─────────┴─────────┴──────────┘" -color "Info"
    Write-OutputColor "" -color "Info"

    # Validation and warnings
    $sides = @($allResults | ForEach-Object { $_.Side })

    if ($sides -contains "Both") {
        Write-OutputColor "  WARNING: An adapter reaches both A and B side targets." -color "Warning"
        Write-OutputColor "  It may be plugged into a switch that bridges both, or" -color "Warning"
        Write-OutputColor "  the iSCSI network isn't properly isolated." -color "Warning"
        Write-OutputColor "" -color "Info"
    }

    if ($sides.Count -ge 2 -and $sides[0] -eq $sides[1] -and $sides[0] -ne "None" -and $sides[0] -ne "Both") {
        Write-OutputColor "  WARNING: Both adapters reach the same side ($($sides[0]))." -color "Warning"
        Write-OutputColor "  Check cabling - they should be on different switches." -color "Warning"
        Write-OutputColor "" -color "Info"
    }

    if ($sides -contains "None") {
        $noneAdapters = ($allResults | Where-Object { $_.Side -eq "None" }).Adapter -join ", "
        Write-OutputColor "  WARNING: No SAN targets reachable on: $noneAdapters" -color "Warning"
        Write-OutputColor "  Verify the adapter is connected and the iSCSI subnet ($subnet.x) is correct." -color "Warning"
        Write-OutputColor "" -color "Info"
    }

    # Determine auto-assignment
    $aAdapter = $allResults | Where-Object { $_.Side -eq "A" } | Select-Object -First 1
    $bAdapter = $allResults | Where-Object { $_.Side -eq "B" } | Select-Object -First 1

    if ($null -ne $aAdapter -and $null -ne $bAdapter -and $aAdapter.Adapter -ne $bAdapter.Adapter) {
        $returnResult.AdapterA = $aAdapter.Adapter
        $returnResult.AdapterB = $bAdapter.Adapter
        $returnResult.Valid = $true
        Write-OutputColor "  Auto-detected: $($aAdapter.Adapter) = A-side, $($bAdapter.Adapter) = B-side" -color "Success"
    }

    return $returnResult
}

# Function to extract host number from hostname (e.g., "123456-HV2" → 2)
function Get-HostNumberFromHostname {
    param (
        [string]$Hostname = $env:COMPUTERNAME
    )

    # Pattern: -HV{number} or -HVN{number} at end
    if ($Hostname -match '-HV(\d+)$') {
        $regexMatches = $matches
        return [int]$regexMatches[1]
    }

    # Pattern: HV{number} anywhere, but the digits must not be followed by letters
    # (rejects names like "HV24ABC" where the trailing letters change the meaning)
    if ($Hostname -match 'HV(\d+)(?![A-Za-z])') {
        $regexMatches = $matches
        return [int]$regexMatches[1]
    }

    # Pattern: -H{number} at end
    if ($Hostname -match '-H(\d+)$') {
        $regexMatches = $matches
        return [int]$regexMatches[1]
    }

    return $null
}

# Function to calculate iSCSI IP based on host number and port
# Formula: 172.16.1.{(host# + 1) * 10 + port#}
# Host 1, Port 1 → 172.16.1.21 | Host 1, Port 2 → 172.16.1.22
# Host 24, Port 1 → 172.16.1.251 | Host 24, Port 2 → 172.16.1.252
function Get-iSCSIAutoIP {
    param (
        [Parameter(Mandatory=$true)]
        [int]$HostNumber,  # 1-24
        [Parameter(Mandatory=$true)]
        [int]$PortNumber   # 1 or 2
    )

    if ($HostNumber -lt 1 -or $HostNumber -gt 24) {
        return $null  # Out of range
    }

    if ($PortNumber -lt 1 -or $PortNumber -gt 2) {
        return $null
    }

    # Formula: {subnet}.{(host# + 1) * 10 + port#}
    $lastOctet = (($HostNumber + 1) * 10) + $PortNumber
    return "$($script:iSCSISubnet).$lastOctet"
}

# Function to test SAN target connectivity
function Test-SANTargetConnectivity {
    param (
        [string]$Subnet = $script:iSCSISubnet
    )

    Write-OutputColor "  Scanning for SAN targets on $Subnet.x network..." -color "Info"

    # SAN IP assignments from configurable target mappings
    $sanIPs = @()
    foreach ($mapping in $script:SANTargetMappings) {
        $sanIPs += @{ IP = "$Subnet.$($mapping.Suffix)"; Label = $mapping.Label; Reachable = $false }
    }

    foreach ($san in $sanIPs) {
        Write-Host "  Testing $($san.IP) ($($san.Label))... " -NoNewline
        $san.Reachable = Test-Connection -ComputerName $san.IP -Count 1 -Quiet -ErrorAction SilentlyContinue
        if ($san.Reachable) {
            Write-OutputColor "OK" -color "Success"
        }
        else {
            Write-OutputColor "NO RESPONSE" -color "Warning"
        }
    }

    return $sanIPs
}

# Function to show iSCSI auto-configuration menu
function Show-iSCSIAutoConfigMenu {
    Clear-Host
    Write-CenteredOutput "iSCSI Configuration Mode" -color "Info"

    Write-OutputColor "" -color "Info"
    Write-OutputColor "  ╔════════════════════════════════════════════════════════════════════════╗" -color "Info"
    Write-OutputColor "  ║$("                        iSCSI CONFIGURATION").PadRight(72)║" -color "Info"
    Write-OutputColor "  ╚════════════════════════════════════════════════════════════════════════╝" -color "Info"
    Write-OutputColor "" -color "Info"

    Write-OutputColor "  ┌────────────────────────────────────────────────────────────────────────┐" -color "Info"
    Write-MenuItem "[A]  Auto-configure (recommended for standard Hyper-V hosts)"
    Write-MenuItem "[M]  Manual configuration (current behavior)"
    Write-OutputColor "  └────────────────────────────────────────────────────────────────────────┘" -color "Info"
    Write-OutputColor "" -color "Info"

    Write-OutputColor "  Auto-configure will:" -color "Info"
    Write-OutputColor "    - Detect host number from hostname (e.g., HV2 -> Host #2)" -color "Info"
    Write-OutputColor "    - Calculate IPs automatically: $($script:iSCSISubnet).{host}1, $($script:iSCSISubnet).{host}2" -color "Info"
    Write-OutputColor "    - Ask you to identify A-side and B-side NICs" -color "Info"
    Write-OutputColor "    - Configure both adapters with correct IPs" -color "Info"
    Write-OutputColor "" -color "Info"
    Write-OutputColor "  [B] ◄ Back" -color "Info"
    Write-OutputColor "" -color "Info"

    $choice = Read-Host "  Select"
    return $choice
}

# Function to auto-configure iSCSI adapters
function Set-iSCSIAutoConfiguration {
    Clear-Host
    Write-CenteredOutput "iSCSI Auto-Configuration" -color "Info"

    # Step 1: Detect host number from hostname
    $hostNumber = Get-HostNumberFromHostname
    $hostname = $env:COMPUTERNAME

    Write-OutputColor "" -color "Info"
    Write-OutputColor "  ┌────────────────────────────────────────────────────────────────────────┐" -color "Info"
    Write-OutputColor "  │$("  HOST DETECTION".PadRight(72))│" -color "Info"
    Write-OutputColor "  ├────────────────────────────────────────────────────────────────────────┤" -color "Info"
    $hostLine = "  Hostname: $hostname"
    if ($hostLine.Length -gt 72) { $hostLine = $hostLine.Substring(0, 69) + "..." }
    Write-OutputColor "  │$($hostLine.PadRight(72))│" -color "Info"

    if ($null -eq $hostNumber) {
        Write-OutputColor "  │$("  Host Number: NOT DETECTED".PadRight(72))│" -color "Warning"
        Write-OutputColor "  └────────────────────────────────────────────────────────────────────────┘" -color "Info"
        Write-OutputColor "" -color "Info"
        Write-OutputColor "  Could not detect host number from hostname." -color "Warning"
        Write-OutputColor "  Expected format: XXXXXX-HV# (e.g., 123456-HV1, 123456-HV2)" -color "Info"
        Write-OutputColor "" -color "Info"

        Write-OutputColor "  Enter host number manually (1-24) or 'back' to cancel:" -color "Warning"
        $manualInput = Read-Host
        $navResult = Test-NavigationCommand -UserInput $manualInput
        if ($navResult.ShouldReturn) { return }

        if ($manualInput -match '^\d+$' -and [int]$manualInput -ge 1 -and [int]$manualInput -le 24) {
            $hostNumber = [int]$manualInput
        }
        else {
            Write-OutputColor "  Invalid host number. Must be 1-24." -color "Error"
            return
        }
    }
    else {
        Write-OutputColor "  │$("  Host Number: $hostNumber".PadRight(72))│" -color "Success"
        Write-OutputColor "  └────────────────────────────────────────────────────────────────────────┘" -color "Info"
    }

    # Step 2: Calculate IPs
    $ip1 = Get-iSCSIAutoIP -HostNumber $hostNumber -PortNumber 1
    $ip2 = Get-iSCSIAutoIP -HostNumber $hostNumber -PortNumber 2

    Write-OutputColor "" -color "Info"
    Write-OutputColor "  ┌────────────────────────────────────────────────────────────────────────┐" -color "Info"
    Write-OutputColor "  │$("  CALCULATED IP ADDRESSES".PadRight(72))│" -color "Info"
    Write-OutputColor "  ├────────────────────────────────────────────────────────────────────────┤" -color "Info"
    Write-OutputColor "  │$("  Port 1 (A-side): $ip1/24".PadRight(72))│" -color "Success"
    Write-OutputColor "  │$("  Port 2 (B-side): $ip2/24".PadRight(72))│" -color "Success"
    Write-OutputColor "  └────────────────────────────────────────────────────────────────────────┘" -color "Info"
    Write-OutputColor "" -color "Info"

    # Step 3: Find iSCSI candidate adapters
    $adapters = @(Get-NetAdapter -ErrorAction SilentlyContinue | Where-Object {
        $_.Name -notlike "vEthernet*" -and
        $_.InterfaceDescription -notlike "*Hyper-V*" -and
        $_.InterfaceDescription -notlike "*Virtual*"
    })

    # Check if we have candidates from SET auto-detection
    if ($script:iSCSICandidateAdapters -and $script:iSCSICandidateAdapters.Count -gt 0) {
        Write-OutputColor "  Using adapters identified during SET configuration:" -color "Info"
        $adapters = @($script:iSCSICandidateAdapters | ForEach-Object { $_.Adapter })
    }

    if ($adapters.Count -lt 2) {
        Write-OutputColor "  Not enough adapters found for dual-path iSCSI configuration." -color "Error"
        Write-OutputColor "  Found $($adapters.Count) adapter(s), need at least 2." -color "Error"
        return
    }

    # Display available adapters
    Write-OutputColor "  ┌────────────────────────────────────────────────────────────────────────┐" -color "Info"
    Write-OutputColor "  │$("  AVAILABLE iSCSI ADAPTERS".PadRight(72))│" -color "Info"
    Write-OutputColor "  ├────────────────────────────────────────────────────────────────────────┤" -color "Info"

    $adapterList = @()
    $index = 1
    foreach ($adapter in $adapters) {
        $adapterList += @{ Index = $index; Adapter = $adapter }
        $status = if ($adapter.Status -eq "Up") { "[UP]" } else { "[DOWN]" }
        $line = "  [$index] $($adapter.Name) - $($adapter.InterfaceDescription) $status"
        if ($line.Length -gt 72) { $line = $line.Substring(0, 69) + "..." }
        $color = if ($adapter.Status -eq "Up") { "Success" } else { "Warning" }
        Write-OutputColor "  │$($line.PadRight(72))│" -color $color
        $index++
    }
    Write-OutputColor "  └────────────────────────────────────────────────────────────────────────┘" -color "Info"
    Write-OutputColor "" -color "Info"

    # Step 3b: Auto-detect A-side/B-side via ping check
    $skipManualSelection = $false
    Write-OutputColor "" -color "Info"
    Write-OutputColor "  Testing iSCSI adapter connectivity to detect A/B sides..." -color "Info"
    $sideCheck = Test-iSCSICabling -Adapters $adapters
    if ($sideCheck.Valid) {
        Write-OutputColor "" -color "Info"
        if (Confirm-UserAction -Message "Use auto-detected assignment?") {
            $aSideAdapter = $adapters | Where-Object { $_.Name -eq $sideCheck.AdapterA }
            $bSideAdapter = $adapters | Where-Object { $_.Name -eq $sideCheck.AdapterB }
            if ($null -ne $aSideAdapter -and $null -ne $bSideAdapter) {
                $skipManualSelection = $true
            }
        }
    }

    # Step 4-5: Manual A/B side selection (skipped if auto-detected)
    if (-not $skipManualSelection) {
        Write-OutputColor "  Which adapter connects to the A-side switch (SAN A controller)?" -color "Warning"
        Write-OutputColor "  Enter adapter number (or 'back' to cancel):" -color "Info"
        $aSideInput = Read-Host
        $navResult = Test-NavigationCommand -UserInput $aSideInput
        if ($navResult.ShouldReturn) { return }

        if (-not ($aSideInput -match '^\d+$') -or [int]$aSideInput -lt 1 -or [int]$aSideInput -gt $adapterList.Count) {
            Write-OutputColor "  Invalid selection. Enter 1-$($adapterList.Count)." -color "Error"
            return
        }
        $aSideAdapter = ($adapterList | Where-Object { $_.Index -eq [int]$aSideInput }).Adapter
        if ($null -eq $aSideAdapter) {
            Write-OutputColor "  Failed to find selected A-side adapter." -color "Error"
            return
        }

        Write-OutputColor "" -color "Info"
        Write-OutputColor "  Which adapter connects to the B-side switch (SAN B controller)?" -color "Warning"
        Write-OutputColor "  Enter adapter number (or 'back' to cancel):" -color "Info"
        $bSideInput = Read-Host
        $navResult = Test-NavigationCommand -UserInput $bSideInput
        if ($navResult.ShouldReturn) { return }

        if (-not ($bSideInput -match '^\d+$') -or [int]$bSideInput -lt 1 -or [int]$bSideInput -gt $adapterList.Count) {
            Write-OutputColor "  Invalid selection. Enter 1-$($adapterList.Count)." -color "Error"
            return
        }
        if ($bSideInput -eq $aSideInput) {
            Write-OutputColor "  Cannot use the same adapter for both sides." -color "Error"
            return
        }
        $bSideAdapter = ($adapterList | Where-Object { $_.Index -eq [int]$bSideInput }).Adapter
        if ($null -eq $bSideAdapter) {
            Write-OutputColor "  Failed to find selected B-side adapter." -color "Error"
            return
        }
    }

    # Step 6: Confirm configuration
    Write-OutputColor "" -color "Info"
    Write-OutputColor "  ┌────────────────────────────────────────────────────────────────────────┐" -color "Info"
    Write-OutputColor "  │$("  CONFIGURATION SUMMARY".PadRight(72))│" -color "Info"
    Write-OutputColor "  ├────────────────────────────────────────────────────────────────────────┤" -color "Info"
    $lineStr = "  A-side: $($aSideAdapter.Name) -> $ip1/24"
    if ($lineStr.Length -gt 72) { $lineStr = $lineStr.Substring(0, 69) + "..." }
    Write-OutputColor "  │$($lineStr.PadRight(72))│" -color "Success"
    $lineStr = "  B-side: $($bSideAdapter.Name) -> $ip2/24"
    if ($lineStr.Length -gt 72) { $lineStr = $lineStr.Substring(0, 69) + "..." }
    Write-OutputColor "  │$($lineStr.PadRight(72))│" -color "Success"
    Write-OutputColor "  │$("  Gateway: None (iSCSI isolated network)".PadRight(72))│" -color "Info"
    Write-OutputColor "  │$("  IPv6: Will be disabled".PadRight(72))│" -color "Info"
    Write-OutputColor "  └────────────────────────────────────────────────────────────────────────┘" -color "Info"
    Write-OutputColor "" -color "Info"

    if (-not (Confirm-UserAction -Message "Apply this iSCSI configuration?")) {
        Write-OutputColor "  Configuration cancelled." -color "Info"
        return
    }

    # Step 7: Apply configuration
    Write-OutputColor "" -color "Info"
    Write-OutputColor "  Applying iSCSI configuration..." -color "Info"
    $aSideOK = $false
    $bSideOK = $false

    # Defense-in-depth: refuse to wipe an adapter that's carrying default-route traffic or has
    # IPs outside the iSCSI subnet — same pattern that Test-iSCSIAdapterSide enforces upstream
    # (v1.98.14). The operator may have picked the wrong NIC at the Select-iSCSI-Adapters step.
    $iscsiSubnetPrefix = if ($ip1 -match '^(\d+\.\d+\.\d+\.)') { $regexMatches = $matches; $regexMatches[1] } else { '' }
    $checkAdapter = {
        param($adapterName, $expectPrefix)
        $hasDefaultRoute = @(Get-NetRoute -InterfaceAlias $adapterName -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue).Count -gt 0
        if ($hasDefaultRoute) {
            Write-OutputColor "    REFUSING to wipe IPs on '$adapterName': it owns the default route (likely mgmt/RDP NIC)." -color "Error"
            return $false
        }
        if ($expectPrefix) {
            $existing = @(Get-NetIPAddress -InterfaceAlias $adapterName -AddressFamily IPv4 -ErrorAction SilentlyContinue)
            $nonIscsi = @($existing | Where-Object { $_.IPAddress -notlike "${expectPrefix}*" })
            if ($nonIscsi.Count -gt 0) {
                Write-OutputColor "    REFUSING to wipe IPs on '$adapterName': non-iSCSI IPs present ($(($nonIscsi | ForEach-Object { $_.IPAddress }) -join ', '))." -color "Error"
                return $false
            }
        }
        return $true
    }

    # Configure A-side
    if (& $checkAdapter $aSideAdapter.Name $iscsiSubnetPrefix) {
        try {
            Write-OutputColor "  Configuring $($aSideAdapter.Name) with $ip1/24..." -color "Info"
            Remove-NetIPAddress -InterfaceAlias $aSideAdapter.Name -Confirm:$false -ErrorAction SilentlyContinue
            Remove-NetRoute -InterfaceAlias $aSideAdapter.Name -Confirm:$false -ErrorAction SilentlyContinue
            New-NetIPAddress -InterfaceAlias $aSideAdapter.Name -IPAddress $ip1 -PrefixLength 24 -ErrorAction Stop
            Disable-NetAdapterBinding -Name $aSideAdapter.Name -ComponentID ms_tcpip6 -ErrorAction SilentlyContinue
            Write-OutputColor "    A-side adapter configured successfully." -color "Success"
            $aSideOK = $true
        }
        catch {
            Write-OutputColor "    Failed to configure A-side adapter: $_" -color "Error"
        }
    }

    # Configure B-side
    if (& $checkAdapter $bSideAdapter.Name $iscsiSubnetPrefix) {
        try {
            Write-OutputColor "  Configuring $($bSideAdapter.Name) with $ip2/24..." -color "Info"
            Remove-NetIPAddress -InterfaceAlias $bSideAdapter.Name -Confirm:$false -ErrorAction SilentlyContinue
            Remove-NetRoute -InterfaceAlias $bSideAdapter.Name -Confirm:$false -ErrorAction SilentlyContinue
            New-NetIPAddress -InterfaceAlias $bSideAdapter.Name -IPAddress $ip2 -PrefixLength 24 -ErrorAction Stop
            Disable-NetAdapterBinding -Name $bSideAdapter.Name -ComponentID ms_tcpip6 -ErrorAction SilentlyContinue
            Write-OutputColor "    B-side adapter configured successfully." -color "Success"
            $bSideOK = $true
        }
        catch {
            Write-OutputColor "    Failed to configure B-side adapter: $_" -color "Error"
        }
    }

    if ($aSideOK -and $bSideOK) {
        Add-SessionChange -Category "Network" -Description "Configured iSCSI: A-side $ip1, B-side $ip2"
        Clear-MenuCache
    } elseif ($aSideOK -or $bSideOK) {
        $partial = if ($aSideOK) { "A-side $ip1 OK, B-side failed" } else { "A-side failed, B-side $ip2 OK" }
        Write-OutputColor "  Warning: Partial configuration - $partial" -color "Warning"
        Write-OutputColor "  Dual-path iSCSI requires both sides. Fix the failed adapter." -color "Warning"
        Add-SessionChange -Category "Network" -Description "iSCSI PARTIAL: $partial"
        Clear-MenuCache
    } else {
        Write-OutputColor "  Both iSCSI adapters failed to configure." -color "Error"
        Add-SessionChange -Category "Network" -Description "iSCSI configuration failed (both sides)"
        Clear-MenuCache
    }

    # Step 8: Test SAN connectivity
    Write-OutputColor "" -color "Info"
    if (Confirm-UserAction -Message "Test SAN target connectivity now?") {
        Write-OutputColor "" -color "Info"
        $sanResults = Test-SANTargetConnectivity
        $reachableCount = @($sanResults | Where-Object { $_.Reachable }).Count

        Write-OutputColor "" -color "Info"
        if ($reachableCount -gt 0) {
            Write-OutputColor "  Found $reachableCount reachable SAN target(s)." -color "Success"
        }
        else {
            Write-OutputColor "  No SAN targets responded." -color "Warning"
            Write-OutputColor "  This may be normal if SAN is not yet configured or online." -color "Info"
        }
    }

    Write-OutputColor "" -color "Info"
    Write-OutputColor "  iSCSI Auto-Configuration Complete!" -color "Success"
    Write-PressEnter
}

# Function to configure a single iSCSI adapter
function Set-iSCSIAdapter {
    param (
        [Parameter(Mandatory=$true)]
        $nic
    )

    Write-OutputColor "`n--- Configuring iSCSI Adapter: $($nic.Name) ---" -color "Info"
    Write-OutputColor "  Status: $($nic.Status)" -color $(if ($nic.Status -eq "Up") { "Success" } else { "Warning" })

    # Get current configuration
    $currentIP = Get-NetIPAddress -InterfaceAlias $nic.Name -AddressFamily IPv4 -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($currentIP) {
        Write-OutputColor "  Current IP: $($currentIP.IPAddress)/$($currentIP.PrefixLength)" -color "Info"
    }
    else {
        Write-OutputColor "  Current IP: None configured" -color "Info"
    }

    # Get IP and subnet for iSCSI
    $ipResult = Get-IPAddressAndSubnet -Prompt "Enter iSCSI IP address (e.g., 10.0.0.100/24)"

    if ($null -eq $ipResult) {
        Write-OutputColor "  Skipping $($nic.Name)..." -color "Warning"
        return
    }

    $ipAddress = $ipResult[0]
    $cidr = $ipResult[1]

    # Confirm before applying
    Write-OutputColor "`nConfiguration for $($nic.Name):" -color "Info"
    Write-OutputColor "  IP: $ipAddress/$cidr" -color "Info"
    Write-OutputColor "  Gateway: None (iSCSI traffic only)" -color "Info"
    Write-OutputColor "  IPv6: Will be disabled" -color "Info"

    $confirmation = Read-Host "Proceed with these values? (yes or no)"

    $navResult = Test-NavigationCommand -UserInput $confirmation
    if ($navResult.ShouldReturn) { return }

    if ($confirmation -notmatch '^(y|yes)$') {
        Write-OutputColor "  Skipping $($nic.Name)..." -color "Warning"
        return
    }

    # Defense-in-depth: refuse if this NIC is the default-route owner or has non-iSCSI IPs.
    # Same guard pattern as Test-iSCSIAdapterSide upstream — protects operators who pick the
    # wrong NIC from Select-iSCSI-Adapters and would otherwise wipe management/cluster traffic.
    $hasDefaultRoute = @(Get-NetRoute -InterfaceAlias $nic.Name -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue).Count -gt 0
    if ($hasDefaultRoute) {
        Write-OutputColor "  REFUSING to configure '$($nic.Name)' as iSCSI: it owns the default route." -color "Error"
        Write-OutputColor "  This is your management/RDP NIC. Pick a dedicated iSCSI adapter instead." -color "Warning"
        return
    }
    $iscsiPrefix = if ($ipAddress -match '^(\d+\.\d+\.\d+\.)') { $regexMatches = $matches; $regexMatches[1] } else { '' }
    if ($iscsiPrefix) {
        $existingIPs = @(Get-NetIPAddress -InterfaceAlias $nic.Name -AddressFamily IPv4 -ErrorAction SilentlyContinue)
        $nonIscsiIPs = @($existingIPs | Where-Object { $_.IPAddress -notlike "${iscsiPrefix}*" })
        if ($nonIscsiIPs.Count -gt 0) {
            Write-OutputColor "  REFUSING to wipe IPs on '$($nic.Name)': non-iSCSI IPs present ($(($nonIscsiIPs | ForEach-Object { $_.IPAddress }) -join ', '))." -color "Error"
            Write-OutputColor "  These likely carry SMB / cluster / heartbeat traffic. Pick a dedicated iSCSI adapter." -color "Warning"
            return
        }
    }

    try {
        # Remove existing IPs
        Remove-NetIPAddress -InterfaceAlias $nic.Name -Confirm:$false -ErrorAction SilentlyContinue
        Remove-NetRoute -InterfaceAlias $nic.Name -Confirm:$false -ErrorAction SilentlyContinue

        # Set static IP (no gateway for iSCSI)
        New-NetIPAddress -InterfaceAlias $nic.Name -IPAddress $ipAddress -PrefixLength $cidr -ErrorAction Stop

        # Disable IPv6
        Disable-NetAdapterBinding -Name $nic.Name -ComponentID ms_tcpip6 -ErrorAction SilentlyContinue

        Write-OutputColor "  iSCSI configuration applied to $($nic.Name)" -color "Success"
    }
    catch {
        Write-OutputColor "  Failed to configure $($nic.Name): $_" -color "Error"
    }
}

# Function to configure iSCSI adapters
function Set-iSCSIConfiguration {
    if (Test-DryRunStop 'setting up the iSCSI adapters') { return }

    # Show auto-config menu
    $choice = Show-iSCSIAutoConfigMenu

    # Match the affirmative menu keys (A / M) FIRST; navigation (back/home/etc.) is handled in the
    # switch default. Running Test-NavigationCommand up front swallowed [M] Manual, because "m" is
    # the global "home" token, before the '^[Mm]$' arm could run.
    switch -Regex ($choice) {
        '^[Aa]$' {
            Set-iSCSIAutoConfiguration
        }
        '^[Mm]$' {
            # Manual mode - original behavior
            Clear-Host
            Write-CenteredOutput "iSCSI NIC Configuration (Manual)" -color "Info"

            Write-OutputColor "`nThis will configure network adapters for iSCSI storage traffic." -color "Info"
            Write-OutputColor "  iSCSI NICs should NOT have a default gateway configured." -color "Warning"
            Write-OutputColor "" -color "Info"

            $selectedAdapters = Select-iSCSI-Adapters

            if ($null -eq $selectedAdapters) {
                Write-OutputColor "  No adapters selected for iSCSI configuration." -color "Warning"
                return
            }

            $totalCount = @($selectedAdapters).Count

            foreach ($adapter in $selectedAdapters) {
                Set-iSCSIAdapter -nic $adapter
            }

            Write-OutputColor "`niSCSI Configuration Complete" -color "Success"
            Write-OutputColor "  Processed: $totalCount adapter(s)" -color "Info"
        }
        default {
            # Not an affirmative key — treat as navigation (back/[B]/home/etc), else invalid.
            $navResult = Test-NavigationCommand -UserInput $choice
            if ($navResult.ShouldReturn) { return }
            Write-OutputColor "  Invalid selection. Enter A, M, or B." -color "Error"
        }
    }
}

# Function to get SAN target IPs for a specific host
# Server 1: .10 (A0), .11 (B1) | Server 2: .12 (B0), .13 (A1) | etc.
# All SAN target pairs - rebuilt by Initialize-SANTargetPairs (called from Import-Defaults)
# Default initialization using $script:iSCSISubnet (refreshed at startup by Import-Defaults)
$script:SANTargetPairs = @(
    @{ Index = 0; A = "$($script:iSCSISubnet).10"; B = "$($script:iSCSISubnet).11"; ALabel = "A0"; BLabel = "B1"; Labels = "A0/B1" },
    @{ Index = 1; A = "$($script:iSCSISubnet).13"; B = "$($script:iSCSISubnet).12"; ALabel = "A1"; BLabel = "B0"; Labels = "A1/B0" },
    @{ Index = 2; A = "$($script:iSCSISubnet).14"; B = "$($script:iSCSISubnet).15"; ALabel = "A2"; BLabel = "B3"; Labels = "A2/B3" },
    @{ Index = 3; A = "$($script:iSCSISubnet).17"; B = "$($script:iSCSISubnet).16"; ALabel = "A3"; BLabel = "B2"; Labels = "A3/B2" }
)

# Function to get SAN target pairs in retry order for a specific host
# Default behavior (no custom pairings):
#   Host 1 (A0/B1): → A2/B3 → A1/B0 → A3/B2
#   Host 2 (A1/B0): → A3/B2 → A0/B1 → A2/B3
#   Host 3 (A2/B3): → A0/B1 → A3/B2 → A1/B0
#   Host 4 (A3/B2): → A1/B0 → A2/B3 → A0/B1
# With custom SANTargetPairings: uses HostAssignments to determine primary pair and retry order.
# CycleSize controls the repeat: host 5 maps to host 1, host 6 to host 2, etc.
function Get-SANTargetsForHost {
    param (
        [Parameter(Mandatory=$true)]
        [ValidateRange(1,24)]
        [int]$HostNumber,
        [switch]$AllPairsInRetryOrder
    )

    # Custom pairings path: use HostAssignments from SANTargetPairings config
    if ($null -ne $script:SANTargetPairings -and $script:SANTargetPairings.HostAssignments) {
        $cycleSize = if ($script:SANTargetPairings.CycleSize) { $script:SANTargetPairings.CycleSize } else { 4 }
        $hostMod = (($HostNumber - 1) % $cycleSize) + 1

        # Find the assignment for this host mod value
        $assignment = $script:SANTargetPairings.HostAssignments | Where-Object { [int]$_.HostMod -eq $hostMod }
        if (-not $assignment -and @($script:SANTargetPairings.HostAssignments).Count -gt 0) {
            # Fallback: use first assignment
            $assignment = $script:SANTargetPairings.HostAssignments[0]
        }
        if (-not $assignment) { return @() }

        # Find primary pair by Name. Default-built pairs use an Index field and no
        # Name key; tolerate both by matching against either Name or "Pair$Index"
        # so the lookup still works when Initialize-SANTargetPairs hasn't added Name.
        $primaryPair = $script:SANTargetPairs | Where-Object {
            $_.Name -eq $assignment.PrimaryPair -or "Pair$($_.Index)" -eq $assignment.PrimaryPair
        }
        if (-not $primaryPair -and @($script:SANTargetPairs).Count -gt 0) {
            $primaryPair = $script:SANTargetPairs[0]
        }
        if (-not $primaryPair) { return @() }

        if (-not $AllPairsInRetryOrder) {
            return $primaryPair
        }

        # Build retry order from assignment (same Name-or-Pair$Index match)
        $retryOrder = @()
        $retryOrder += $primaryPair
        foreach ($retryName in $assignment.RetryOrder) {
            $retryPair = $script:SANTargetPairs | Where-Object {
                $_.Name -eq $retryName -or "Pair$($_.Index)" -eq $retryName
            }
            if ($retryPair) {
                $retryOrder += $retryPair
            }
        }
        return $retryOrder
    }

    # Default behavior: hardcoded mod-4 cycling with +2 retry pattern
    $pairCount = $script:SANTargetPairs.Count
    if ($pairCount -eq 0) { return @() }

    $primaryIndex = ($HostNumber - 1) % $pairCount

    if (-not $AllPairsInRetryOrder) {
        return $script:SANTargetPairs[$primaryIndex]
    }

    $retryOrder = @()

    # 1. Primary pair
    $retryOrder += $script:SANTargetPairs[$primaryIndex]

    # 2. Primary + 2 (mod pairCount)
    $secondIndex = ($primaryIndex + 2) % $pairCount
    $retryOrder += $script:SANTargetPairs[$secondIndex]

    # 3. Remaining pairs in order
    $usedIndices = @($primaryIndex, $secondIndex)
    for ($i = 0; $i -lt $pairCount; $i++) {
        if ($i -notin $usedIndices) {
            $retryOrder += $script:SANTargetPairs[$i]
        }
    }

    return $retryOrder
}

# Function to find reachable SAN targets with auto-retry
function Find-ReachableSANTargets {
    param (
        [Parameter(Mandatory=$true)]
        [int]$HostNumber
    )

    Write-OutputColor "" -color "Info"
    Write-OutputColor "  Finding reachable SAN targets for Host #$HostNumber..." -color "Info"

    # Get all pairs in retry order
    $allPairs = @(Get-SANTargetsForHost -HostNumber $HostNumber -AllPairsInRetryOrder)

    $attemptNum = 1
    foreach ($pair in $allPairs) {
        Write-OutputColor "" -color "Info"
        Write-OutputColor "  Attempt $attemptNum/$($allPairs.Count): Testing $($pair.Labels) ($($pair.A), $($pair.B))..." -color "Info"

        # Test A-side
        Write-Host "    Pinging A-side ($($pair.A))... " -NoNewline
        $aReachable = Test-Connection -ComputerName $pair.A -Count 1 -Quiet -ErrorAction SilentlyContinue
        if ($aReachable) {
            Write-OutputColor "OK" -color "Success"
        } else {
            Write-OutputColor "NO RESPONSE" -color "Warning"
        }

        # Test B-side
        Write-Host "    Pinging B-side ($($pair.B))... " -NoNewline
        $bReachable = Test-Connection -ComputerName $pair.B -Count 1 -Quiet -ErrorAction SilentlyContinue
        if ($bReachable) {
            Write-OutputColor "OK" -color "Success"
        } else {
            Write-OutputColor "NO RESPONSE" -color "Warning"
        }

        # If both are reachable, return this pair
        if ($aReachable -and $bReachable) {
            Write-OutputColor "" -color "Info"
            Write-OutputColor "  Found reachable pair: $($pair.Labels)" -color "Success"
            return @{
                Pair = $pair
                AReachable = $true
                BReachable = $true
                Success = $true
            }
        }

        # If at least one is reachable, note it but continue trying
        if ($aReachable -or $bReachable) {
            Write-OutputColor "    Partial connectivity - trying next pair..." -color "Warning"
        } else {
            Write-OutputColor "    No connectivity - trying next pair..." -color "Warning"
        }

        $attemptNum++
    }

    # No fully reachable pair found
    Write-OutputColor "" -color "Info"
    Write-OutputColor "  No fully reachable SAN target pair found." -color "Error"
    Write-OutputColor "  Please verify iSCSI network connectivity." -color "Warning"

    return @{
        Pair = $null
        AReachable = $false
        BReachable = $false
        Success = $false
    }
}

# Function to disable a NIC for identification purposes
function Disable-NICForIdentification {
    param (
        [Parameter(Mandatory=$true)]
        $Adapter
    )

    if (Test-DryRunStop 'turning an adapter off to find it' -Pause) { return }

    # Check if this adapter has the default route (likely management NIC)
    $defaultRoute = Get-NetRoute -InterfaceIndex $Adapter.ifIndex -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue
    if ($defaultRoute) {
        Write-OutputColor "" -color "Error"
        Write-OutputColor "  WARNING: This adapter ($($Adapter.Name)) carries the default route!" -color "Error"
        Write-OutputColor "  Disabling it will disconnect any remote session (RDP, SSH, etc.)." -color "Error"
        Write-OutputColor "  Only proceed if you have physical console access." -color "Error"
        Write-OutputColor "" -color "Warning"
        if (-not (Confirm-UserAction -Message "Disable this adapter anyway?")) {
            Write-OutputColor "  Cancelled." -color "Info"
            return
        }
    }

    Write-OutputColor "" -color "Info"
    Write-OutputColor "  Disabling $($Adapter.Name) for identification..." -color "Warning"
    Write-OutputColor "  Watch your switch port lights to identify which NIC this is." -color "Info"

    try {
        Disable-NetAdapter -Name $Adapter.Name -Confirm:$false -ErrorAction Stop
        Write-OutputColor "  NIC disabled. Press Enter when ready to re-enable..." -color "Warning"
        Read-Host
        Enable-NetAdapter -Name $Adapter.Name -Confirm:$false -ErrorAction Stop
        Write-OutputColor "  NIC re-enabled." -color "Success"
    }
    catch {
        Write-OutputColor "  Error managing adapter: $_" -color "Error"
        # Try to re-enable in case of error
        Enable-NetAdapter -Name $Adapter.Name -Confirm:$false -ErrorAction SilentlyContinue
    }
}

# Function to show NIC identification menu
function Show-NICIdentificationMenu {
    param (
        [array]$Adapters
    )

    Write-OutputColor "" -color "Info"
    Write-OutputColor "  ┌────────────────────────────────────────────────────────────────────────┐" -color "Info"
    Write-OutputColor "  │$("  NIC IDENTIFICATION HELPER".PadRight(72))│" -color "Info"
    Write-OutputColor "  ├────────────────────────────────────────────────────────────────────────┤" -color "Info"
    Write-OutputColor "  │$("  This will temporarily disable a NIC so you can identify it by".PadRight(72))│" -color "Info"
    Write-OutputColor "  │$("  watching which port light goes out on your switch.".PadRight(72))│" -color "Info"
    Write-OutputColor "  └────────────────────────────────────────────────────────────────────────┘" -color "Info"
    Write-OutputColor "" -color "Info"

    $index = 1
    foreach ($adapter in $Adapters) {
        $status = if ($adapter.Status -eq "Up") { "[UP]" } else { "[DOWN]" }
        Write-OutputColor "  [$index] Disable $($adapter.Name) $status" -color "Success"
        $index++
    }
    Write-OutputColor "  [R] Refresh adapter list" -color "Info"
    Write-OutputColor "  [B] ◄ Back (done identifying)" -color "Info"
    Write-OutputColor "" -color "Info"

    $choice = Read-Host "  Select adapter to disable for identification"
    return $choice
}

# Function to connect to iSCSI targets
function Connect-iSCSITargets {
    param (
        [Parameter(Mandatory=$true)]
        [string[]]$TargetPortalAddresses,
        [int]$TargetPortalPort = 3260
    )

    if ($script:DryRunMode -and -not $script:ApplyingDryRunQueue) {
        $capPortals = @($TargetPortalAddresses)
        $capPort    = $TargetPortalPort
        Push-DryRunStep -Label "Connect to iSCSI portals: $($capPortals -join ', ') (port $capPort)" -Category "Storage" -OneWay $false `
            -Params @{ Portals = $capPortals; Port = $capPort } `
            -Preflight {
                $svc = Get-Service -Name MSiSCSI -ErrorAction SilentlyContinue
                if ($null -eq $svc) { "iSCSI Initiator service (MSiSCSI) not present on this SKU" }
                else { $true }
            }.GetNewClosure() `
            -Apply { Connect-iSCSITargets -TargetPortalAddresses $capPortals -TargetPortalPort $capPort }.GetNewClosure() `
            -Undo {
                # Best-effort: disconnect sessions associated with the captured
                # portals. Doesn't unregister the portals themselves so a
                # subsequent re-connect is fast.
                foreach ($p in $capPortals) {
                    # Match on the session's CONNECTION target address (the target/SAN portal IP),
                    # not InitiatorPortalAddress — that's the LOCAL initiator NIC IP and never equals
                    # a captured target portal, so the old predicate matched nothing and the undo
                    # silently disconnected nothing.
                    Get-IscsiSession -ErrorAction SilentlyContinue | Where-Object {
                        $_.TargetNodeAddress -and (@($_ | Get-IscsiConnection -ErrorAction SilentlyContinue | Where-Object { $_.TargetAddress -eq $p }).Count -gt 0)
                    } | ForEach-Object { Disconnect-IscsiTarget -NodeAddress $_.TargetNodeAddress -Confirm:$false -ErrorAction SilentlyContinue }
                }
            }.GetNewClosure()
        Write-OutputColor "  Queued (Dry-Run): connect iSCSI portals." -color "Warning"
        Add-SessionChange -Category "DryRun" -Description "Queued iSCSI portal connect ($($capPortals.Count) portal(s))"
        return
    }

    Write-OutputColor "" -color "Info"
    Write-OutputColor "  Connecting to iSCSI targets..." -color "Info"

    # Pre-check: ensure iSCSI Initiator service is running
    $iscsiService = Get-Service -Name MSiSCSI -ErrorAction SilentlyContinue
    if ($null -eq $iscsiService) {
        Write-OutputColor "  iSCSI Initiator service (MSiSCSI) not found on this system." -color "Error"
        Write-OutputColor "  Tip: iSCSI Initiator is built-in on Windows Server. Check OS edition or run SFC." -color "Warning"
        return
    }
    if ($iscsiService.Status -ne 'Running') {
        Write-OutputColor "  iSCSI Initiator service is not running. Starting..." -color "Warning"
        try {
            Set-Service -Name MSiSCSI -StartupType Automatic -ErrorAction Stop
            Start-Service -Name MSiSCSI -ErrorAction Stop
            Start-Sleep -Seconds 2
            Write-OutputColor "  MSiSCSI service started successfully." -color "Success"
            Clear-MenuCache
        }
        catch {
            Write-OutputColor "  Failed to start MSiSCSI service: $_" -color "Error"
            Write-OutputColor "  Cannot connect to iSCSI targets without the initiator service." -color "Error"
            return
        }
    }

    foreach ($portal in $TargetPortalAddresses) {
        Write-OutputColor "" -color "Info"
        Write-OutputColor "  Processing portal: $portal" -color "Info"

        try {
            # Check if portal already exists
            $existingPortal = Get-IscsiTargetPortal -TargetPortalAddress $portal -ErrorAction SilentlyContinue

            if (-not $existingPortal) {
                Write-OutputColor "    Registering target portal..." -color "Info"
                New-IscsiTargetPortal -TargetPortalAddress $portal -TargetPortalPortNumber $TargetPortalPort -ErrorAction Stop
            }
            else {
                Write-OutputColor "    Portal already registered." -color "Info"
            }

            # Discover targets (include already-connected targets for multipath via additional portals)
            $targets = @(Get-IscsiTarget -ErrorAction Stop)

            if ($targets.Count -gt 0) {
                foreach ($target in $targets) {
                    Write-OutputColor "    Connecting to target: $($target.NodeAddress)..." -color "Info"
                    try {
                        Connect-IscsiTarget -NodeAddress $target.NodeAddress -TargetPortalAddress $portal `
                            -IsPersistent $true -IsMultipathEnabled $true -ErrorAction Stop
                        Write-OutputColor "    Connected successfully!" -color "Success"
                    }
                    catch {
                        if ($_.Exception.Message -match 'already.*connect|session.*exist') {
                            Write-OutputColor "    Already connected through this portal." -color "Info"
                        }
                        else {
                            Write-RackStackError -Code "RS-2006" -Detail "$_"
                        }
                    }
                }
            }
            else {
                Write-OutputColor "    No targets discovered." -color "Info"
            }
        }
        catch {
            Write-OutputColor "    Failed to process portal: $_" -color "Error"
        }
    }
}

# Function to initialize MPIO for iSCSI
function Initialize-MPIOForISCSI {
    Clear-Host
    Write-CenteredOutput "Initialize MPIO for iSCSI" -color "Info"

    # Check if MPIO is installed
    if (-not (Test-MPIOInstalled)) {
        Write-OutputColor "" -color "Info"
        Write-OutputColor "  ┌────────────────────────────────────────────────────────────────────────┐" -color "Info"
        Write-OutputColor "  │$("  PREREQUISITE MISSING".PadRight(72))│" -color "Warning"
        Write-OutputColor "  ├────────────────────────────────────────────────────────────────────────┤" -color "Info"
        Write-OutputColor "  │$("  MPIO (Multipath I/O) is not installed.".PadRight(72))│" -color "Error"
        Write-OutputColor "  │$("  ".PadRight(72))│" -color "Info"
        Write-OutputColor "  │$("  MPIO is required for iSCSI multipath connections to your SAN.".PadRight(72))│" -color "Info"
        Write-OutputColor "  │$("  A reboot will be required after installation.".PadRight(72))│" -color "Warning"
        Write-OutputColor "  └────────────────────────────────────────────────────────────────────────┘" -color "Info"
        Write-OutputColor "" -color "Info"
        Write-OutputColor "  [I] Install MPIO now" -color "Success"
        Write-OutputColor "  [B] ◄ Back" -color "Info"
        Write-OutputColor "" -color "Info"

        $choice = Read-Host "  Select"
        $navResult = Test-NavigationCommand -UserInput $choice
        if ($navResult.ShouldReturn) { return $false }

        if ($choice -eq "I" -or $choice -eq "i") {
            Install-MPIOFeature
            Write-PressEnter

            # Recheck after install attempt
            if (Test-MPIOInstalled) {
                Write-OutputColor "" -color "Info"
                Write-OutputColor "  MPIO installed! A reboot is required before MPIO can be configured." -color "Warning"
                Write-OutputColor "  After rebooting, return here to initialize MPIO for iSCSI." -color "Info"
            }
            return $false
        }
        return $false
    }

    Write-OutputColor "" -color "Info"
    Write-OutputColor "  MPIO is installed. About to configure for iSCSI:" -color "Info"
    Write-OutputColor "  - Enable automatic claim for the iSCSI bus type" -color "Info"
    Write-OutputColor "  - Set default load-balance policy to Round Robin" -color "Info"
    Write-OutputColor "" -color "Info"
    if (-not (Confirm-UserAction -Message "Configure MPIO for iSCSI now?" -DefaultYes)) {
        Write-OutputColor "  MPIO-for-iSCSI configuration cancelled." -color "Info"
        return $false
    }

    if ($script:DryRunMode -and -not $script:ApplyingDryRunQueue) {
        # Captures the prior load-balance policy so Undo restores it.
        $prevLBPolicy = try { (Get-MSDSMGlobalDefaultLoadBalancePolicy -ErrorAction SilentlyContinue) } catch { $null }
        $capPrevLB = if ($prevLBPolicy) { [string]$prevLBPolicy } else { $null }
        Push-DryRunStep -Label "Configure MPIO for iSCSI (auto-claim + Round Robin)" -Category "Storage" -OneWay $false `
            -Params @{ Policy = 'RR'; PreviousPolicy = $capPrevLB } `
            -Preflight {
                if (-not (Test-MPIOInstalled)) { "MPIO is not installed — install + reboot first" }
                elseif (-not (Get-Command Enable-MSDSMAutomaticClaim -ErrorAction SilentlyContinue)) { "MPIO cmdlets not loaded — reboot may be required after install" }
                else { $true }
            }.GetNewClosure() `
            -Apply {
                Enable-MSDSMAutomaticClaim -BusType iSCSI -ErrorAction Stop
                Set-MSDSMGlobalDefaultLoadBalancePolicy -Policy RR -ErrorAction Stop
            }.GetNewClosure() `
            -Undo {
                Disable-MSDSMAutomaticClaim -BusType iSCSI -Confirm:$false -ErrorAction SilentlyContinue
                if ($capPrevLB) {
                    Set-MSDSMGlobalDefaultLoadBalancePolicy -Policy $capPrevLB -ErrorAction SilentlyContinue
                }
            }.GetNewClosure()
        Write-OutputColor "  Queued (Dry-Run): configure MPIO for iSCSI." -color "Warning"
        Add-SessionChange -Category "DryRun" -Description "Queued MPIO-for-iSCSI configuration"
        return $false
    }

    Write-OutputColor "" -color "Info"
    Write-OutputColor "  Configuring..." -color "Info"

    try {
        # Enable MPIO for iSCSI devices
        Write-OutputColor "  Enabling MPIO for iSCSI bus type..." -color "Info"
        Enable-MSDSMAutomaticClaim -BusType iSCSI -ErrorAction Stop
        Write-OutputColor "    iSCSI automatic claim enabled." -color "Success"

        # Set load balance policy to Round Robin
        Write-OutputColor "  Setting load balance policy to Round Robin..." -color "Info"
        Set-MSDSMGlobalDefaultLoadBalancePolicy -Policy RR -ErrorAction Stop
        Write-OutputColor "    Load balance policy set." -color "Success"

        # Show supported hardware
        Write-OutputColor "" -color "Info"
        Write-OutputColor "  MPIO Supported Hardware:" -color "Info"
        $supportedHW = Get-MSDSMSupportedHW -ErrorAction SilentlyContinue
        if ($supportedHW) {
            foreach ($hw in $supportedHW) {
                $vendor = if ($hw.VendorId) { $hw.VendorId.Trim() } else { "Unknown" }
                $product = if ($hw.ProductId) { $hw.ProductId.Trim() } else { "Unknown" }
                Write-OutputColor "    $vendor - $product" -color "Success"
            }
        }
        else {
            Write-OutputColor "    No hardware registered yet (will auto-detect on iSCSI connection)" -color "Info"
        }

        Add-SessionChange -Category "System" -Description "Configured MPIO for iSCSI"
        Clear-MenuCache
        return $true
    }
    catch {
        Write-OutputColor "  Failed to configure MPIO: $_" -color "Error"
        return $false
    }
}

# Where a session is connected to, like 10.0.0.5:3260. That's not on the session, but on its connections.
function Get-iSCSISessionPortal {
    param($Session)
    foreach ($connection in $Session | Get-IscsiConnection -ErrorAction SilentlyContinue) { "$($connection.TargetAddress):$($connection.TargetPortNumber)" }
}

# Function to show iSCSI status
function Show-iSCSIStatus {
    Clear-Host
    Write-CenteredOutput "iSCSI & MPIO Status" -color "Info"

    Write-OutputColor "" -color "Info"

    # Initiator IQN (needed for SAN whitelist config)
    $initiatorIqn = (Get-InitiatorPort -ErrorAction SilentlyContinue | Select-Object -First 1).NodeAddress
    if ($initiatorIqn) {
        Write-OutputColor "  Initiator IQN: $initiatorIqn" -color "Info"
        Write-OutputColor "" -color "Info"
    }

    # iSCSI Sessions
    Write-OutputColor "  ┌────────────────────────────────────────────────────────────────────────┐" -color "Info"
    Write-OutputColor "  │$("  iSCSI SESSIONS".PadRight(72))│" -color "Info"
    Write-OutputColor "  ├────────────────────────────────────────────────────────────────────────┤" -color "Info"

    $sessions = Get-IscsiSession -ErrorAction SilentlyContinue
    if ($sessions) {
        foreach ($session in $sessions) {
            $line = "  $($session.TargetNodeAddress)"
            if ($line.Length -gt 72) { $line = $line.Substring(0, 69) + "..." }
            Write-OutputColor "  │$($line.PadRight(72))│" -color "Success"
            $portal = @(Get-iSCSISessionPortal $session) -join ', '
            $portalStr = "    Portal: $(if ($portal) { $portal } else { 'None' })"
            if ($portalStr.Length -gt 72) { $portalStr = $portalStr.Substring(0, 69) + "..." }
            Write-OutputColor "  │$($portalStr.PadRight(72))│" -color "Info"
            Write-OutputColor "  │$("    Persistent: $($session.IsPersistent) | Connected: $($session.IsConnected)".PadRight(72))│" -color "Info"
        }
    }
    else {
        Write-OutputColor "  │$("  No active iSCSI sessions".PadRight(72))│" -color "Warning"
    }
    Write-OutputColor "  └────────────────────────────────────────────────────────────────────────┘" -color "Info"

    # iSCSI Targets
    Write-OutputColor "" -color "Info"
    Write-OutputColor "  ┌────────────────────────────────────────────────────────────────────────┐" -color "Info"
    Write-OutputColor "  │$("  iSCSI TARGETS".PadRight(72))│" -color "Info"
    Write-OutputColor "  ├────────────────────────────────────────────────────────────────────────┤" -color "Info"

    $targets = Get-IscsiTarget -ErrorAction SilentlyContinue
    if ($targets) {
        foreach ($target in $targets) {
            $status = if ($target.IsConnected) { "[CONNECTED]" } else { "[DISCONNECTED]" }
            $color = if ($target.IsConnected) { "Success" } else { "Warning" }
            # Truncate long IQN names
            $iqn = $target.NodeAddress
            if ($iqn.Length -gt 60) { $iqn = $iqn.Substring(0, 57) + "..." }
            Write-OutputColor "  │$("  $iqn $status".PadRight(72))│" -color $color
        }
    }
    else {
        Write-OutputColor "  │$("  No iSCSI targets discovered".PadRight(72))│" -color "Warning"
    }
    Write-OutputColor "  └────────────────────────────────────────────────────────────────────────┘" -color "Info"

    # MPIO Status
    Write-OutputColor "" -color "Info"
    Write-OutputColor "  ┌────────────────────────────────────────────────────────────────────────┐" -color "Info"
    Write-OutputColor "  │$("  MPIO STATUS".PadRight(72))│" -color "Info"
    Write-OutputColor "  ├────────────────────────────────────────────────────────────────────────┤" -color "Info"

    if (Test-MPIOInstalled) {
        Write-OutputColor "  │$("  MPIO: Installed".PadRight(72))│" -color "Success"

        try {
            $policy = Get-MSDSMGlobalDefaultLoadBalancePolicy -ErrorAction SilentlyContinue
            $policyName = switch ($policy) {
                "RR" { "Round Robin" }
                "LQD" { "Least Queue Depth" }
                "FOO" { "Failover Only" }
                "LB" { "Least Blocks" }
                "WP" { "Weighted Paths" }
                default { $policy }
            }
            Write-OutputColor "  │$("  Load Balance Policy: $policyName".PadRight(72))│" -color "Info"
        }
        catch {
            Write-OutputColor "  │$("  Load Balance Policy: Unknown".PadRight(72))│" -color "Warning"
        }

        # Show MPIO iSCSI auto-claim state. Get-MSDSMAutomaticClaimSettings returns a per-bus-type
        # hashtable (e.g. @{ SAS = $true; iSCSI = $false }); a hashtable is ALWAYS truthy, so the old
        # `if ($mpioDisks)` printed "Enabled" even when iSCSI auto-claim was off. Read the iSCSI key.
        $mpioClaim = Get-MSDSMAutomaticClaimSettings -ErrorAction SilentlyContinue
        if ($null -ne $mpioClaim -and $mpioClaim['iSCSI']) {
            Write-OutputColor "  │$("  iSCSI Auto-Claim: Enabled".PadRight(72))│" -color "Success"
        }
        else {
            Write-OutputColor "  │$("  iSCSI Auto-Claim: Disabled".PadRight(72))│" -color "Warning"
        }
    }
    else {
        Write-OutputColor "  │$("  MPIO: Not Installed".PadRight(72))│" -color "Warning"
    }
    Write-OutputColor "  └────────────────────────────────────────────────────────────────────────┘" -color "Info"

    # iSCSI Disk Mappings
    Write-OutputColor "" -color "Info"
    Write-OutputColor "  ┌────────────────────────────────────────────────────────────────────────┐" -color "Info"
    Write-OutputColor "  │$("  DISK MAPPINGS".PadRight(72))│" -color "Info"
    Write-OutputColor "  ├────────────────────────────────────────────────────────────────────────┤" -color "Info"

    $iscsiDisks = Get-Disk -ErrorAction SilentlyContinue | Where-Object { $_.BusType -eq "iSCSI" }
    if ($iscsiDisks) {
        foreach ($disk in $iscsiDisks) {
            $sizeGB = [math]::Round($disk.Size / 1GB, 1)
            $status = $disk.OperationalStatus
            $lineStr = "  Disk $($disk.Number): $($disk.FriendlyName) | $sizeGB GB | $status"
            if ($lineStr.Length -gt 72) { $lineStr = $lineStr.Substring(0, 69) + "..." }
            Write-OutputColor "  │$($lineStr.PadRight(72))│" -color "Success"
        }
    }
    else {
        Write-OutputColor "  │$("  No iSCSI disks found".PadRight(72))│" -color "Info"
    }
    Write-OutputColor "  └────────────────────────────────────────────────────────────────────────┘" -color "Info"
}

# Function to disconnect iSCSI targets
function Disconnect-iSCSITargets {
    Clear-Host
    Write-CenteredOutput "Disconnect iSCSI Targets" -color "Info"

    if (Test-DryRunStop 'disconnecting iSCSI targets') { return }

    $sessions = @(Get-IscsiSession -ErrorAction SilentlyContinue)

    if (-not $sessions) {
        Write-OutputColor "" -color "Info"
        Write-OutputColor "  No active iSCSI sessions to disconnect." -color "Info"
        return
    }

    Write-OutputColor "" -color "Info"
    Write-OutputColor "  Active iSCSI Sessions:" -color "Info"
    Write-OutputColor "" -color "Info"

    $index = 1
    foreach ($session in $sessions) {
        $iqn = $session.TargetNodeAddress
        if ($iqn.Length -gt 50) { $iqn = $iqn.Substring(0, 47) + "..." }
        Write-OutputColor "  [$index] $iqn" -color "Info"
        $portal = @(Get-iSCSISessionPortal $session) -join ', '
        Write-OutputColor "      Portal: $(if ($portal) { $portal } else { 'None' })" -color "Info"
        $index++
    }

    Write-OutputColor "" -color "Info"
    Write-OutputColor "  [A] Disconnect ALL sessions" -color "Warning"
    Write-OutputColor "  [B] ◄ Back (keep sessions)" -color "Info"
    Write-OutputColor "" -color "Info"

    $choice = Read-Host "  Select session to disconnect"

    $navResult = Test-NavigationCommand -UserInput $choice
    if ($navResult.ShouldReturn) { return }

    if ($choice -match '^[Aa]$') {
        if (Confirm-UserAction -Message "Disconnect ALL iSCSI sessions? This may cause data loss if disks are in use!") {
            foreach ($session in $sessions) {
                try {
                    Disconnect-IscsiTarget -NodeAddress $session.TargetNodeAddress -Confirm:$false -ErrorAction Stop
                    Write-OutputColor "  Disconnected: $($session.TargetNodeAddress)" -color "Success"
                }
                catch {
                    Write-OutputColor "  Failed to disconnect: $_" -color "Error"
                }
            }
        }
    }
    elseif ($choice -match '^\d+$') {
        $selectedIndex = [int]$choice
        if ($selectedIndex -ge 1 -and $selectedIndex -le $sessions.Count) {
            $selectedSession = $sessions[$selectedIndex - 1]
            if (Confirm-UserAction -Message "Disconnect session to $($selectedSession.TargetNodeAddress)?") {
                try {
                    Disconnect-IscsiTarget -NodeAddress $selectedSession.TargetNodeAddress -Confirm:$false -ErrorAction Stop
                    Write-OutputColor "  Disconnected successfully." -color "Success"
                }
                catch {
                    Write-OutputColor "  Failed to disconnect: $_" -color "Error"
                }
            }
        }
        else {
            Write-OutputColor "  Invalid selection. Enter 1-$($sessions.Count), A, or B." -color "Error"
        }
    }
}

# Function to show iSCSI & SAN Management menu
function Show-iSCSISANMenu {
    Clear-Host

    Write-OutputColor "" -color "Info"
    Write-OutputColor "  ╔════════════════════════════════════════════════════════════════════════╗" -color "Info"
    Write-OutputColor "  ║$(("                      iSCSI & SAN MANAGEMENT").PadRight(72))║" -color "Info"
    Write-OutputColor "  ╚════════════════════════════════════════════════════════════════════════╝" -color "Info"
    Write-OutputColor "" -color "Info"

    Write-OutputColor "  ┌────────────────────────────────────────────────────────────────────────┐" -color "Info"
    Write-OutputColor "  │$("  CONFIGURATION".PadRight(72))│" -color "Info"
    Write-OutputColor "  ├────────────────────────────────────────────────────────────────────────┤" -color "Info"
    Write-MenuItem "[1]  Configure iSCSI NICs"
    Write-MenuItem "[2]  Identify NICs (disable/enable for switch ID)"
    Write-MenuItem "[3]  Test iSCSI Cabling (A/B side check)"
    Write-MenuItem "[4]  Discover SAN Targets (ping test)"
    Write-OutputColor "  └────────────────────────────────────────────────────────────────────────┘" -color "Info"
    Write-OutputColor "" -color "Info"

    Write-OutputColor "  ┌────────────────────────────────────────────────────────────────────────┐" -color "Info"
    Write-OutputColor "  │$("  CONNECTION".PadRight(72))│" -color "Info"
    Write-OutputColor "  ├────────────────────────────────────────────────────────────────────────┤" -color "Info"
    Write-MenuItem "[5]  Connect to iSCSI Targets"
    Write-MenuItem "[6]  Configure MPIO Multipath"
    Write-MenuItem "[7]  Show iSCSI/MPIO Status"
    Write-MenuItem "[8]  Disconnect iSCSI Targets"
    Write-OutputColor "  └────────────────────────────────────────────────────────────────────────┘" -color "Info"
    Write-OutputColor "" -color "Info"

    Write-OutputColor "  [B] ◄ Back to Host Network    [M] ◄◄ Server Config" -color "Info"
    Write-OutputColor "" -color "Info"

    $choice = Read-Host "  Select"
    return $choice
}

# Function to run iSCSI & SAN Management menu
function Start-Show-iSCSISANMenu {
    while ($true) {
        if ($script:ReturnToMainMenu) { return }
        $choice = Show-iSCSISANMenu

        $navResult = Test-NavigationCommand -UserInput $choice
        if ($navResult.Action -eq "exit") {
            Exit-Script
            return
        }
        if ($navResult.Action -eq "back") {
            return
        }

        switch ($choice) {
            "1" {
                Set-iSCSIConfiguration
                Write-PressEnter
            }
            "2" {
                # NIC identification helper
                $adapters = @(Get-NetAdapter -ErrorAction SilentlyContinue | Where-Object {
                    $_.Name -notlike "vEthernet*" -and
                    $_.InterfaceDescription -notlike "*Hyper-V*" -and
                    $_.InterfaceDescription -notlike "*Virtual*"
                })

                if ($adapters.Count -eq 0) {
                    Write-OutputColor "  No physical adapters found." -color "Error"
                    Write-PressEnter
                }
                else {
                    while ($true) {
                        if ($script:ReturnToMainMenu) { return }
                        $identifyChoice = Show-NICIdentificationMenu -Adapters $adapters
                        if ($identifyChoice -match '^[Bb]$') {
                            break
                        }
                        elseif ($identifyChoice -match '^[Rr]$') {
                            # Refresh adapter list
                            $adapters = @(Get-NetAdapter -ErrorAction SilentlyContinue | Where-Object {
                                $_.Name -notlike "vEthernet*" -and
                                $_.InterfaceDescription -notlike "*Hyper-V*" -and
                                $_.InterfaceDescription -notlike "*Virtual*"
                            })
                            continue
                        }
                        elseif ($identifyChoice -match '^\d+$') {
                            $idx = [int]$identifyChoice
                            if ($idx -ge 1 -and $idx -le $adapters.Count) {
                                Disable-NICForIdentification -Adapter $adapters[$idx - 1]
                                # Refresh after enable
                                $adapters = @(Get-NetAdapter -ErrorAction SilentlyContinue | Where-Object {
                                    $_.Name -notlike "vEthernet*" -and
                                    $_.InterfaceDescription -notlike "*Hyper-V*" -and
                                    $_.InterfaceDescription -notlike "*Virtual*"
                                })
                            }
                        }
                    }
                }
            }
            "3" {
                # Test iSCSI cabling (A/B side check)
                Write-OutputColor "" -color "Info"
                $null = Test-iSCSICabling
                Write-PressEnter
            }
            "4" {
                Write-OutputColor "" -color "Info"
                $null = Test-SANTargetConnectivity
                Write-PressEnter
            }
            "5" {
                # Connect to iSCSI Targets
                Clear-Host
                Write-CenteredOutput "Connect to iSCSI Targets" -color "Info"

                $hostNumber = Get-HostNumberFromHostname
                if ($hostNumber) {
                    # Show primary and retry order
                    $allPairs = Get-SANTargetsForHost -HostNumber $hostNumber -AllPairsInRetryOrder
                    if (-not $allPairs -or @($allPairs).Count -eq 0) {
                        Write-OutputColor "  No SAN target pairs configured for host #$hostNumber." -color "Warning"
                        Write-PressEnter
                        continue
                    }
                    Write-OutputColor "" -color "Info"
                    Write-OutputColor "  Host #$hostNumber SAN target priority:" -color "Info"
                    $priority = 1
                    foreach ($pair in $allPairs) {
                        $marker = if ($priority -eq 1) { "(Primary)" } else { "" }
                        Write-OutputColor "    $priority. $($pair.Labels) - A:$($pair.A) B:$($pair.B) $marker" -color "Info"
                        $priority++
                    }
                    Write-OutputColor "" -color "Info"

                    Write-OutputColor "  [A] Auto-detect (ping test with retry)" -color "Success"
                    Write-OutputColor "  [M] Manual (enter IPs)" -color "Success"
                    Write-OutputColor "  [P] Use primary pair ($($allPairs[0].Labels)) without testing" -color "Success"
                    Write-OutputColor "  [B] ◄ Back" -color "Info"
                    Write-OutputColor "" -color "Info"

                    $connectChoice = Read-Host "  Select"
                    # Match this menu's own action letters (A/M/P) BEFORE the nav check — otherwise
                    # Test-NavigationCommand consumes 'M' as the home token and silently exits the
                    # whole iSCSI/SAN menu, making [M] Manual unreachable dead code (same class fixed
                    # in Set-iSCSIConfiguration). Only OTHER input (b/back/0/...) is treated as nav.
                    if ($connectChoice -notmatch '^[AaMmPp]$') {
                        $navResult = Test-NavigationCommand -UserInput $connectChoice
                        if ($navResult.ShouldReturn) { return }
                    }

                    switch -Regex ($connectChoice) {
                        '^[Aa]$' {
                            # Auto-detect with retry
                            $result = Find-ReachableSANTargets -HostNumber $hostNumber
                            if ($result.Success) {
                                Write-OutputColor "" -color "Info"
                                if (Confirm-UserAction -Message "Connect to $($result.Pair.Labels)?") {
                                    Connect-iSCSITargets -TargetPortalAddresses @($result.Pair.A, $result.Pair.B)
                                }
                            }
                        }
                        '^[Mm]$' {
                            Write-OutputColor "" -color "Info"
                            Write-OutputColor "  Enter target portal IPs (comma-separated):" -color "Warning"
                            $manualTargets = Read-Host
                            $navResult = Test-NavigationCommand -UserInput $manualTargets
                            if ($navResult.ShouldReturn) { return }
                            if (-not [string]::IsNullOrWhiteSpace($manualTargets)) {
                                $targetList = @($manualTargets -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ })
                                if ($targetList.Count -gt 0) {
                                    Connect-iSCSITargets -TargetPortalAddresses $targetList
                                } else {
                                    Write-OutputColor "  No valid target IPs after trimming." -color "Warning"
                                }
                            }
                        }
                        '^[Pp]$' {
                            Write-OutputColor "" -color "Info"
                            Write-OutputColor "  Connecting to primary pair: $($allPairs[0].Labels)" -color "Info"
                            Connect-iSCSITargets -TargetPortalAddresses @($allPairs[0].A, $allPairs[0].B)
                        }
                        '^[Bb]$' {
                            # Back - do nothing
                        }
                    }
                }
                else {
                    Write-OutputColor "" -color "Info"
                    Write-OutputColor "  Could not detect host number from hostname." -color "Warning"
                    Write-OutputColor "  Expected format: XXXXXX-HV# (e.g., 123456-HV1)" -color "Info"
                    Write-OutputColor "" -color "Info"

                    Write-OutputColor "  Enter host number manually (1-24) or target IPs:" -color "Warning"
                    $manualInput = Read-Host
                    $navResult = Test-NavigationCommand -UserInput $manualInput
                    if ($navResult.ShouldReturn) { return }

                    if ($manualInput -match '^\d+$' -and [int]$manualInput -ge 1 -and [int]$manualInput -le 24) {
                        # User entered a host number
                        $hostNumber = [int]$manualInput
                        $result = Find-ReachableSANTargets -HostNumber $hostNumber
                        if ($result.Success) {
                            Write-OutputColor "" -color "Info"
                            if (Confirm-UserAction -Message "Connect to $($result.Pair.Labels)?") {
                                Connect-iSCSITargets -TargetPortalAddresses @($result.Pair.A, $result.Pair.B)
                            }
                        }
                    }
                    elseif ($manualInput -match '^\d+$') {
                        Write-OutputColor "  Invalid host number. Enter 1-24." -color "Error"
                    }
                    elseif (-not [string]::IsNullOrWhiteSpace($manualInput)) {
                        # User entered IPs
                        $targetList = $manualInput -split ',' | ForEach-Object { $_.Trim() }
                        Connect-iSCSITargets -TargetPortalAddresses $targetList
                    }
                }
                Write-PressEnter
            }
            "6" {
                $null = Initialize-MPIOForISCSI
                Write-PressEnter
            }
            "7" {
                Show-iSCSIStatus
                Write-PressEnter
            }
            "8" {
                Disconnect-iSCSITargets
                Write-PressEnter
            }
            "M" {
                $script:ReturnToMainMenu = $true
                return
            }
            default {
                Write-OutputColor "  Invalid choice. Enter 1-8, B, or M." -color "Error"
                Start-Sleep -Seconds 1
            }
        }
    }
}
#endregion
