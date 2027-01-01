#region ===== INPUT VALIDATION FUNCTIONS =====
# For files that people write themselves. If there's a typing mistake in one, ConvertFrom-Json in Windows
# PowerShell answers with the whole text, and that goes into the transcript even if the error is caught.
# Settings and batch files can hold passwords. So this looks for the mistake first, and says where it is.
function ConvertFrom-JsonText {
    param (
        [Parameter(Mandatory=$true, ValueFromPipeline=$true)]
        [AllowEmptyString()]
        [string]$Text
    )

    process {
        # PowerShell 7 doesn't have that problem
        if ($PSVersionTable.PSVersion.Major -lt 6) {
            Add-Type -AssemblyName System.Web.Extensions
            $reader = New-Object System.Web.Script.Serialization.JavaScriptSerializer -Property @{ MaxJsonLength = [int]::MaxValue; RecursionLimit = 1024 }
            $problem = $null
            try { $null = $reader.DeserializeObject($Text) }
            catch { $problem = $_.Exception.InnerException.Message }
            if ($problem) {
                $at = -1
                $position = [regex]::Match($problem, '^(.+?)\.? \((\d+)\): ')
                $word = [regex]::Match($problem, '(?s)^Invalid JSON primitive: (.+)\.$')
                if ($position.Success) {
                    $at = [int]$position.Groups[2].Value
                    $what = switch -Regex ($position.Groups[1].Value) {
                        'escape'       { 'a backslash has to be doubled: \\' }
                        'Unterminated' { 'a closing quote is missing'; $at = -1 }
                        default        { $_ -replace '^Invalid (\w+) passed in, ', 'in an $1, ' }
                    }
                }
                elseif ($word.Success) {
                    $what = 'a value needs quotes, or there is a bracket too many'
                    $at = $Text.IndexOf($word.Groups[1].Value)
                }
                else {
                    $what = 'a comma too many, or a value is missing'
                    $comma = [regex]::Match($Text, '[,:]\s*[,\]}]')
                    if ($comma.Success) { $at = $comma.Index }
                }
                $where = if ($at -ge 0) { "near line $($Text.Substring(0, [Math]::Min($at, $Text.Length)).Split("`n").Count)" } else { 'in the file' }
                throw "Typing mistake ${where}: $what"
            }
        }
        # The comma keeps a list with one entry a list
        , (ConvertFrom-Json -InputObject $Text -ErrorAction Stop)
    }
}

# Function to validate Windows hostname
function Test-ValidHostname {
    param (
        [Parameter(Mandatory=$true)]
        [ValidateNotNullOrEmpty()]
        [string]$Hostname
    )

    # Reject null bytes (injection prevention)
    if ($Hostname.Contains([char]0)) { return $false }

    # Check length (1-15 characters)
    if ($Hostname.Length -lt 1 -or $Hostname.Length -gt 15) {
        return $false
    }

    # Can contain letters, numbers, hyphens. Cannot start/end with hyphen
    # ASCII-only regex naturally rejects Unicode lookalike characters
    if ($Hostname -notmatch '^[a-zA-Z0-9][a-zA-Z0-9-]*[a-zA-Z0-9]$' -and $Hostname -notmatch '^[a-zA-Z0-9]$') {
        return $false
    }

    return $true
}

# Get specific rejection reason for an invalid hostname (for detailed error messages)
function Get-HostnameValidationError {
    param (
        [Parameter(Mandatory=$true)]
        [string]$Hostname
    )

    if ($Hostname.Length -gt 15) { return "Too long: $($Hostname.Length) characters (max 15)" }
    if ($Hostname.Length -lt 1) { return "Hostname cannot be empty" }
    if ($Hostname -match '[^a-zA-Z0-9-]') { return "Invalid characters (letters, digits, and hyphens only)" }
    if ($Hostname.StartsWith('-')) { return "Cannot start with a hyphen" }
    if ($Hostname.EndsWith('-')) { return "Cannot end with a hyphen" }
    return $null
}

# Function to validate IPv4 address
function Test-ValidIPAddress {
    param (
        [Parameter(Mandatory=$true)]
        [string]$IPAddress
    )

    # Reject null bytes (injection prevention)
    if ($IPAddress.Contains([char]0)) { return $false }

    # Remove CIDR if present
    $ip = $IPAddress -replace '/\d+$', ''

    try {
        $parsed = [System.Net.IPAddress]::Parse($ip)

        # Must be IPv4
        if ($parsed.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) {
            return $false
        }

        # Verify 4 octets, each 0-255
        $octets = $ip -split '\.'
        if ($octets.Count -ne 4) { return $false }

        foreach ($octet in $octets) {
            $num = [int]$octet
            if ($num -lt 0 -or $num -gt 255) { return $false }
        }

        return $true
    }
    catch {
        return $false
    }
}

# Function to validate VLAN ID (1-4094)
function Test-ValidVLANId {
    param (
        [Parameter(Mandatory=$true)]
        $VLANId
    )

    # Try to convert to int and validate range
    $id = $VLANId -as [int]
    if ($null -eq $id) { return $false }
    return ($id -ge 1 -and $id -le 4094)
}

# Function for yes/no confirmation with consistent handling
function Confirm-UserAction {
    param (
        [Parameter(Mandatory=$true)]
        [string]$Message,
        [switch]$DefaultYes
    )

    # -Silent asks nothing: the answer is the default one
    if ($script:CLISilent) {
        return $DefaultYes.IsPresent
    }

    $prompt = if ($DefaultYes) { "$Message [Y/n]" } else { "$Message [y/N]" }
    # With -OutputFormat JSON, only stderr gets to the screen
    if ($script:CLIOutputFormat -eq 'JSON') { [Console]::Error.WriteLine($prompt) }
    else { Write-OutputColor $prompt -color "Info" }
    $response = Read-Host
    if ($response) { $response = $response.Trim() }

    if ([string]::IsNullOrWhiteSpace($response)) {
        return $DefaultYes.IsPresent
    }

    return $response -match '^(y|yes)$'
}

# Function to get validated input with retry logic
function Get-ValidatedInput {
    param (
        [Parameter(Mandatory=$true)]
        [string]$Prompt,
        [Parameter(Mandatory=$true)]
        [scriptblock]$ValidationScript,
        [string]$ErrorMessage = "Invalid input. Please try again.",
        [int]$MaxAttempts = 3,
        [switch]$AllowEmpty
    )

    $attempts = 0

    while ($attempts -lt $MaxAttempts) {
        Write-OutputColor $Prompt -color "Info"
        $userResponse = Read-Host

        if ([string]::IsNullOrWhiteSpace($userResponse)) {
            if ($AllowEmpty) {
                return $null
            }
            $attempts++
            $remaining = $MaxAttempts - $attempts
            if ($remaining -gt 0) {
                Write-OutputColor "  Input cannot be empty. ($remaining attempt(s) remaining)" -color "Error"
            }
            continue
        }

        if (& $ValidationScript $userResponse) {
            return $userResponse
        }

        $attempts++
        $remaining = $MaxAttempts - $attempts
        if ($remaining -gt 0) {
            Write-OutputColor "  $ErrorMessage ($remaining attempt(s) remaining)" -color "Error"
        }
    }

    Write-OutputColor "  Maximum attempts reached." -color "Critical"
    return $null
}

#endregion