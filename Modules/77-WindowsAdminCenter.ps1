#region ===== WINDOWS ADMIN CENTER (WAC GATEWAY) =====
# Install and configure the Windows Admin Center gateway on this host. WAC is
# Microsoft's browser-based management surface; this module covers the parts
# that script cleanly: install the gateway, bind it to a port + TLS cert,
# open the firewall, report status, and uninstall. All but the last can be undone.
#
# Since version 2410 Microsoft's installer is an EXE (made with Inno Setup) and the
# service has another name. The older MSI still works if somebody has it.
#
# Supply chain: RackStack never runs an installer it hasn't verified. The installer's
# source is operator-controlled — an operator-provided local path (default), or
# (opt-in, confirmed) a download from Microsoft's official https://aka.ms URL —
# and in BOTH cases the file must pass an Authenticode check (signature Valid
# AND signed by "O=Microsoft Corporation") before it runs. A failed check deletes
# the file and refuses to install.
#
# Out of scope: extension management, Virtualization Mode,
# Azure-connected / Arc-integrated WAC, post-install cert re-binding automation
# (printed as guidance), and managed-node setup (node readiness already lives in
# the WACConnectivityAudit action). This module is gateway-host-only.
#
# Secrets: none — WAC uses Windows / Azure AD auth; nothing SecureString-worthy
# is collected, so no hardened-state staging is needed.

$script:WACServiceNames = @('WindowsAdminCenter', 'ServerManagementGateway')
$script:WACDownloadUrl = 'https://aka.ms/WACDownload'

# The gateway's service, whichever version is installed
function Get-WACService {
    return (Get-Service -Name $script:WACServiceNames -ErrorAction SilentlyContinue | Select-Object -First 1)
}

# Is the WAC gateway installed? Service presence is authoritative.
function Test-WACInstalled {
    return ($null -ne (Get-WACService))
}

# The gateway's port, or nothing. The old version has it in the registry. The current one doesn't: there it's
# the port its program listens on for other computers, so it has to be running.
function Get-WACPort {
    param([Parameter(Mandatory = $true)][string]$ServiceName)
    if ($ServiceName -eq 'ServerManagementGateway') {
        return (Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\ServerManagementExperience' -ErrorAction SilentlyContinue).SmePort
    }
    $program = "$((Get-CimInstance Win32_Service -Filter "Name='$ServiceName'" -ErrorAction SilentlyContinue).PathName)" -replace '^"?([^"]+?\.exe).*$', '$1'
    if (-not $program) { return $null }
    $folder = (Split-Path -Parent $program) + '\'
    $running = @(Get-Process -ErrorAction SilentlyContinue | Where-Object { "$($_.Path)".StartsWith($folder, [StringComparison]::OrdinalIgnoreCase) } | ForEach-Object { $_.Id })
    return (Get-NetTCPConnection -State Listen -ErrorAction SilentlyContinue | Where-Object { $_.OwningProcess -in $running -and $_.LocalAddress -notin '127.0.0.1', '::1' } | Sort-Object LocalPort | Select-Object -First 1).LocalPort
}

# How to uninstall it without questions: a program and its arguments, or nothing if the registry doesn't say.
function Get-WACUninstaller {
    foreach ($root in @('HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall',
                        'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall')) {
        foreach ($key in @(Get-ChildItem -LiteralPath $root -ErrorAction SilentlyContinue)) {
            $entry = Get-ItemProperty -LiteralPath $key.PSPath -ErrorAction SilentlyContinue
            if ("$($entry.DisplayName)" -notmatch 'Windows Admin Center') { continue }
            if ($key.PSChildName -match '^\{[0-9A-Fa-f-]{36}\}$') {
                return @{ FilePath = 'msiexec.exe'; ArgumentList = @('/x', $key.PSChildName, '/qn', '/norestart') }
            }
            if ("$($entry.UninstallString)" -match '^"?([^"]+\\unins\d+\.exe)"?') {
                $regexMatches = $matches
                return @{ FilePath = $regexMatches[1]; ArgumentList = @('/VERYSILENT', '/SUPPRESSMSGBOXES', '/NORESTART') }
            }
        }
    }
    return $null
}

# Uninstall the gateway. $true if it worked.
function Invoke-WACUninstaller {
    $how = Get-WACUninstaller
    if (-not $how) {
        Write-OutputColor "  Windows has no way to uninstall it without questions. Remove it under Settings > Apps." -color "Error"
        return $false
    }
    $code = (Start-Process @how -Wait -PassThru).ExitCode
    if ($code -notin @(0, 3010, 1641)) {
        Write-OutputColor "  Uninstall failed (exit $code)." -color "Error"
        return $false
    }
    if ($code -ne 0) { $script:RebootNeeded = $true }
    return $true
}

# Status object (peer of Get-NPSStatus / Get-SIEMForwarderStatus).
function Get-WACStatus {
    $svc = Get-WACService
    $installed = ($null -ne $svc)
    $port = $null; $listening = $false
    if ($installed) {
        $port = Get-WACPort -ServiceName $svc.Name
        if ($port) {
            try { $listening = [bool](Get-NetTCPConnection -State Listen -LocalPort ([int]$port) -ErrorAction SilentlyContinue) } catch { }
        }
    }
    return [PSCustomObject]@{
        Installed     = $installed
        ServiceStatus = if ($svc) { "$($svc.Status)" } else { "" }
        Port          = $port
        PortListening = $listening
    }
}

# Validate an operator-supplied path (rooted, exists, .exe or .msi, no traversal/reparse).
function Test-WACSafeMsiPath {
    param([string]$Path)
    if ([string]::IsNullOrWhiteSpace($Path)) { return $false }
    if ($Path -match '\.\.' -or $Path.Contains([char]0) -or $Path.Length -gt 255) { return $false }
    if (-not [System.IO.Path]::IsPathRooted($Path)) { return $false }
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return $false }
    if ([System.IO.Path]::GetExtension($Path) -notin '.exe', '.msi') { return $false }
    try {
        $item = Get-Item -LiteralPath $Path -Force -ErrorAction Stop
        if ($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint) { return $false }
    }
    catch { return $false }
    return $true
}

