# File Server: Windows Server + IIS

Set up a file server for RackStack using Windows Server with IIS. Most natural choice if your infrastructure is already Windows-based.

See [File Server Setup](FileServer-Setup.md) for how it fits together and the alternatives.

## Prerequisites

- Windows Server 2019, 2022, or 2025
- Administrator access
- For Option A: A domain managed by Cloudflare
- For Option B: A public IP and a domain you control (any registrar)

## Step 1: Install IIS

Open an elevated PowerShell prompt:

```powershell
Install-WindowsFeature -IncludeManagementTools -Name Web-Server, Web-Static-Content
```

Verify IIS is running:

```powershell
Get-Service W3SVC | Select-Object Name, Status
```

## Step 2: Create the file directory structure

```powershell
$root = "C:\FileServer\server-tools"
New-Item -Path "$root\ISOs" -ItemType Directory -Force
New-Item -Path "$root\VirtualHardDrives" -ItemType Directory -Force
New-Item -Path "$root\Agents" -ItemType Directory -Force
```

Copy your files into the appropriate folders:
- `C:\FileServer\server-tools\ISOs\`: Windows Server installation ISOs
- `C:\FileServer\server-tools\VirtualHardDrives\`: Sysprepped VHDX files
- `C:\FileServer\server-tools\Agents\`: agent installer files

## Step 3: Configure IIS site

Remove the default site and create the file server site:

```powershell
Import-Module IISAdministration

# Remove default site
Remove-IISSite -Name "Default Web Site" -Confirm:$false -ErrorAction SilentlyContinue

# Create new site
New-IISSite -Name "FileServer" -PhysicalPath "C:\FileServer" -BindingInformation "*:80:"
```

### Allow the file types

IIS only hands out files of a type it knows. Create `C:\FileServer\web.config`:

```xml
<?xml version="1.0" encoding="UTF-8"?>
<configuration>
    <system.webServer>
        <staticContent>
            <remove fileExtension=".iso" />
            <mimeMap fileExtension=".iso" mimeType="application/octet-stream" />
            <remove fileExtension=".vhd" />
            <mimeMap fileExtension=".vhd" mimeType="application/octet-stream" />
            <remove fileExtension=".vhdx" />
            <mimeMap fileExtension=".vhdx" mimeType="application/octet-stream" />
        </staticContent>
    </system.webServer>
</configuration>
```

The `<remove>` lines are there because IIS stops with an error when a type is listed twice.

## Step 4: Write the file lists

RackStack can't read the directory listings of IIS. With `"StorageType": "static"` it reads an `index.json` in each folder instead. Save this as `C:\Scripts\Update-FileList.ps1`, outside the folder that IIS serves:

```powershell
# Writes an index.json into each folder, so RackStack knows which files there are
$root = "C:\FileServer\server-tools"
foreach ($folder in "ISOs", "VirtualHardDrives", "Agents") {
    $files = @(Get-ChildItem "$root\$folder" -File | Where-Object Name -ne "index.json" |
        ForEach-Object { @{ name = $_.Name; type = "file"; size = $_.Length } })
    [IO.File]::WriteAllText("$root\$folder\index.json", (ConvertTo-Json -InputObject $files))
}
```

Let it run every 10 minutes, so new files show up by themselves:

```powershell
$run = New-ScheduledTaskAction -Execute "powershell.exe" `
    -Argument "-NoProfile -ExecutionPolicy Bypass -File C:\Scripts\Update-FileList.ps1"
$every = New-ScheduledTaskTrigger -Once -At (Get-Date) -RepetitionInterval (New-TimeSpan -Minutes 10)
Register-ScheduledTask -TaskName "FileServer file list" -User "SYSTEM" -Action $run -Trigger $every
Start-ScheduledTask -TaskName "FileServer file list"
```

Test it on the server: `http://localhost/server-tools/ISOs/index.json` should show the names and sizes of your files.

If you'd rather use nginx, follow [the Windows part of the LAN guide](fileserver-lan.md#option-b-windows-nginx-for-windows). It lists the files by itself.

## Step 5: Firewall rules

If serving on the LAN or directly to the internet:

```powershell
New-NetFirewallRule -DisplayName "FileServer HTTP" -Direction Inbound `
    -Protocol TCP -LocalPort 80 -Action Allow
New-NetFirewallRule -DisplayName "FileServer HTTPS" -Direction Inbound `
    -Protocol TCP -LocalPort 443 -Action Allow
```

## Option A: Cloudflare Tunnel (recommended for internet exposure)

Same tunnel approach as the Debian guide, but using the Windows cloudflared binary.

### Install cloudflared

```powershell
# Download cloudflared for Windows
Invoke-WebRequest -OutFile "$env:TEMP\cloudflared.msi" `
    -Uri "https://github.com/cloudflare/cloudflared/releases/latest/download/cloudflared-windows-amd64.msi"
