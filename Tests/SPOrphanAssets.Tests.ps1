#Requires -Modules @{ ModuleName='Pester'; ModuleVersion='5.0' }

BeforeAll {
    # Dot-source the Private functions directly so these unit tests don't depend on
    # PnP.PowerShell (which would be required by the .psd1 manifest). The parsing
    # logic is intentionally pure-function and only needs strings.
    $root = Split-Path $PSScriptRoot -Parent
    Get-ChildItem -Path (Join-Path $root 'Private') -Filter '*.ps1' | ForEach-Object {
        . $_.FullName
    }
}

Describe 'ConvertTo-NormalizedUrl' {
    It 'returns null for null/empty/whitespace' {
        ConvertTo-NormalizedUrl -Url $null   | Should -BeNullOrEmpty
        ConvertTo-NormalizedUrl -Url ''      | Should -BeNullOrEmpty
        ConvertTo-NormalizedUrl -Url '   '   | Should -BeNullOrEmpty
    }

    It 'strips absolute host prefix' {
        ConvertTo-NormalizedUrl -Url 'https://contoso.sharepoint.com/sites/foo/SiteAssets/SitePages/p/i.png' |
            Should -Be '/sites/foo/siteassets/sitepages/p/i.png'
    }

    It 'URL-decodes %20 and %2F' {
        ConvertTo-NormalizedUrl -Url '/sites/foo/SiteAssets/SitePages/Page%20Name/img%2Eextra.png' |
            Should -Be '/sites/foo/siteassets/sitepages/page name/img.extra.png'
    }

    It 'lowercases and trims trailing slash' {
        ConvertTo-NormalizedUrl -Url '/Sites/Foo/SITEASSETS/SitePages/PAGE/' |
            Should -Be '/sites/foo/siteassets/sitepages/page'
    }

    It 'drops query string and fragment' {
        ConvertTo-NormalizedUrl -Url '/sites/foo/SiteAssets/SitePages/p/img.png?web=1&v=2#anchor' |
            Should -Be '/sites/foo/siteassets/sitepages/p/img.png'
    }

    It 'collapses duplicate slashes' {
        ConvertTo-NormalizedUrl -Url '/sites//foo///SiteAssets/SitePages/p/i.png' |
            Should -Be '/sites/foo/siteassets/sitepages/p/i.png'
    }
}

