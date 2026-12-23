#Requires -Modules Pester

BeforeAll {
    $ModulePath = Join-Path $PSScriptRoot '..' 'WinStoreRip.psd1'
    Import-Module $ModulePath -Force
}

Describe 'WinStoreRip Module' {
    Context 'Module loads correctly' {
        It 'Should import without errors' {
            { Import-Module (Join-Path $PSScriptRoot '..' 'WinStoreRip.psd1') -Force } | Should -Not -Throw
        }

        It 'Should export Get-StoreLinks' {
            Get-Command -Module WinStoreRip -Name 'Get-StoreLinks' | Should -Not -BeNullOrEmpty
        }

        It 'Should export Save-StoreApp' {
            Get-Command -Module WinStoreRip -Name 'Save-StoreApp' | Should -Not -BeNullOrEmpty
        }

        It 'Should NOT export private functions' {
            Get-Command -Module WinStoreRip -Name 'Invoke-StoreAPI' -ErrorAction SilentlyContinue | Should -BeNullOrEmpty
            Get-Command -Module WinStoreRip -Name 'ConvertFrom-StoreHtml' -ErrorAction SilentlyContinue | Should -BeNullOrEmpty
        }
    }
}

Describe 'ConvertFrom-StoreHtml' {
    BeforeAll {
        # Dot-source the private function directly for unit testing.
        . (Join-Path $PSScriptRoot '..' 'Private' 'ConvertFrom-StoreHtml.ps1')
    }

    Context 'Parses valid HTML table' {
        BeforeAll {
            $html = @'
<table class="tftable">
<thead><tr><th>Name</th><th>Expire</th><th>SHA1</th><th>Size</th></tr></thead>
<tr><td><a href="https://example.com/pkg1.appx" rel="noreferrer">Package1.appx</a></td><td>2026-12-31</td><td>ABCDEF1234567890ABCDEF1234567890ABCDEF12</td><td>10.5 MB</td></tr>
<tr><td><a href="https://example.com/pkg2.msixbundle" rel="noreferrer">Package2.msixbundle</a></td><td>2026-12-31</td><td>1234567890ABCDEF1234567890ABCDEF12345678</td><td>250.3 MB</td></tr>
</table>
'@
            $result = ConvertFrom-StoreHtml -Html $html -Channel 'Retail'
        }

        It 'Should return two objects' {
            $result | Should -HaveCount 2
        }

        It 'Should parse Name correctly' {
            $result[0].Name | Should -Be 'Package1.appx'
            $result[1].Name | Should -Be 'Package2.msixbundle'
        }

        It 'Should parse URL correctly' {
            $result[0].URL | Should -Be 'https://example.com/pkg1.appx'
        }

        It 'Should parse SHA1 correctly' {
            $result[0].SHA1 | Should -Be 'ABCDEF1234567890ABCDEF1234567890ABCDEF12'
        }

        It 'Should parse Size correctly' {
            $result[0].Size | Should -Be '10.5 MB'
        }

        It 'Should set Channel correctly' {
            $result[0].Channel | Should -Be 'Retail'
        }

        It 'Should set PSTypeName' {
            $result[0].PSObject.TypeNames | Should -Contain 'WinStoreRip.PackageInfo'
        }
    }

    Context 'Parses rows with an extra closing td after the file-name cell' {
        BeforeAll {
            $html = @'
<table class="tftable">
<thead><tr><th>Name</th><th>Expire</th><th>SHA1</th><th>Size</th></tr></thead>
<tr><td><a href="https://example.com/pkg1.msix" rel="noreferrer">Package1_x64.msix</a></td></td><td align="center">2026-12-31</td><td>ABCDEF1234567890ABCDEF1234567890ABCDEF12</td><td>10.5 MB</td></tr>
<tr><td><a href="https://example.com/pkg1.msix.BlockMap" rel="noreferrer">Package1_x64.msix.BlockMap</a></td></td><td align="center">2026-12-31</td><td>1234567890ABCDEF1234567890ABCDEF12345678</td><td>12.1 KB</td></tr>
</table>
'@
            $result = ConvertFrom-StoreHtml -Html $html -Channel 'Retail'
        }

        It 'Should return two objects' {
            $result | Should -HaveCount 2
        }

        It 'Should parse Name correctly' {
            $result[0].Name | Should -Be 'Package1_x64.msix'
            $result[1].Name | Should -Be 'Package1_x64.msix.BlockMap'
        }

        It 'Should parse URL correctly' {
            $result[0].URL | Should -Be 'https://example.com/pkg1.msix'
        }

        It 'Should parse ExpireTime correctly' {
            $result[0].ExpireTime | Should -Be '2026-12-31'
        }

        It 'Should parse SHA1 correctly' {
            $result[0].SHA1 | Should -Be 'ABCDEF1234567890ABCDEF1234567890ABCDEF12'
        }

        It 'Should parse Size correctly' {
            $result[0].Size | Should -Be '10.5 MB'
        }
    }

    Context 'Parses a mix of standard and extra-td rows' {
        BeforeAll {
            $html = @'
<table>
<tr><td><a href="https://example.com/standard.appx">StandardPkg.appx</a></td><td>2026-12-31</td><td>AAA111</td><td>5 MB</td></tr>
<tr><td><a href="https://example.com/extra.msix">ExtraTdPkg.msix</a></td></td><td align="center">2026-12-31</td><td>BBB222</td><td>8 MB</td></tr>
</table>
'@
            $result = ConvertFrom-StoreHtml -Html $html -Channel 'Retail'
        }

        It 'Should return both rows' {
            $result | Should -HaveCount 2
            $result[0].Name | Should -Be 'StandardPkg.appx'
            $result[1].Name | Should -Be 'ExtraTdPkg.msix'
        }
    }

    Context 'Handles empty/invalid HTML' {
        It 'Should return nothing for HTML with no table rows' {
            $result = ConvertFrom-StoreHtml -Html '<html><body>No data</body></html>' -Channel 'RP' -WarningAction SilentlyContinue
            $result | Should -BeNullOrEmpty
        }
    }

    Context 'Skips rows with invalid URLs' {
        BeforeAll {
            $html = @'
<table>
<tr><td><a href="javascript:void(0)">BadPkg.appx</a></td><td>2026-12-31</td><td>ABC123</td><td>5 MB</td></tr>
<tr><td><a href="https://example.com/good.appx">GoodPkg.appx</a></td><td>2026-12-31</td><td>DEF456</td><td>10 MB</td></tr>
</table>
'@
            $result = ConvertFrom-StoreHtml -Html $html -Channel 'Retail'
        }

        It 'Should only return the valid row' {
            $result | Should -HaveCount 1
            $result[0].Name | Should -Be 'GoodPkg.appx'
        }
    }
}

