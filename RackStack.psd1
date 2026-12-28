@{
    RootModule           = 'RackStack.psm1'
    ModuleVersion        = '1.123.1'
    GUID                 = 'c19b8e71-4a35-4f2b-9d06-8a24f7bc0e91'
    Author               = 'TheAbider'
    CompanyName          = 'TheAbider'
    Copyright            = '(c) TheAbider. All rights reserved.'
    Description          = 'Cmdlets for the RackStack.exe command line, which has 201 CLI actions. The module finds the installed EXE through the Programs and Features registry key, PATH, or the RACKSTACK_EXE environment variable. It does not include the EXE: get that from https://github.com/TheAbider/RackStack/releases'
    PowerShellVersion    = '5.1'
    CompatiblePSEditions = @('Desktop', 'Core')

    FunctionsToExport = @(
        'Get-RackStackExePath'
        'Test-RackStackInstalled'
        'Get-RackStackVersion'
        'Test-RackStackUpdate'
        'Invoke-RackStackAction'
        'Update-RackStack'
        'Invoke-RackStackSelfTest'
        'Export-RackStackLogs'
        'Get-RackStackActionList'
    )
    CmdletsToExport   = @()
    VariablesToExport = @()
    AliasesToExport   = @()

    PrivateData = @{
        PSData = @{
            Tags         = @('RackStack', 'Windows', 'WindowsServer', 'HyperV', 'Sysadmin', 'CLI', 'Automation', 'ServerConfig')
            LicenseUri   = 'https://github.com/TheAbider/RackStack/blob/master/LICENSE'
            ProjectUri   = 'https://github.com/TheAbider/RackStack'
            IconUri      = 'https://cdn.jsdelivr.net/gh/TheAbider/RackStack@master/.github/assets/icon.png'
            ReleaseNotes = 'See https://github.com/TheAbider/RackStack/releases for per-version changelog.'
        }
    }
}