Describe 'Get-PageReference' {
    It 'returns nothing for empty input' {
        @(Get-PageReference -InputString $null).Count  | Should -Be 0
        @(Get-PageReference -InputString '').Count     | Should -Be 0
        @(Get-PageReference -InputString '   ').Count  | Should -Be 0
    }

    It 'extracts a server-relative SitePages reference' {
        $html = '<img src="/sites/foo/SiteAssets/SitePages/MyPage/diagram.png" />'
        Get-PageReference -InputString $html |
            Should -Be '/sites/foo/siteassets/sitepages/mypage/diagram.png'
    }

    It 'extracts an absolute SitePages reference' {
        $html = '<img src="https://contoso.sharepoint.com/sites/foo/SiteAssets/SitePages/MyPage/diagram.png" />'
        Get-PageReference -InputString $html |
            Should -Be '/sites/foo/siteassets/sitepages/mypage/diagram.png'
    }

    It 'extracts JSON-escaped (\/) URLs from CanvasContent1' {
        $canvas = '{"imageSources":{"image":"\/sites\/foo\/SiteAssets\/SitePages\/Renamed\/photo.jpg"}}'
        Get-PageReference -InputString $canvas |
            Should -Be '/sites/foo/siteassets/sitepages/renamed/photo.jpg'
    }

    It 'extracts unicode-escaped (/) URLs' {
        $canvas = '{"src":"/sites/foo/SiteAssets/SitePages/A/b.png"}'
        Get-PageReference -InputString $canvas |
            Should -Be '/sites/foo/siteassets/sitepages/a/b.png'
    }

    It 'handles URL-encoded folder names with spaces' {
        $html = '<img src="/sites/foo/SiteAssets/SitePages/Some%20Page%20Name/photo.jpg">'
        Get-PageReference -InputString $html |
            Should -Be '/sites/foo/siteassets/sitepages/some page name/photo.jpg'
    }

    It 'deduplicates identical references' {
        $html = @'
<img src="/sites/foo/SiteAssets/SitePages/p/i.png">
<a href="/sites/foo/SiteAssets/SitePages/p/i.png">link</a>
'@
        @(Get-PageReference -InputString $html).Count | Should -Be 1
    }

    It 'returns multiple distinct references' {
        $html = @'
<img src="/sites/foo/SiteAssets/SitePages/p1/a.png">
<img src="/sites/foo/SiteAssets/SitePages/p2/b.jpg">
<img src="/sites/foo/SiteAssets/SitePages/p3/c.gif">
'@
        @(Get-PageReference -InputString $html).Count | Should -Be 3
    }

    It 'ignores SiteAssets references outside SitePages folder' {
        $html = '<img src="/sites/foo/SiteAssets/SiteIcons/logo.png">'
        @(Get-PageReference -InputString $html).Count | Should -Be 0
    }

    It 'ignores references in unrelated libraries' {
        $html = '<img src="/sites/foo/Documents/photo.jpg">'
        @(Get-PageReference -InputString $html).Count | Should -Be 0
    }

    It 'extracts cross-folder references (page A references asset in folder B)' {
        # This is the cross-reference edge case: page A's CanvasContent1 points at a file
        # in page B's asset folder. That file is referenced and must NOT be flagged orphan.
        $html = '<img src="/sites/foo/SiteAssets/SitePages/PageB/shared.png">'
        Get-PageReference -InputString $html |
            Should -Be '/sites/foo/siteassets/sitepages/pageb/shared.png'
    }

    It 'extracts banner image URL from BannerImageUrl field' {
        $banner = 'https://contoso.sharepoint.com/sites/foo/SiteAssets/SitePages/MyPage/banner.jpg'
        Get-PageReference -InputString $banner |
            Should -Be '/sites/foo/siteassets/sitepages/mypage/banner.jpg'
    }

    It 'handles a realistic CanvasContent1 with multiple web parts' {
        $canvas = @'
[{"controlType":3,"webPartData":{"properties":{"imageSourceType":2,"file":{"siteRelativeUrl":"/SiteAssets/SitePages/Renamed-At-Some-Point/before-rename.png"}},"serverProcessedContent":{"imageSources":{"imageSource":"\/sites\/foo\/SiteAssets\/SitePages\/Renamed-At-Some-Point\/before-rename.png"}}}},{"controlType":4,"innerHTML":"<p>See <img src=\"\/sites\/foo\/SiteAssets\/SitePages\/AnotherPage\/inline.gif\"\/></p>"}]
'@
        $refs = @(Get-PageReference -InputString $canvas)
        $refs | Should -Contain '/sites/foo/siteassets/sitepages/renamed-at-some-point/before-rename.png'
        $refs | Should -Contain '/sites/foo/siteassets/sitepages/anotherpage/inline.gif'
    }

    It 'pipeline-friendly: accepts an array of strings' {
        $strings = @(
            '<img src="/sites/foo/SiteAssets/SitePages/p1/a.png">',
            $null,
            '<img src="/sites/foo/SiteAssets/SitePages/p2/b.png">'
        )
        @($strings | Get-PageReference).Count | Should -Be 2
    }
}

