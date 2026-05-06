function Compare-Orphan {
    <#
    .SYNOPSIS
        Diffs a set of referenced URLs against a set of files; returns the files that nothing references.

    .PARAMETER ReferencedUrl
        Already-normalized server-relative URLs (from Get-PageReference).

    .PARAMETER File
        File objects with a ServerRelativeUrl property (or strings).

    .OUTPUTS
        The subset of File whose ServerRelativeUrl is not present in ReferencedUrl.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [string[]]$ReferencedUrl,

        [Parameter(Mandatory, ValueFromPipeline)]
        [AllowNull()]
        $File
    )

    begin {
        $refSet = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
        foreach ($r in $ReferencedUrl) {
            $n = ConvertTo-NormalizedUrl -Url $r
            if ($n) { $null = $refSet.Add($n) }
        }
    }

    process {
        if ($null -eq $File) { return }

        # Accept either a string or an object with ServerRelativeUrl
        $url = if ($File -is [string]) { $File } else { $File.ServerRelativeUrl }
        $normalized = ConvertTo-NormalizedUrl -Url $url

        if (-not $normalized) { return }
        if (-not $refSet.Contains($normalized)) {
            $File
        }
    }
}
