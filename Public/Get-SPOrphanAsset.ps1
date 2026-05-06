function Get-SPOrphanAsset {
    <#
    .SYNOPSIS
        Returns files under SiteAssets/SitePages that no current page references.

    .DESCRIPTION
        Scans every page in the Site Pages library, extracts asset references from
        CanvasContent1, LayoutWebpartsContent, and BannerImageUrl, then walks the
        SiteAssets/SitePages folder and returns any files with no referrer.

        Pages that have been renamed are correctly retained: their CanvasContent1
        still references the original folder URL even though the folder name no
        longer matches the page title. Custom-template pages (which use a GUID
        folder name) are likewise correctly retained.

        This function assumes a PnP connection is already established (via
        Connect-PnPOnline or the module's Invoke-SPOrphanScan wrapper).

    .EXAMPLE
        Connect-PnPOnline -Url https://contoso.sharepoint.com/sites/foo -Interactive -ClientId $cid
        Get-SPOrphanAsset | Format-Table Name, Size, ServerRelativeUrl
    #>
    [CmdletBinding()]
    [OutputType([PSCustomObject])]
    param()

    $web = Get-PnPWeb -Includes ServerRelativeUrl -ErrorAction Stop
    $siteUrl = (Get-PnPContext).Url

    Write-Verbose "Scanning pages on $siteUrl ..."
    $pages = Get-PageContent
    Write-Verbose "Found $($pages.Count) pages."

    $referenced = $pages |
        ForEach-Object { $_.CanvasContent1; $_.LayoutWebpartsContent; $_.BannerImageUrl } |
        Get-PageReference

    Write-Verbose "Pages reference $(@($referenced).Count) distinct SitePages assets."

    $files = Get-SitePagesFile
    Write-Verbose "SiteAssets/SitePages contains $(@($files).Count) files."

    $orphans = $files | Compare-Orphan -ReferencedUrl $referenced

    foreach ($f in $orphans) {
        $serverUrl = $f.ServerRelativeUrl
        # Compute parent folder under SitePages for grouping/audit
        $relPath = $serverUrl -replace '(?i).*?/SiteAssets/SitePages/', ''
        $folderName = ($relPath -split '/')[0]

        [PSCustomObject]@{
            SiteUrl           = $siteUrl
            ServerRelativeUrl = $serverUrl
            Name              = $f.Name
            PageFolder        = $folderName
            Size              = $f.Length
            LastModified      = $f.TimeLastModified
            DetectedAt        = (Get-Date).ToUniversalTime()
        }
    }
}