# Fail-closed Authenticode gate. The installer must be Valid and signed by
# Microsoft before it is ever executed.
function Test-WACMsiSignature {
    param([Parameter(Mandatory = $true)][string]$Path)
    try {
        $sig = Get-AuthenticodeSignature -LiteralPath $Path -ErrorAction Stop
        if ("$($sig.Status)" -ne 'Valid') {
            Write-OutputColor "  Authenticode signature is not Valid (status: $($sig.Status)) — refusing to install." -color "Error"
            return $false
        }
        if (($null -eq $sig.SignerCertificate) -or ($sig.SignerCertificate.Subject -notmatch 'O=Microsoft Corporation')) {
            Write-OutputColor "  The installer is not signed by Microsoft Corporation, so it will not be installed." -color "Error"
            return $false
        }
    }
    catch {
        Write-OutputColor "  Could not verify the signature: $($_.Exception.Message)" -color "Error"
        return $false
    }
    return $true
}

# Download the installer from Microsoft's official URL (opt-in, confirmed by caller).
# Returns the path of the file, in a folder only administrators can open, or $null on failure.
function Get-WACMsiDownload {
    $dest = New-ProtectedFilePath -SubDir 'download' -FileName 'WindowsAdminCenter.exe'
    if (-not $dest) { return $null }
    try {
        [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
        Write-OutputColor "  Downloading the installer from $($script:WACDownloadUrl) ..." -color "Info"
        $ProgressPreference = 'SilentlyContinue'     # Windows PowerShell 5.1 is many times slower with the progress bar
        Invoke-WebRequest -Uri $script:WACDownloadUrl -OutFile $dest -UseBasicParsing -ErrorAction Stop
        return $dest
    }
    catch {
        Write-OutputColor "  Download failed: $($_.Exception.Message)" -color "Error"
        if (Test-Path -LiteralPath $dest) { Remove-Item -LiteralPath $dest -Force -ErrorAction SilentlyContinue }
        return $null
    }
}

# Let the operator pick an existing Server-Auth certificate by thumbprint, or
# return $null to let the installer generate a self-signed certificate.
function Select-WACCertificate {
    $serverAuth = '1.3.6.1.5.5.7.3.1'
    $certs = @(Get-ChildItem -Path Cert:\LocalMachine\My -ErrorAction SilentlyContinue | Where-Object {
            $_.HasPrivateKey -and $_.NotAfter -gt (Get-Date) -and
            ((@($_.EnhancedKeyUsageList).Count -eq 0) -or (@($_.EnhancedKeyUsageList | ForEach-Object { $_.ObjectId }) -contains $serverAuth))
        })
    if ($certs.Count -eq 0) {
        Write-OutputColor "  No suitable Server-Authentication certificate in LocalMachine\My." -color "Warning"
        Write-OutputColor "  The installer will generate a self-signed certificate." -color "Info"
        return $null
    }
    Write-OutputColor "  Certificates available for the WAC gateway:" -color "Info"
    for ($i = 0; $i -lt $certs.Count; $i++) {
        Write-OutputColor ("   [{0}] {1}  (expires {2})" -f ($i + 1), $certs[$i].Subject, $certs[$i].NotAfter.ToString('yyyy-MM-dd')) -color "Info"
    }
    Write-OutputColor "   [0] Generate a self-signed certificate instead" -color "Info"
    $pick = (Read-Host "  Select").Trim()
    if ($pick -eq '0' -or [string]::IsNullOrWhiteSpace($pick)) { return $null }
    if ($pick -match '^\d+$' -and [int]$pick -ge 1 -and [int]$pick -le $certs.Count) {
        return $certs[[int]$pick - 1].Thumbprint
    }
    Write-OutputColor "  Invalid selection; the installer will generate a self-signed certificate." -color "Warning"
    return $null
}

# Open the chosen WAC TCP port (reversible — undo removes only our rule).
function Enable-WACFirewallRule {
    param([Parameter(Mandatory = $true)][int]$Port)
    $ruleName = "RackStack WAC HTTPS $Port"
    if (Get-NetFirewallRule -DisplayName $ruleName -ErrorAction SilentlyContinue) { return }
    try {
        New-NetFirewallRule -DisplayName $ruleName -Direction Inbound -Protocol TCP -LocalPort $Port `
            -Action Allow -Profile Domain, Private -ErrorAction Stop | Out-Null
        Write-OutputColor "  Opened TCP $Port (Domain + Private profiles)." -color "Success"
        Add-UndoAction -Category "Security" -Description "Opened WAC firewall port $Port" -UndoScript {
            param($Name)
            Remove-NetFirewallRule -DisplayName $Name -ErrorAction SilentlyContinue
        } -UndoParams @{ Name = $ruleName }
    }
    catch {
        Write-OutputColor "  Could not open the firewall port: $($_.Exception.Message)" -color "Warning"
    }
}

# Run the (already-verified) installer. Returns its exit code.
function Invoke-WACInstaller {
    param([string]$Installer, [int]$Port, [string]$CertOption, [string]$Thumbprint)
    $log = Join-Path (Split-Path -Parent $Installer) 'wac-install.log'
    $ownCert = $CertOption -eq 'installed' -and -not [string]::IsNullOrWhiteSpace($Thumbprint)
    if ([System.IO.Path]::GetExtension($Installer) -eq '.msi') {
        $program = 'msiexec.exe'
        $options = @('/i', "`"$Installer`"", '/qn', '/norestart', "SME_PORT=$Port", "SSL_CERTIFICATE_OPTION=$CertOption")
        if ($ownCert) { $options += "SME_THUMBPRINT=$Thumbprint" }
        $options += @('/l*v', "`"$log`"")
    }
    else {
        # It may not restart the server by itself, and says with 3010 (as msiexec does) that it needs one
        $program = $Installer
        $options = @('/VERYSILENT', '/SUPPRESSMSGBOXES', '/NORESTART', '/RESTARTEXITCODE=3010', "/LOG=`"$log`"", "/HTTPSPortNumber=$Port")
        if ($ownCert) { $options += "/CertificateThumbprint=$Thumbprint" }
    }
    $proc = Start-Process -FilePath $program -ArgumentList $options -Wait -PassThru
    if ($proc.ExitCode -eq 8 -and $program -eq $Installer) {
        Write-OutputColor "  Windows has to restart before this can be installed. Restart the server and try again." -color "Error"
    }
    elseif ($proc.ExitCode -notin @(0, 3010, 1641)) {
        Write-OutputColor "  The installer exited $($proc.ExitCode). See log: $log" -color "Error"
    }
    return $proc.ExitCode
}

# Interactive: install + configure the WAC gateway.
function Install-WAC {
    Clear-Host
    Write-CenteredOutput "Install Windows Admin Center" -color "Info"
    if (Test-WACInstalled) {
        Write-OutputColor "  Windows Admin Center is already installed." -color "Info"; return
    }
    if ((Get-CimInstance -ClassName Win32_ComputerSystem -OperationTimeoutSec 8 -ErrorAction SilentlyContinue).DomainRole -ge 4) {
        Write-OutputColor "  This is a domain controller. Microsoft doesn't support Windows Admin Center on one." -color "Error"; return
    }

    # --- Source: operator-provided installer, or opt-in Microsoft download. ---
    Write-OutputColor "  Path to the Windows Admin Center installer (blank to download from Microsoft):" -color "Info"
    $msiPath = (Read-Host).Trim().Trim('"')
    $navResult = Test-NavigationCommand -UserInput $msiPath
    if ($navResult.ShouldReturn) { return }
    if ([string]::IsNullOrWhiteSpace($msiPath)) {
        if (-not (Confirm-UserAction -Message "Download the installer from $($script:WACDownloadUrl)?")) {
            Write-OutputColor "  Cancelled. To install without the internet, give the path of the installer." -color "Info"; return
        }
        $msiPath = Get-WACMsiDownload
        if (-not $msiPath) { return }
    }
    elseif (-not (Test-WACSafeMsiPath $msiPath)) {
        Write-OutputColor "  That path is invalid (it must be the full path of an .exe or .msi file that exists)." -color "Error"; return
    }
    else {
        # Check and install a copy in the protected folder: nobody can swap that one in between.
        $copy = New-ProtectedFilePath -SubDir 'download' -FileName "WindowsAdminCenter$([System.IO.Path]::GetExtension($msiPath))"
        if (-not $copy) { return }
        try { Copy-Item -LiteralPath $msiPath -Destination $copy -Force -ErrorAction Stop }
        catch { Write-OutputColor "  Could not copy the installer: $($_.Exception.Message)" -color "Error"; return }
        $msiPath = $copy
    }

    # --- Verify before doing anything else. ---
    if (-not (Test-WACMsiSignature -Path $msiPath)) {
        if (Test-Path -LiteralPath $msiPath) { Remove-Item -LiteralPath $msiPath -Force -ErrorAction SilentlyContinue }
        return
    }
    Write-OutputColor "  Installer verified (Microsoft-signed)." -color "Success"

    # --- Port + certificate. ---
    Write-OutputColor "  Gateway port [default 443; 6516 is the common alternative]:" -color "Info"
    $portIn = (Read-Host).Trim()
    $port = 443
    if ($portIn -match '^\d+$') { $port = [int]$portIn }
    if ($port -lt 1 -or $port -gt 65535) {
        Write-OutputColor "  Invalid port number. Enter 1-65535." -color "Error"
        Remove-Item -LiteralPath $msiPath -Force -ErrorAction SilentlyContinue
        return
    }

    $thumb = Select-WACCertificate
    $certOption = if ([string]::IsNullOrWhiteSpace($thumb)) { 'generate' } else { 'installed' }

    if (-not (Confirm-UserAction -Message "Install WAC on port $port (certificate: $certOption)?")) {
        Write-OutputColor "  Cancelled." -color "Info"
        if (Test-Path -LiteralPath $msiPath) { Remove-Item -LiteralPath $msiPath -Force -ErrorAction SilentlyContinue }
        return
    }

    if ($script:DryRunMode -and -not $script:ApplyingDryRunQueue) {
        $capMsi = $msiPath; $capPort = $port; $capOpt = $certOption; $capThumb = $thumb
        Push-DryRunStep -Label "Install Windows Admin Center (port $capPort)" -Category "Roles" -OneWay $false `
            -Params @{ Port = $capPort; CertOption = $capOpt } `
            -Preflight { if (Test-WACInstalled) { "WAC already installed" } else { $true } }.GetNewClosure() `
            -Apply {
                # Verify it again at commit time: the file could have been swapped
                # between queueing and apply (TOCTOU). Never run an unverified installer.
                if (-not (Test-WACMsiSignature -Path $capMsi)) {
                    Write-OutputColor "  The file changed since it was checked, so it will not be installed." -color "Error"
                    if (Test-Path -LiteralPath $capMsi) { Remove-Item -LiteralPath $capMsi -Force -ErrorAction SilentlyContinue }
                    return
                }
                $code = Invoke-WACInstaller -Installer $capMsi -Port $capPort -CertOption $capOpt -Thumbprint $capThumb
                # The file stays for the next try
                if ($code -notin @(0, 3010, 1641)) { return }
                if ($code -ne 0) { $script:RebootNeeded = $true }
                Enable-WACFirewallRule -Port $capPort
                if (Test-Path -LiteralPath $capMsi) { Remove-Item -LiteralPath $capMsi -Force -ErrorAction SilentlyContinue }
            }.GetNewClosure() `
            -Undo {
                # Reverse both the install AND the firewall rule we open on apply.
                if (-not (Invoke-WACUninstaller)) { throw 'Windows Admin Center is still installed' }
                Remove-NetFirewallRule -DisplayName "RackStack WAC HTTPS $capPort" -ErrorAction SilentlyContinue
            }.GetNewClosure()
        Write-OutputColor "  Queued (Dry-Run): install Windows Admin Center." -color "Warning"
        Add-SessionChange -Category "DryRun" -Description "Queued WAC install (port $capPort)"
        return
    }

    $code = Invoke-WACInstaller -Installer $msiPath -Port $port -CertOption $certOption -Thumbprint $thumb
    if (Test-Path -LiteralPath $msiPath) { Remove-Item -LiteralPath $msiPath -Force -ErrorAction SilentlyContinue }
    if ($code -notin @(0, 3010, 1641)) {
        Write-OutputColor "  WAC installation failed (exit $code)." -color "Error"; return
    }

    # Post-install verification.
    $ok = $false
    for ($w = 0; $w -lt 6; $w++) { if (Test-WACInstalled) { $ok = $true; break }; Start-Sleep -Seconds 5 }
    if (-not $ok) {
        Write-OutputColor "  Installer finished but the gateway service was not detected." -color "Warning"
    }
    else {
        Write-OutputColor "  Windows Admin Center installed (port $port)." -color "Success"
    }
    if ($code -in @(3010, 1641)) {
        $script:RebootNeeded = $true
        Write-OutputColor "  A restart is required to complete installation." -color "Warning"
    }
    Enable-WACFirewallRule -Port $port
    Add-SessionChange -Category "Roles" -Description "Installed Windows Admin Center (port $port)"
    Add-UndoAction -Category "Roles" -Description "Installed Windows Admin Center" -UndoScript {
        if (-not (Invoke-WACUninstaller)) { throw 'Windows Admin Center is still installed' }
    }
    Clear-MenuCache
}

# Interactive: uninstall the WAC gateway.
function Uninstall-WAC {
    Clear-Host
    Write-CenteredOutput "Uninstall Windows Admin Center" -color "Info"
    if (-not (Test-WACInstalled)) {
        Write-OutputColor "  Windows Admin Center is not installed." -color "Info"; return
    }
    if (-not (Confirm-UserAction -Message "Uninstall Windows Admin Center?")) {
        Write-OutputColor "  Cancelled." -color "Info"; return
    }

    if ($script:DryRunMode -and -not $script:ApplyingDryRunQueue) {
        Push-DryRunStep -Label "Uninstall Windows Admin Center" -Category "Roles" -OneWay $true `
            -Params @{ Service = (Get-WACService).Name } `
            -Preflight { if (Test-WACInstalled) { $true } else { "WAC not installed" } }.GetNewClosure() `
            -Apply { [void](Invoke-WACUninstaller) }.GetNewClosure()
        Write-OutputColor "  Queued (Dry-Run): uninstall Windows Admin Center. This can't be undone." -color "Warning"
        Add-SessionChange -Category "DryRun" -Description "Queued WAC uninstall"
        return
    }

    if (Invoke-WACUninstaller) {
        Write-OutputColor "  Windows Admin Center uninstalled." -color "Success"
        Add-SessionChange -Category "Roles" -Description "Uninstalled Windows Admin Center"
        Clear-MenuCache
    }
}

# Show the current WAC configuration (read-only).
function Show-WACConfig {
    Clear-Host
    Write-CenteredOutput "Windows Admin Center Status" -color "Info"
    $s = Get-WACStatus
    Write-OutputColor "  Installed       : $($s.Installed)" -color "Info"
    if ($s.Installed) {
        Write-OutputColor "  Service status  : $($s.ServiceStatus)" -color "Info"
        Write-OutputColor "  Gateway port    : $(if ($s.Port) { $s.Port } else { 'unknown' })" -color "Info"
        Write-OutputColor "  Port listening  : $($s.PortListening)" -color "Info"
        if ($s.Port) { Write-OutputColor "  URL             : https://$($env:COMPUTERNAME):$($s.Port)" -color "Info" }
    }
}

# CLI: WACStatus — read-only readiness (JSON-aware).
function Start-WACStatus {
    $s = Get-WACStatus
    if ($script:CLIOutputFormat -eq 'JSON') {
        Write-Output (@{
            Tool = $script:ToolFullName; Version = $script:ScriptVersion; Action = 'WACStatus'
            Timestamp = (Get-Date -Format "yyyy-MM-ddTHH:mm:ss"); Hostname = $env:COMPUTERNAME
            Installed = $s.Installed; ServiceStatus = $s.ServiceStatus; Port = $s.Port; PortListening = $s.PortListening
        } | ConvertTo-Json)
    }
    else {
        Show-WACConfig
    }
    return $true
}

# CLI: WACSetup — JSON status for automation; interactive menu on console.
function Start-WACSetup {
    if ($script:CLIOutputFormat -eq 'JSON' -or $script:CLISilent) { return (Start-WACStatus) }
    Show-WindowsAdminCenterManagement
    return $true
}

# Windows Admin Center submenu (Roles & Features > [13]).
function Show-WindowsAdminCenterManagement {
    while ($true) {
        if ($script:ReturnToMainMenu) { return }
        Clear-Host
        Write-OutputColor "" -color "Info"
        Write-OutputColor "  ╔════════════════════════════════════════════════════════════════════════╗" -color "Info"
        Write-OutputColor "  ║$(("                       WINDOWS ADMIN CENTER (WAC)").PadRight(72))║" -color "Info"
        Write-OutputColor "  ╚════════════════════════════════════════════════════════════════════════╝" -color "Info"
        Write-OutputColor "" -color "Info"

        $s = Get-WACStatus
        $statusText = if (-not $s.Installed) { "Not Installed" } elseif ($s.ServiceStatus -eq 'Running') { "Running" } else { "Installed (stopped)" }
        $statusColor = if ($s.ServiceStatus -eq 'Running') { "Success" } else { "Warning" }

        Write-OutputColor "  ┌────────────────────────────────────────────────────────────────────────┐" -color "Info"
        Write-MenuItem "  Gateway" -Status $statusText -StatusColor $statusColor
        Write-OutputColor "  ├────────────────────────────────────────────────────────────────────────┤" -color "Info"
        Write-MenuItem "[1]  Install Windows Admin Center" -Status "Verified installer + port + certificate" -StatusColor "Info"
        Write-MenuItem "[2]  Show Status" -Status "Service, port, URL" -StatusColor "Info"
        Write-MenuItem "[3]  Uninstall" -Status "Removes the gateway" -StatusColor "Info"
        Write-OutputColor "  └────────────────────────────────────────────────────────────────────────┘" -color "Info"
        Write-OutputColor "" -color "Info"
        Write-OutputColor "  [B] ◄ Back" -color "Info"
        Write-OutputColor "" -color "Info"

        $choice = Read-Host "  Select"
        $navResult = Test-NavigationCommand -UserInput $choice
        if ($navResult.ShouldReturn) {
            if (Invoke-NavigationAction -NavResult $navResult) { return }
            return
        }
        switch ("$choice".ToUpper()) {
            "1" { Install-WAC; Write-PressEnter }
            "2" { Show-WACConfig; Write-PressEnter }
            "3" { Uninstall-WAC; Write-PressEnter }
            "B" { return }
            default {
                Write-OutputColor "  Invalid choice. Enter 1-3 or B." -color "Error"
                Start-Sleep -Seconds 1
            }
        }
    }
}
#endregion
