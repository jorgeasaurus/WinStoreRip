function Save-StoreApp {
    <#
    .SYNOPSIS
        Downloads Windows Store packages to disk.
    .DESCRIPTION
        Accepts package metadata from Get-StoreLinks (via pipeline or parameter) and
        downloads each file atomically via a temporary file. Validates SHA1 after
        download (deleting unverified files on mismatch) and skips files that already
        exist with matching SHA1.

        Supports -WhatIf and -Confirm via ShouldProcess.
    .PARAMETER InputObject
        One or more package objects from Get-StoreLinks. Accepts pipeline input.
    .PARAMETER Path
        The output directory. Defaults to the current directory. Created when downloading if it does not exist.
    .PARAMETER Filter
        A wildcard pattern to filter which packages to download by filename.
        For example, '*.appx', '*.msixbundle', '*x64*'.
    .OUTPUTS
        System.IO.FileInfo for each successfully downloaded file.
    .EXAMPLE
        Get-StoreLinks -Data '9NBLGGH4NNS1' | Save-StoreApp -Path ./downloads
        Downloads all Retail-channel packages for the given product ID.
    .EXAMPLE
        Get-StoreLinks -Data '9NBLGGH4NNS1' -Channel All | Save-StoreApp -Filter '*.msixbundle' -Path C:\Packages
        Downloads only .msixbundle files from all channels.
    .EXAMPLE
        Get-StoreLinks -Data '9NBLGGH4NNS1' | Save-StoreApp -WhatIf
        Shows what would be downloaded without actually downloading.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    [OutputType([System.IO.FileInfo])]
    param(
        [Parameter(Mandatory, ValueFromPipeline)]
        [PSCustomObject[]]$InputObject,

        [Parameter()]
        [string]$Path = '.',

        [Parameter()]
        [string]$Filter
    )

    begin {
        $resolvedPath = $PSCmdlet.GetUnresolvedProviderPathFromPSPath($Path)
        $baseDir = [System.IO.Path]::GetFullPath($resolvedPath)
        if (-not $baseDir.EndsWith([System.IO.Path]::DirectorySeparatorChar.ToString())) {
            $baseDir += [System.IO.Path]::DirectorySeparatorChar
        }

        $queue = [System.Collections.Generic.List[PSCustomObject]]::new()
    }

    process {
        foreach ($item in $InputObject) {
            if ($null -eq $item) { continue }
            if ($Filter -and ($item.Name -notlike $Filter)) {
                Write-Verbose "Skipping (filter mismatch): $($item.Name)"
                continue
            }
            $queue.Add($item)
        }
    }

    end {
        $total = $queue.Count
        if ($total -eq 0) {
            Write-Verbose 'No packages matched the filter.'
            return
        }

        for ($i = 0; $i -lt $total; $i++) {
            $pkg = $queue[$i]
            $fileName = Get-SafeFileName -Name ([string]$pkg.Name)
            if ([string]::IsNullOrWhiteSpace($fileName)) {
                Write-Error "Invalid or unsafe package filename: '$($pkg.Name)'"
                continue
            }

            if ($fileName -ne $pkg.Name) {
                Write-Warning "Sanitized unsafe package filename '$($pkg.Name)' to '$fileName'."
            }

            $outFile = Join-Path -Path $resolvedPath -ChildPath $fileName
            $fullOutFile = [System.IO.Path]::GetFullPath($outFile)
            if (-not $fullOutFile.StartsWith($baseDir, [System.StringComparison]::OrdinalIgnoreCase)) {
                Write-Error "Refusing to write package '$($pkg.Name)' outside destination directory '$resolvedPath'."
                continue
            }

            Write-Progress -Activity 'Downloading Store packages' `
                -Status "$fileName ($($i + 1) of $total)" `
                -PercentComplete ([math]::Floor(($i / $total) * 100))

            $expectedSha1 = $null
            if ($pkg.PSObject.Properties['SHA1'] -and -not [string]::IsNullOrWhiteSpace([string]$pkg.SHA1)) {
                $trimmedSha1 = ([string]$pkg.SHA1).Trim()
                if ($trimmedSha1 -match '^[0-9a-fA-F]{40}$') {
                    $expectedSha1 = $trimmedSha1.ToUpperInvariant()
                }
            }

            # Skip if file already exists and passes integrity verification.
            if (Test-Path -LiteralPath $fullOutFile -PathType Leaf) {
                $existing = Get-Item -LiteralPath $fullOutFile
                if ($null -ne $expectedSha1) {
                    $existingHash = $null
                    try {
                        $existingHash = (Get-FileHash -LiteralPath $fullOutFile -Algorithm SHA1 -ErrorAction Stop).Hash.ToUpperInvariant()
                    } catch {
                        Write-Error "Failed to hash existing file ${fileName}: $_"
                        continue
                    }
                    if ($existingHash -eq $expectedSha1) {
                        Write-Verbose "Skipping (exists, SHA1 matches): $fileName"
                        Write-Output $existing
                        continue
                    }
                    Write-Verbose "File exists but SHA1 mismatch (expected $expectedSha1, got $existingHash). Re-downloading."
                } else {
                    $sizeStr = if ($pkg.PSObject.Properties['Size']) { [string]$pkg.Size } else { '' }
                    $expectedBytes = Convert-SizeToBytes -SizeString $sizeStr
                    if ($existing.Length -gt 0 -and $null -ne $expectedBytes -and $existing.Length -eq $expectedBytes) {
                        Write-Verbose "Skipping (exists, size matches): $fileName"
                        Write-Output $existing
                        continue
                    }
                    Write-Verbose "File exists without matching SHA1 or verified size (length $($existing.Length)). Re-downloading."
                }
            }

            if (-not $PSCmdlet.ShouldProcess($fileName, 'Download')) {
                continue
            }

            if (-not (Test-Path -LiteralPath $resolvedPath -PathType Container)) {
                Write-Verbose "Creating output directory: $resolvedPath"
                $null = New-Item -Path $resolvedPath -ItemType Directory -Force -ErrorAction Stop
            }

            $tempFile = Join-Path -Path $resolvedPath -ChildPath (".{0}.{1}.tmp" -f $fileName, [System.Guid]::NewGuid().ToString('N'))
            Write-Verbose "Downloading: $fileName -> $fullOutFile"

            $verified = $false
            $downloadError = $null
            $sha1Error = $null
            try {
                $dlParams = @{
                    Uri             = $pkg.URL
                    OutFile         = $tempFile
                    UseBasicParsing = $true
                    ErrorAction     = 'Stop'
                }
                Invoke-WebRequest @dlParams

                if ($null -ne $expectedSha1) {
                    Write-Verbose "Validating SHA1 for $fileName..."
                    $actualHash = (Get-FileHash -LiteralPath $tempFile -Algorithm SHA1 -ErrorAction Stop).Hash.ToUpperInvariant()
                    if ($actualHash -ne $expectedSha1) {
                        $sha1Error = "SHA1 mismatch for ${fileName}: expected $expectedSha1, got $actualHash"
                    } else {
                        Write-Verbose "SHA1 validated: $actualHash"
                    }
                }

                if ($null -eq $sha1Error) {
                    Move-Item -LiteralPath $tempFile -Destination $fullOutFile -Force -ErrorAction Stop
                    $verified = $true
                }
            } catch {
                $downloadError = "Failed to download ${fileName}: $_"
            } finally {
                if (-not $verified -and (Test-Path -LiteralPath $tempFile -PathType Leaf)) {
                    Remove-Item -LiteralPath $tempFile -Force -ErrorAction SilentlyContinue
                }
            }

            if ($null -ne $sha1Error) {
                Write-Error $sha1Error
                continue
            }
            if ($null -ne $downloadError) {
                Write-Error $downloadError
                continue
            }

            Write-Output (Get-Item -LiteralPath $fullOutFile)
        }

        Write-Progress -Activity 'Downloading Store packages' -Completed
    }
}