Describe 'Compare-Orphan' {
    It 'returns nothing when every file is referenced' {
        $refs  = @('/sites/foo/SiteAssets/SitePages/p/a.png','/sites/foo/SiteAssets/SitePages/p/b.png')
        $files = @(
            [PSCustomObject]@{ ServerRelativeUrl = '/sites/foo/SiteAssets/SitePages/p/a.png' }
            [PSCustomObject]@{ ServerRelativeUrl = '/sites/foo/SiteAssets/SitePages/p/b.png' }
        )
        @($files | Compare-Orphan -ReferencedUrl $refs).Count | Should -Be 0
    }

    It 'returns files not in the referenced set' {
        $refs  = @('/sites/foo/SiteAssets/SitePages/p/a.png')
        $files = @(
            [PSCustomObject]@{ ServerRelativeUrl = '/sites/foo/SiteAssets/SitePages/p/a.png' }
            [PSCustomObject]@{ ServerRelativeUrl = '/sites/foo/SiteAssets/SitePages/p/orphan.png' }
        )
        $orphans = @($files | Compare-Orphan -ReferencedUrl $refs)
        $orphans.Count | Should -Be 1
        $orphans[0].ServerRelativeUrl | Should -Be '/sites/foo/SiteAssets/SitePages/p/orphan.png'
    }

    It 'matches case-insensitively' {
        $refs  = @('/sites/FOO/SiteAssets/SitePages/P/A.PNG')
        $files = @([PSCustomObject]@{ ServerRelativeUrl = '/sites/foo/siteassets/sitepages/p/a.png' })
        @($files | Compare-Orphan -ReferencedUrl $refs).Count | Should -Be 0
    }

    It 'matches even when referrer is URL-encoded but file URL is decoded' {
        # Reference has %20 (page references it that way), file has space (server returns it that way).
        # Normalization makes them equal, so this should NOT be flagged orphan.
        $refs  = @('/sites/foo/SiteAssets/SitePages/Page%20Name/i.png')
        $files = @([PSCustomObject]@{ ServerRelativeUrl = '/sites/foo/SiteAssets/SitePages/Page Name/i.png' })
        @($files | Compare-Orphan -ReferencedUrl $refs).Count | Should -Be 0
    }

    It 'flags every file when there are no referenced URLs' {
        $files = @(
            [PSCustomObject]@{ ServerRelativeUrl = '/x/y/a.png' }
            [PSCustomObject]@{ ServerRelativeUrl = '/x/y/b.png' }
        )
        @($files | Compare-Orphan -ReferencedUrl @()).Count | Should -Be 2
    }
}

Describe 'Integration: end-to-end parsing diff (no SP connection)' {
    It 'matches the expected orphan set across realistic page content + file inventory' {
        # Three pages worth of CanvasContent1.
        # - Page A is a normal page with an image in its own folder
        # - Page B was RENAMED ("OldName" -> "NewName") so its CanvasContent1 still references the OldName folder
        # - Page C is a custom-template page; its folder is a GUID
        $pageA = '<img src="/sites/foo/SiteAssets/SitePages/PageA/normal.png">'
        $pageB = '<img src="/sites/foo/SiteAssets/SitePages/OldName/preserved.jpg">'
        $pageC = '<img src="/sites/foo/SiteAssets/SitePages/2f8c1d4a-7b3e-4f2a-9c6d-1a2b3c4d5e6f/custom.png">'

        $refs = @($pageA, $pageB, $pageC) | Get-PageReference

        # File inventory: every referenced file PLUS some genuine orphans.
        $files = @(
            [PSCustomObject]@{ ServerRelativeUrl = '/sites/foo/SiteAssets/SitePages/PageA/normal.png' }
            [PSCustomObject]@{ ServerRelativeUrl = '/sites/foo/SiteAssets/SitePages/OldName/preserved.jpg' }
            [PSCustomObject]@{ ServerRelativeUrl = '/sites/foo/SiteAssets/SitePages/2f8c1d4a-7b3e-4f2a-9c6d-1a2b3c4d5e6f/custom.png' }

            # GENUINE orphans: deleted page folder + manually-uploaded stray
            [PSCustomObject]@{ ServerRelativeUrl = '/sites/foo/SiteAssets/SitePages/DeletedPage/leftover.png' }
            [PSCustomObject]@{ ServerRelativeUrl = '/sites/foo/SiteAssets/SitePages/strays/manual-upload.pdf' }
        )

        $orphans = @($files | Compare-Orphan -ReferencedUrl $refs)
        $orphans.Count | Should -Be 2
        $orphans.ServerRelativeUrl | Should -Contain '/sites/foo/SiteAssets/SitePages/DeletedPage/leftover.png'
        $orphans.ServerRelativeUrl | Should -Contain '/sites/foo/SiteAssets/SitePages/strays/manual-upload.pdf'

        # The renamed-page asset is NOT flagged - this is the key reliability win
        $orphans.ServerRelativeUrl | Should -Not -Contain '/sites/foo/SiteAssets/SitePages/OldName/preserved.jpg'
        # The custom-template GUID-folder asset is NOT flagged either
        $orphans.ServerRelativeUrl | Should -Not -Contain '/sites/foo/SiteAssets/SitePages/2f8c1d4a-7b3e-4f2a-9c6d-1a2b3c4d5e6f/custom.png'
    }
}