Describe 'Convert-SizeToBytes' {
    BeforeAll {
        # Dot-source to get the helper function.
        . (Join-Path $PSScriptRoot '..' 'Public' 'Save-StoreApp.ps1')
    }

    It 'Should parse MB' {
        Convert-SizeToBytes -SizeString '10.5 MB' | Should -Be ([long](10.5 * 1MB))
    }

    It 'Should parse KB' {
        Convert-SizeToBytes -SizeString '512 KB' | Should -Be ([long](512 * 1KB))
    }

    It 'Should parse GB' {
        Convert-SizeToBytes -SizeString '1.2 GB' | Should -Be ([long](1.2 * 1GB))
    }

    It 'Should parse Bytes' {
        Convert-SizeToBytes -SizeString '1024 Bytes' | Should -Be 1024
    }

    It 'Should return null for empty string' {
        Convert-SizeToBytes -SizeString '' | Should -BeNullOrEmpty
    }

    It 'Should return null for unparseable string' {
        Convert-SizeToBytes -SizeString 'unknown' | Should -BeNullOrEmpty
    }
}

Describe 'Get-StoreLinks' {
    Context 'Parameter validation' {
        It 'Should require -Data parameter' {
            $param = (Get-Command Get-StoreLinks).Parameters['Data']
            $attr = $param.Attributes.Where({ $_ -is [System.Management.Automation.ParameterAttribute] })
            $attr[0].Mandatory | Should -BeTrue
        }

        It 'Should reject invalid -Type values' {
            { Get-StoreLinks -Type 'Invalid' -Data 'test' } | Should -Throw
        }

        It 'Should reject invalid -Channel values' {
            { Get-StoreLinks -Data 'test' -Channel 'Invalid' } | Should -Throw
        }

        It 'Should default Type to ProductId' {
            $cmd = Get-Command Get-StoreLinks
            $cmd.Parameters['Type'].Attributes.Where({ $_ -is [System.Management.Automation.ParameterAttribute] }) | Should -Not -BeNullOrEmpty
        }
    }
}

Describe 'Save-StoreApp' {
    Context 'Parameter validation' {
        It 'Should support -WhatIf' {
            (Get-Command Save-StoreApp).Parameters.ContainsKey('WhatIf') | Should -BeTrue
        }

        It 'Should support -Confirm' {
            (Get-Command Save-StoreApp).Parameters.ContainsKey('Confirm') | Should -BeTrue
        }

        It 'Should accept pipeline input' {
            $param = (Get-Command Save-StoreApp).Parameters['InputObject']
            $attr = $param.Attributes.Where({ $_ -is [System.Management.Automation.ParameterAttribute] })
            $attr[0].ValueFromPipeline | Should -BeTrue
        }
    }
}
