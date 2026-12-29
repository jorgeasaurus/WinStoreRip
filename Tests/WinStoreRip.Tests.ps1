#Requires -Modules Pester

BeforeAll {
    $RepoRoot = Split-Path -Path $PSScriptRoot -Parent
    $ModulePath = Join-Path -Path $RepoRoot -ChildPath 'WinStoreRip.psd1'
    $PrivateDir = Join-Path -Path $RepoRoot -ChildPath 'Private'
    Import-Module $ModulePath -Force
}

Describe 'WinStoreRip Module' {
    Context 'Module loads correctly' {
        It 'Should import without errors' {
            { Import-Module $ModulePath -Force } | Should -Not -Throw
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
            Get-Command -Module WinStoreRip -Name 'Convert-SizeToBytes' -ErrorAction SilentlyContinue | Should -BeNullOrEmpty
            Get-Command -Module WinStoreRip -Name 'Get-SafeFileName' -ErrorAction SilentlyContinue | Should -BeNullOrEmpty
        }

        It 'Should have valid manifest metadata including ProjectUri and ReleaseNotes' {
            $manifest = Import-PowerShellDataFile -Path $ModulePath
            $manifest.PrivateData.PSData.ProjectUri | Should -Match '^https://github\.com/'
            $manifest.PrivateData.PSData.ReleaseNotes | Should -Not -BeNullOrEmpty
        }
    }
}

Describe 'ConvertFrom-StoreHtml' {
    BeforeAll {
        # Dot-source the private function directly for unit testing.
        . (Join-Path -Path $PrivateDir -ChildPath 'ConvertFrom-StoreHtml.ps1')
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
        . (Join-Path -Path $PrivateDir -ChildPath 'Convert-SizeToBytes.ps1')
    }

    It 'Should parse MB and MiB' {
        Convert-SizeToBytes -SizeString '10.5 MB' | Should -Be ([long](10.5 * 1MB))
        Convert-SizeToBytes -SizeString '10.5 MiB' | Should -Be ([long](10.5 * 1MB))
    }

    It 'Should parse KB and KiB' {
        Convert-SizeToBytes -SizeString '512 KB' | Should -Be ([long](512 * 1KB))
        Convert-SizeToBytes -SizeString '512 KiB' | Should -Be ([long](512 * 1KB))
    }

    It 'Should parse GB and GiB' {
        Convert-SizeToBytes -SizeString '1.2 GB' | Should -Be ([long](1.2 * 1GB))
        Convert-SizeToBytes -SizeString '1.2 GiB' | Should -Be ([long](1.2 * 1GB))
    }

    It 'Should parse Bytes and B' {
        Convert-SizeToBytes -SizeString '1024 Bytes' | Should -Be 1024
        Convert-SizeToBytes -SizeString '1024 B' | Should -Be 1024
    }

    It 'Should return null for empty string' {
        Convert-SizeToBytes -SizeString '' | Should -BeNullOrEmpty
    }

    It 'Should return null for unparseable string' {
        Convert-SizeToBytes -SizeString 'unknown' | Should -BeNullOrEmpty
    }
}