Start-Process msiexec.exe -ArgumentList "/i", "$env:TEMP\cloudflared.msi", "/quiet" -Wait
```

### Authenticate and create tunnel

```powershell
# Login (opens browser)
cloudflared tunnel login

# Create tunnel
cloudflared tunnel create fileserver
```

### Configure the tunnel

Create `C:\Users\<you>\.cloudflared\config.yml`:

```yaml
tunnel: YOUR-TUNNEL-ID
credentials-file: C:\Users\<you>\.cloudflared\YOUR-TUNNEL-ID.json

ingress:
  - hostname: files.yourdomain.com
    service: http://localhost:80
  - service: http_status:404
```

### Start the tunnel as a service

```powershell
cloudflared service install
Start-Service cloudflared
```

Then set up Cloudflare Access the same way as described in the [Debian guide](fileserver-debian.md#step-8-set-up-cloudflare-access).

## Option B: Direct HTTPS with Let's Encrypt (win-acme)

If you have a public IP and don't want to use Cloudflare Tunnel:

### Install win-acme

```powershell
# Download win-acme
Invoke-WebRequest -OutFile "$env:TEMP\win-acme.zip" `
    -Uri "https://github.com/win-acme/win-acme/releases/download/v2.2.9.1/win-acme.v2.2.9.1.x64.pluggable.zip"
Expand-Archive -Path "$env:TEMP\win-acme.zip" -DestinationPath "C:\win-acme" -Force
```

### Request a certificate

```powershell
# Run win-acme (interactive)
C:\win-acme\wacs.exe

# Follow prompts:
# 1. Create certificate (default settings)
# 2. Manual input: files.yourdomain.com
# 3. IIS binding
# 4. Pick your validation method (HTTP-01 if port 80 is open)
```

win-acme handles automatic renewal via a scheduled task.

### Add HTTPS binding

If win-acme didn't do it automatically:

```powershell
# Import the certificate and bind to IIS
$cert = Get-ChildItem Cert:\LocalMachine\My | Where-Object Subject -like "*files.yourdomain.com*"
New-IISSiteBinding -Name "FileServer" -BindingInformation "*:443:" -Protocol https `
    -CertificateThumbPrint $cert.Thumbprint -CertStoreLocation "Cert:\LocalMachine\My"
```

> **Important:** With direct HTTPS (no Cloudflare), you won't have Cloudflare Access service token auth. You'll need another auth mechanism or restrict access by IP/VPN. For the simplest setup, combine this with [Tailscale](fileserver-tailscale.md).

## Configure rackstack.config.json

```json
{
    "FileServer": {
        "StorageType": "static",
        "BaseURL": "https://files.yourdomain.com/server-tools",
        "ClientId": "your-client-id-here.access",
        "ClientSecret": "your-client-secret-hex-here",
        "ISOsFolder": "ISOs",
        "VHDsFolder": "VirtualHardDrives",
        "AgentFolder": "Agents"
    }
}
```

For Option B without Cloudflare Access, omit `ClientId` and `ClientSecret`:

```json
{
    "FileServer": {
        "StorageType": "static",
        "BaseURL": "https://files.yourdomain.com/server-tools",
        "ISOsFolder": "ISOs",
        "VHDsFolder": "VirtualHardDrives",
        "AgentFolder": "Agents"
    }
}
```

## Verify

```powershell
# With Cloudflare Access
$headers = @{
    "CF-Access-Client-Id" = "your-client-id.access"
    "CF-Access-Client-Secret" = "your-secret"
}
Invoke-RestMethod -Uri "https://files.yourdomain.com/server-tools/ISOs/index.json" -Headers $headers

# Without Cloudflare Access (Option B or LAN)
Invoke-RestMethod -Uri "https://files.yourdomain.com/server-tools/ISOs/index.json"
```

You should see the names and sizes of your ISOs.

## Folder Structure Reference

```
C:\FileServer\server-tools\
    ISOs\
        en-us_windows_server_2019_x64.iso
        en-us_windows_server_2022_x64.iso
        en-us_windows_server_2025_x64.iso
    VirtualHardDrives\
        Server2019-Std-Sysprepped.vhdx
        Server2022-Std-Sysprepped.vhdx
        Server2025-Std-Sysprepped.vhdx
    Agents\
        Agent_org.101-mainoffice.exe
        Agent_org.202-westbranch.exe
    version.json
```

## Monitoring

```powershell
# Check IIS site status
Get-IISSite -Name "FileServer"

# Check cloudflared service (Option A)
Get-Service cloudflared

# View IIS logs
Get-Content "C:\inetpub\logs\LogFiles\W3SVC*\*.log" -Tail 20
```
