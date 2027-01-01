# File Server Setup Guide

RackStack downloads ISOs, VHDs, and agent installers from a file server over HTTP(S). This page says what the file server needs, and helps you choose the setup that fits.

## How it works

RackStack asks the file server which files are in a folder, shows you the list, and downloads the ones you pick.

It expects:
- A web server that serves static files and says which ones there are: nginx with `autoindex on`, or any other server with an `index.json` in each folder
- Files organized in a consistent folder structure
- Optional authentication via Cloudflare Access service tokens (`CF-Access-Client-Id` / `CF-Access-Client-Secret` headers)

## Folder Structure

All setups use the same layout. The `BaseURL` in `rackstack.config.json` points to the root (e.g., `server-tools/`).

**Linux:**
```
/srv/files/server-tools/
    ISOs/
        en-us_windows_server_2019_x64.iso
        en-us_windows_server_2022_x64.iso
        en-us_windows_server_2025_x64.iso
    VirtualHardDrives/
        Server2019-Std-Sysprepped.vhdx
        Server2022-Std-Sysprepped.vhdx
        Server2025-Std-Sysprepped.vhdx
    Agents/
        Agent_org.101-mainoffice.exe
        Agent_org.202-westbranch.exe
    version.json
```

**Windows:**
```
C:\FileServer\server-tools\
    ISOs\
    VirtualHardDrives\
    Agents\
    version.json
```

## Requirements

| Requirement | Details |
|---|---|
| Web server | nginx, or any other one with an `index.json` in each folder |
| Directory listing format | The normal HTML listing of nginx (`autoindex on`, without `autoindex_format json`), or `index.json` with `"StorageType": "static"` |
| Protocol | HTTP inside your own network. HTTPS from the internet, and always if you set a `ClientSecret`: over HTTP, others on the way can read it |
| Authentication (optional) | Cloudflare Access service tokens, or none for LAN/VPN setups |
| Storage | Enough disk for your ISOs and VHDs (~5-20 GB typical) |

## Which Setup Should I Choose?

- [Debian + Cloudflare Tunnel](fileserver-debian.md): Production, multi-site orgs. Complexity: medium. On the internet: yes (via tunnel). Sign-in: Cloudflare Access
- [Windows Server + IIS](fileserver-windows.md): Windows-only shops. Complexity: medium. On the internet: optional. Sign-in: Cloudflare Access; without Cloudflare you need your own
- [Rocky/Alma/RHEL](fileserver-rhel.md): Enterprise Linux environments. Complexity: medium. On the internet: yes (via tunnel). Sign-in: Cloudflare Access
- [Docker Compose](fileserver-docker.md): Quick deploy, any OS. Complexity: low. On the internet: yes (via tunnel). Sign-in: Cloudflare Access
- [LAN-Only](fileserver-lan.md): Single-site, air-gapped. Complexity: low. On the internet: no. Sign-in: none, everybody on the LAN can read
- [Tailscale / WireGuard](fileserver-tailscale.md): Multi-site without Cloudflare. Complexity: low. On the internet: no (mesh VPN). Sign-in: your VPN account
- [Cloud Storage](fileserver-cloud.md): Azure/AWS native orgs. Complexity: high. On the internet: yes. Sign-in: SAS tokens / presigned URLs

**Quick recommendations:**
- **Single office, no remote sites**: [LAN-Only](fileserver-lan.md) is simplest.
- **Multiple sites, already use Cloudflare**: [Debian + Cloudflare Tunnel](fileserver-debian.md) is the reference setup.
- **Multiple sites, no Cloudflare**: [Tailscale](fileserver-tailscale.md) gets you encrypted mesh with zero firewall config.
- **Want it running in 5 minutes**: [Docker Compose](fileserver-docker.md) on any machine with Docker.
- **Windows-only environment**: [Windows Server + IIS](fileserver-windows.md).
- **Enterprise Linux policy**: [Rocky/Alma/RHEL](fileserver-rhel.md).
- **Already in Azure/AWS**: [Cloud Storage](fileserver-cloud.md) (Azure Blob native, S3 via CloudFront + index.json).

## rackstack.config.json Reference

All setups end with the same `rackstack.config.json` configuration:

```json
{
    "FileServer": {
        "StorageType": "nginx",
        "BaseURL": "https://files.yourdomain.com/server-tools",
        "ClientId": "your-client-id-here.access",
        "ClientSecret": "your-client-secret-hex-here",
        "ISOsFolder": "ISOs",
        "VHDsFolder": "VirtualHardDrives",
        "AgentFolder": "Agents"
    }
}
```

- `StorageType`: `nginx` (default, reads nginx's HTML listing), `azure` (Azure Blob Storage), `static` (reads an `index.json` in each folder; for IIS, S3 with CloudFront, and any other web server)
- `BaseURL`: Full URL to the `server-tools` directory (for nginx/static types; not used for azure)
- `ClientId` / `ClientSecret`: Cloudflare Access service token credentials (omit for LAN/Tailscale/azure setups)
- For Azure: set `AzureAccount`, `AzureContainer`, `AzureSasToken` instead of BaseURL
- Folder names must match the actual directories on the file server

## Maintenance

### Adding new files

Drop files into the appropriate directory. The tool caches file listings for 10 minutes (`$script:CacheTTLMinutes`), so new files appear after the cache expires.

### Rotating service tokens

1. Create a new token in Cloudflare Zero Trust
2. Update `rackstack.config.json` with the new `ClientId` / `ClientSecret`
3. Delete the old token

## Setup Guides

- [Debian + nginx + Cloudflare Tunnel](fileserver-debian.md): Reference setup
- [Windows Server + IIS](fileserver-windows.md)
- [Rocky Linux / AlmaLinux / RHEL](fileserver-rhel.md)
- [Docker Compose](fileserver-docker.md)
- [LAN-Only (no internet)](fileserver-lan.md)
- [Tailscale / WireGuard Mesh](fileserver-tailscale.md)
- [Cloud Object Storage (Azure/AWS)](fileserver-cloud.md)
