@{
    RootModule        = 'WinStoreRip.psm1'
    ModuleVersion     = '0.1.1'
    GUID              = 'f7a3c8e1-4b2d-4f6a-9e8c-1d3b5a7f9e2c'
    Author            = 'Jorge Aguilar'
    CompanyName       = 'Jorge Aguilar'
    Copyright         = '(c) 2026. All rights reserved.'
    Description       = 'Query and download Windows Store app packages via the store.rg-adguard.net API.'

    PowerShellVersion = '5.1'

    FunctionsToExport = @(
        'Get-StoreLinks'
        'Save-StoreApp'
    )
    CmdletsToExport   = @()
    VariablesToExport = @()
    AliasesToExport   = @()

    PrivateData       = @{
        PSData = @{
            Tags         = @('WindowsStore', 'MSIX', 'APPX', 'Download')
            ProjectUri   = 'https://github.com/jorgeasaurus/WinStoreRip'
            ReleaseNotes = 'Hardened Save-StoreApp filename sanitization, atomic downloads with SHA1 verification, PowerShell 5.1 compatibility, and deduplication by SHA1/Name.'
        }
    }
}
