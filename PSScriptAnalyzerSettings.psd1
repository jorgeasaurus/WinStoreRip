@{
    Severity = @('Error', 'Warning')

    ExcludeRules = @(
        # Join-Path positional params are idiomatic PowerShell
        'PSAvoidUsingPositionalParameters'
        # False positives in Pester tests (BeforeAll vars used in It blocks)
        'PSUseDeclaredVarsMoreThanAssignments'
        # Function names are intentional (Get-StoreLinks, Convert-SizeToBytes)
        'PSUseSingularNouns'
        # Write-Host is appropriate for build script UI and colored status output
        'PSAvoidUsingWriteHost'
        # SHA1 is required for verification against the store API's hashes
        'PSAvoidUsingBrokenHashAlgorithms'
        # BOM not needed; files are UTF-8 without BOM (standard on macOS/Linux)
        'PSUseBOMForUnicodeEncodedFile'
    )
}
