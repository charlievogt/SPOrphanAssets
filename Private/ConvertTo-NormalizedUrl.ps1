function ConvertTo-NormalizedUrl {
    <#
    .SYNOPSIS
        Normalizes an asset URL for set-comparison: server-relative, URL-decoded, lowercased, no trailing slash.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory, ValueFromPipeline)]
        [AllowNull()]
        [AllowEmptyString()]
        [string]$Url
    )

    process {
        if ([string]::IsNullOrWhiteSpace($Url)) { return $null }

        $u = $Url.Trim()

        # Strip absolute host -> server-relative path
        if ($u -match '^https?://[^/]+(/.*)$') {
            $u = $Matches[1]
        }

        # URL-decode (handles %20, %2F, etc.)
        $u = [System.Net.WebUtility]::UrlDecode($u)

        # Drop query/fragment - asset references with ?web=1 etc. should still match the file
        $u = ($u -split '[?#]')[0]

        # Collapse duplicate slashes (defensive)
        $u = $u -replace '/+', '/'

        # Lowercase for case-insensitive set comparison (SP URLs are case-insensitive)
        $u = $u.ToLowerInvariant().TrimEnd('/')

        return $u
    }
}