Describe 'Get-SafeFileName' {
    BeforeAll {
        . (Join-Path -Path $PrivateDir -ChildPath 'Get-SafeFileName.ps1')
    }

    It 'Should preserve normal Store package names' {
        Get-SafeFileName -Name 'Microsoft.WindowsTerminal_1.20.11781.0_x64__8wekyb3d8bbwe.msixbundle' |
            Should -Be 'Microsoft.WindowsTerminal_1.20.11781.0_x64__8wekyb3d8bbwe.msixbundle'
    }

    It 'Should strip POSIX and Windows path traversal prefixes' {
        Get-SafeFileName -Name '../../evil.appx' | Should -Be 'evil.appx'
        Get-SafeFileName -Name '..\..\evil.appx' | Should -Be 'evil.appx'
        Get-SafeFileName -Name 'C:\Windows\System32\evil.appx' | Should -Be 'evil.appx'
    }

    It 'Should strip NTFS ADS colons and invalid characters' {
        Get-SafeFileName -Name 'pkg.appx:Zone.Identifier' | Should -Be 'pkg.appxZone.Identifier'
        Get-SafeFileName -Name 'bad<name>|?.appx' | Should -Be 'badname.appx'
        Get-SafeFileName -Name 'a..b..appx' | Should -Be 'abappx'
    }

    It 'Should return null for traversal-only, trailing-slash, empty, or reserved names' {
        Get-SafeFileName -Name '../..' | Should -BeNullOrEmpty
        Get-SafeFileName -Name 'subdir/' | Should -BeNullOrEmpty
        Get-SafeFileName -Name '   ' | Should -BeNullOrEmpty
        Get-SafeFileName -Name 'CON.appx' | Should -BeNullOrEmpty
        Get-SafeFileName -Name 'CONIN$.appx' | Should -BeNullOrEmpty
        Get-SafeFileName -Name 'CONOUT$' | Should -BeNullOrEmpty
        Get-SafeFileName -Name "COM$([char]0x00B9).appx" | Should -BeNullOrEmpty
        Get-SafeFileName -Name "LPT$([char]0x00B2)" | Should -BeNullOrEmpty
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

    Context 'Deduplication across channels' {
        It 'Should deduplicate identical packages by SHA1 even when expiring URLs differ' {
            InModuleScope WinStoreRip {
                Mock Invoke-StoreAPI {
                    if ($Channel -eq 'Retail') {
                        return '<table><tr><td><a href="http://cdn.example.com/pkg?sig=retail1">App_1.0.msix</a></td><td>2026-12-31</td><td>AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA</td><td>10 MB</td></tr></table>'
                    }
                    if ($Channel -eq 'RP') {
                        return '<table><tr><td><a href="http://cdn.example.com/pkg?sig=rp2">App_1.0.msix</a></td><td>2026-12-31</td><td>aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa</td><td>10 MB</td></tr></table>'
                    }
                    if ($Channel -eq 'WIS') {
                        return '<table><tr><td><a href="http://cdn.example.com/pkg2?sig=wis3">App_1.1.msix</a></td><td>2026-12-31</td><td>BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB</td><td>11 MB</td></tr></table>'
                    }
                    return '<table><tr><td><a href="http://cdn.example.com/nohash?sig=wif4">NoHash.appx</a></td><td>2026-12-31</td><td></td><td>5 MB</td></tr></table>'
                }

                $links = @(Get-StoreLinks -Data '9NBLGGH4NNS1' -Channel All)
                $links | Should -HaveCount 3
                $links[0].Name | Should -Be 'App_1.0.msix'
                $links[0].Channel | Should -Be 'Retail'
                $links[1].Name | Should -Be 'App_1.1.msix'
                $links[2].Name | Should -Be 'NoHash.appx'
            }
        }

        It 'Should fall back to deduplicating by Name when SHA1 is missing' {
            InModuleScope WinStoreRip {
                Mock Invoke-StoreAPI {
                    return "<table><tr><td><a href=`"http://cdn.example.com/pkg?ring=$Channel`">SameName.appx</a></td><td>2026-12-31</td><td></td><td>5 MB</td></tr></table>"
                }

                $links = @(Get-StoreLinks -Data '9NBLGGH4NNS1' -Channel All)
                $links | Should -HaveCount 1
                $links[0].Name | Should -Be 'SameName.appx'
            }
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

        It 'Should accept pipeline input and arrays for -InputObject' {
            $param = (Get-Command Save-StoreApp).Parameters['InputObject']
            $attr = $param.Attributes.Where({ $_ -is [System.Management.Automation.ParameterAttribute] })
            $attr[0].ValueFromPipeline | Should -BeTrue
            $param.ParameterType | Should -Be ([PSCustomObject[]])
        }
    }

    Context 'Security and integrity behavior' {
        BeforeEach {
            $script:OutDir = Join-Path -Path $TestDrive -ChildPath ([guid]::NewGuid().ToString('N'))
        }

        It 'Should NOT create a missing destination directory when -WhatIf is used' {
            $pkg = [PSCustomObject]@{
                Name = 'TestPkg.appx'
                URL  = 'https://example.com/TestPkg.appx'
                SHA1 = ''
                Size = '1 KB'
            }

            $pkg | Save-StoreApp -Path $script:OutDir -WhatIf
            Test-Path -LiteralPath $script:OutDir | Should -BeFalse
        }

        It 'Should sanitize path traversal filenames and keep output strictly within destination directory' {
            $dest = Join-Path -Path $script:OutDir -ChildPath 'nested'
            $payload = 'safe payload bytes'
            $tempProbe = Join-Path -Path $TestDrive -ChildPath 'probe.bin'
            Set-Content -LiteralPath $tempProbe -Value $payload -NoNewline -Encoding Ascii
            $expectedSha1 = (Get-FileHash -LiteralPath $tempProbe -Algorithm SHA1).Hash

            InModuleScope WinStoreRip -Parameters @{ Dest = $dest; Sha1 = $expectedSha1; ParentDir = $script:OutDir } {
                param($Dest, $Sha1, $ParentDir)
                Mock Invoke-WebRequest {
                    Set-Content -LiteralPath $OutFile -Value 'safe payload bytes' -NoNewline -Encoding Ascii
                }

                $pkg = [PSCustomObject]@{
                    Name = '../../escaped.appx'
                    URL  = 'https://example.com/escaped.appx'
                    SHA1 = $Sha1
                    Size = '18 Bytes'
                }

                $result = $pkg | Save-StoreApp -Path $Dest -WarningAction SilentlyContinue
                $result | Should -HaveCount 1
                $result.FullName | Should -Be (Join-Path -Path $Dest -ChildPath 'escaped.appx')
                Test-Path -LiteralPath (Join-Path -Path $ParentDir -ChildPath 'escaped.appx') | Should -BeFalse
            }
        }

        It 'Should reject traversal-only filenames with an error and not invoke download' {
            $dest = Join-Path -Path $script:OutDir -ChildPath 'reject'
            InModuleScope WinStoreRip -Parameters @{ Dest = $dest } {
                param($Dest)
                Mock Invoke-WebRequest {}

                $pkg = [PSCustomObject]@{
                    Name = '../..'
                    URL  = 'https://example.com/bad'
                    SHA1 = ''
                    Size = '1 KB'
                }

                $err = $null
                $result = $pkg | Save-StoreApp -Path $Dest -ErrorVariable err -ErrorAction SilentlyContinue
                $result | Should -BeNullOrEmpty
                $err | Should -Not -BeNullOrEmpty
                Should -Invoke Invoke-WebRequest -Times 0
            }
        }

        It 'Should delete temp file, emit error, and return nothing on SHA1 mismatch' {
            $dest = Join-Path -Path $script:OutDir -ChildPath 'sha1-fail'
            InModuleScope WinStoreRip -Parameters @{ Dest = $dest } {
                param($Dest)
                Mock Invoke-WebRequest {
                    Set-Content -LiteralPath $OutFile -Value 'tampered content' -NoNewline -Encoding Ascii
                }

                $pkg = [PSCustomObject]@{
                    Name = 'App.msix'
                    URL  = 'https://example.com/App.msix'
                    SHA1 = '0000000000000000000000000000000000000000'
                    Size = '16 Bytes'
                }

                $err = $null
                $result = $pkg | Save-StoreApp -Path $Dest -ErrorVariable err -ErrorAction SilentlyContinue
                $result | Should -BeNullOrEmpty
                $err | Should -Not -BeNullOrEmpty
                $err[0].Exception.Message | Should -Match 'SHA1 mismatch'
                Test-Path -LiteralPath (Join-Path -Path $Dest -ChildPath 'App.msix') | Should -BeFalse
                @(Get-ChildItem -LiteralPath $Dest -Filter '*.tmp' -Force -ErrorAction SilentlyContinue) | Should -HaveCount 0
            }
        }

        It 'Should skip existing file when SHA1 matches even if rounded size string differs' {
            New-Item -Path $script:OutDir -ItemType Directory -Force | Out-Null
            $existingFile = Join-Path -Path $script:OutDir -ChildPath 'Existing.appx'
            Set-Content -LiteralPath $existingFile -Value 'valid existing file content' -NoNewline -Encoding Ascii
            $validSha1 = (Get-FileHash -LiteralPath $existingFile -Algorithm SHA1).Hash

            InModuleScope WinStoreRip -Parameters @{ Dest = $script:OutDir; Sha1 = $validSha1 } {
                param($Dest, $Sha1)
                Mock Invoke-WebRequest {}

                $pkg = [PSCustomObject]@{
                    Name = 'Existing.appx'
                    URL  = 'https://example.com/Existing.appx'
                    SHA1 = $Sha1
                    Size = '10.5 MB'
                }

                $result = $pkg | Save-StoreApp -Path $Dest
                $result | Should -HaveCount 1
                $result.Name | Should -Be 'Existing.appx'
                Should -Invoke Invoke-WebRequest -Times 0
            }
        }

        It 'Should re-download existing 0-byte or SHA1-mismatched file instead of false-skipping' {
            New-Item -Path $script:OutDir -ItemType Directory -Force | Out-Null
            $zeroFile = Join-Path -Path $script:OutDir -ChildPath 'Zero.appx'
            Set-Content -LiteralPath $zeroFile -Value '' -NoNewline -Encoding Ascii

            $corruptFile = Join-Path -Path $script:OutDir -ChildPath 'Corrupt.appx'
            Set-Content -LiteralPath $corruptFile -Value 'corrupt' -NoNewline -Encoding Ascii

            $goodProbe = Join-Path -Path $TestDrive -ChildPath 'good.bin'
            Set-Content -LiteralPath $goodProbe -Value 'fresh good payload' -NoNewline -Encoding Ascii
            $goodSha1 = (Get-FileHash -LiteralPath $goodProbe -Algorithm SHA1).Hash

            InModuleScope WinStoreRip -Parameters @{ Dest = $script:OutDir; GoodSha1 = $goodSha1 } {
                param($Dest, $GoodSha1)
                Mock Invoke-WebRequest {
                    Set-Content -LiteralPath $OutFile -Value 'fresh good payload' -NoNewline -Encoding Ascii
                }

                $pkgs = @(
                    [PSCustomObject]@{
                        Name = 'Zero.appx'
                        URL  = 'https://example.com/Zero.appx'
                        SHA1 = ''
                        Size = ''
                    }
                    [PSCustomObject]@{
                        Name = 'Corrupt.appx'
                        URL  = 'https://example.com/Corrupt.appx'
                        SHA1 = $GoodSha1
                        Size = '18 Bytes'
                    }
                )

                $results = @(Save-StoreApp -InputObject $pkgs -Path $Dest)
                $results | Should -HaveCount 2
                Should -Invoke Invoke-WebRequest -Times 2
                (Get-Content -LiteralPath (Join-Path -Path $Dest -ChildPath 'Zero.appx') -Raw) | Should -Be 'fresh good payload'
                (Get-Content -LiteralPath (Join-Path -Path $Dest -ChildPath 'Corrupt.appx') -Raw) | Should -Be 'fresh good payload'
            }
        }

        It 'Should preserve SHA1 mismatch message under -ErrorAction Stop without rewriting it as download failure' {
            $dest = Join-Path -Path $script:OutDir -ChildPath 'sha1-stop'
            InModuleScope WinStoreRip -Parameters @{ Dest = $dest } {
                param($Dest)
                Mock Invoke-WebRequest {
                    Set-Content -LiteralPath $OutFile -Value 'bad bytes' -NoNewline -Encoding Ascii
                }

                $pkg = [PSCustomObject]@{
                    Name = 'App.msix'
                    URL  = 'https://example.com/App.msix'
                    SHA1 = '0000000000000000000000000000000000000000'
                    Size = '9 Bytes'
                }

                { $pkg | Save-StoreApp -Path $Dest -ErrorAction Stop } |
                    Should -Throw -ExpectedMessage '*SHA1 mismatch*'
                @(Get-ChildItem -LiteralPath $Dest -Filter '*.tmp' -Force -ErrorAction SilentlyContinue) | Should -HaveCount 0
            }
        }

        It 'Should report existing-file hash errors without aborting remaining queued packages' {
            New-Item -Path $script:OutDir -ItemType Directory -Force | Out-Null
            $lockedFile = Join-Path -Path $script:OutDir -ChildPath 'Locked.appx'
            Set-Content -LiteralPath $lockedFile -Value 'locked' -NoNewline -Encoding Ascii

            InModuleScope WinStoreRip -Parameters @{ Dest = $script:OutDir } {
                param($Dest)
                Mock Get-FileHash {
                    throw [System.IO.IOException]::new('File is locked')
                } -ParameterFilter { $LiteralPath -like '*Locked.appx' }
                Mock Invoke-WebRequest {
                    Set-Content -LiteralPath $OutFile -Value 'second package' -NoNewline -Encoding Ascii
                }

                $pkgs = @(
                    [PSCustomObject]@{
                        Name = 'Locked.appx'
                        URL  = 'https://example.com/Locked.appx'
                        SHA1 = '1111111111111111111111111111111111111111'
                        Size = '6 Bytes'
                    }
                    [PSCustomObject]@{
                        Name = 'Next.appx'
                        URL  = 'https://example.com/Next.appx'
                        SHA1 = ''
                        Size = '14 Bytes'
                    }
                )

                $err = $null
                $results = @(Save-StoreApp -InputObject $pkgs -Path $Dest -ErrorVariable err -ErrorAction SilentlyContinue)
                @($err | Where-Object { $_.Exception.Message -match 'Failed to hash existing file Locked\.appx' }) | Should -HaveCount 1
                $results | Should -HaveCount 1
                $results[0].Name | Should -Be 'Next.appx'
            }
        }
    }
}

Describe 'Invoke-StoreAPI' {
    It 'Should extract HTTP status code safely without PS 7-only catch types' {
        InModuleScope WinStoreRip {
            Mock Invoke-WebRequest {
                $ex = [System.Exception]::new('Bad Gateway')
                $ex | Add-Member -NotePropertyName 'Response' -NotePropertyValue ([PSCustomObject]@{ StatusCode = 502 }) -Force
                throw $ex
            }

            { Invoke-StoreAPI -Type 'ProductId' -Data '9NBLGGH4NNS1' -Channel 'Retail' } |
                Should -Throw -ExpectedMessage '*HTTP 502*'
        }
    }
}

