function Get-SafeFileName {
    <#
    .SYNOPSIS
        Sanitizes an untrusted filename so it cannot escape a destination directory.
    .DESCRIPTION
        Strips path separators, parent-directory traversal segments (..), NTFS ADS
        colons, control characters, and OS-invalid filename characters. Returns $null
        if the resulting name is empty or a reserved Windows device name.
    .PARAMETER Name
        The untrusted filename string (for example, scraped from remote HTML).
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter()]
        [AllowNull()]
        [AllowEmptyString()]
        [string]$Name
    )

    if ([string]::IsNullOrWhiteSpace($Name)) {
        return $null
    }

    # Remove ASCII control characters first.
    $clean = [regex]::Replace($Name.Trim(), '[\x00-\x1F\x7F]', '')
    if ([string]::IsNullOrWhiteSpace($clean)) {
        return $null
    }

    # Reject trailing path separators (directory-like values with no filename).
    if ($clean -match '[\\/]$') {
        return $null
    }

    # Take only the leaf segment across both POSIX and Windows path separators.
    $segments = $clean -split '[\\/]'
    $leaf = $segments[$segments.Length - 1]

    # Strip Windows/POSIX invalid filename characters, including NTFS ADS colons.
    $invalidChars = [System.Collections.Generic.HashSet[char]]::new()
    foreach ($c in [System.IO.Path]::GetInvalidFileNameChars()) {
        $null = $invalidChars.Add($c)
    }
    foreach ($c in [char[]]@('/', '\', ':', '*', '?', '"', '<', '>', '|')) {
        $null = $invalidChars.Add($c)
    }

    $sb = [System.Text.StringBuilder]::new($leaf.Length)
    foreach ($ch in $leaf.ToCharArray()) {
        if (-not $invalidChars.Contains($ch)) {
            $null = $sb.Append($ch)
        }
    }
    $sanitized = $sb.ToString()

    # Strip any remaining '..' traversal sequences iteratively.
    while ($sanitized.Contains('..')) {
        $sanitized = $sanitized.Replace('..', '')
    }

    # Trim leading/trailing whitespace and dots (Windows strips trailing dots/spaces).
    $sanitized = $sanitized.Trim(' .')

    if ([string]::IsNullOrWhiteSpace($sanitized)) {
        return $null
    }

    # Reject reserved Windows device names (CON, CONIN$, CONOUT$, PRN, AUX, NUL, COM0-9/¹²³, LPT0-9/¹²³).
    if ($sanitized -match '^(?i)(CON|CONIN\$|CONOUT\$|PRN|AUX|NUL|(?:COM|LPT)[0-9\u00B9\u00B2\u00B3])\s*(\.|$)') {
        return $null
    }

    return $sanitized
}
