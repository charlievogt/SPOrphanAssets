function Get-PageReference {
    <#
    .SYNOPSIS
        Extracts normalized SiteAssets/SitePages references from page field content.

    .DESCRIPTION
        Accepts strings (CanvasContent1, LayoutWebpartsContent, BannerImageUrl) and returns
        the set of server-relative URLs referenced inside them that point at SiteAssets/SitePages.

        The function does not parse the JSON/HTML structurally. Instead it unescapes JSON/Unicode,
        URL-decodes, and regex-matches anything that looks like a SitePages asset URL. This catches
        references in any web part shape (built-in image web parts, text web part HTML, SPFx custom
        properties) without coupling to a specific schema.

        Designed to be unit-testable without a live SharePoint connection - input is plain strings.
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [Parameter(ValueFromPipeline)]
        [AllowNull()]
        [AllowEmptyString()]
        [string[]]$InputString
    )

    begin {
        $found = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
        # Match optional absolute prefix, then any path that ends in /SiteAssets/SitePages/<rest>.
        # Stops at JSON/HTML delimiters: quotes, whitespace, angle brackets, backslashes, parens.
        $pattern = '(?i)(?:https?://[^/\s"''<>]+)?(?:/[^\s"''<>\\)]*)?/SiteAssets/SitePages/[^\s"''<>\\)]+'
    }

    process {
        foreach ($s in $InputString) {
            if ([string]::IsNullOrWhiteSpace($s)) { continue }

            # Unescape JSON-encoded characters that hide URLs from a naive regex:
            #   \/      -> /
            #   \\      -> \
            #   /  -> /  (case-insensitive)
            #   &  -> &
            $unescaped = $s
            $unescaped = $unescaped -replace '\\u002[fF]', '/'
            $unescaped = $unescaped -replace '\\u0026', '&'
            $unescaped = $unescaped -replace '\\/', '/'
            $unescaped = $unescaped -replace '\\\\', '\'

            $regexMatches = [regex]::Matches($unescaped, $pattern)
            foreach ($m in $regexMatches) {
                $normalized = ConvertTo-NormalizedUrl -Url $m.Value
                if ($normalized -and ($normalized -match '/siteassets/sitepages/')) {
                    $null = $found.Add($normalized)
                }
            }
        }
    }

    end {
        # Deterministic order helps test assertions and audit-log diffs
        $found | Sort-Object
    }
}
