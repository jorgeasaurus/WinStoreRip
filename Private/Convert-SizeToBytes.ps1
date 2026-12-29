function Convert-SizeToBytes {
    <#
    .SYNOPSIS
        Converts a human-readable size string to bytes.
    .PARAMETER SizeString
        A size string such as '10.5 MB', '512 KB', '1.2 GiB', or '1024 Bytes'.
    #>
    [CmdletBinding()]
    [OutputType([long])]
    param(
        [Parameter()]
        [string]$SizeString
    )

    if ([string]::IsNullOrWhiteSpace($SizeString)) { return $null }

    if ($SizeString.Trim() -match '^([\d,.]+)\s*(Bytes?|B|Ki?B|Mi?B|Gi?B|Ti?B)?$') {
        $num = [double]($Matches[1] -replace ',', '')
        $unit = if ($Matches[2]) { $Matches[2].ToUpperInvariant() } else { 'BYTES' }
        switch -Wildcard ($unit) {
            'BYTE*' { return [long]$num }
            'B' { return [long]$num }
            'K*B' { return [long]($num * 1KB) }
            'M*B' { return [long]($num * 1MB) }
            'G*B' { return [long]($num * 1GB) }
            'T*B' { return [long]($num * 1TB) }
        }
    }

    return $null
}
