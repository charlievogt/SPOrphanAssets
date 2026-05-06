function Get-PageContent {
    <#
    .SYNOPSIS
        Returns the three reference-bearing fields for every page in the Site Pages library.

    .DESCRIPTION
        Pages reference assets via three fields: CanvasContent1 (body), LayoutWebpartsContent
        (title area), and BannerImageUrl (hero). This wraps Get-PnPListItem with paging and
        normalizes the BannerImageUrl FieldUrlValue to a plain string.
    #>
    [CmdletBinding()]
    param(
        [int]$PageSize = 1000
    )

    $items = Get-PnPListItem -List 'Site Pages' `
                             -PageSize $PageSize `
                             -Fields 'CanvasContent1','LayoutWebpartsContent','BannerImageUrl','FileLeafRef','FileRef' `
                             -ErrorAction Stop

    foreach ($item in $items) {
        $banner = $item['BannerImageUrl']
        if ($banner -and $banner.GetType().FullName -eq 'Microsoft.SharePoint.Client.FieldUrlValue') {
            $banner = $banner.Url
        }

        [PSCustomObject]@{
            FileRef              = [string]$item['FileRef']
            FileLeafRef          = [string]$item['FileLeafRef']
            CanvasContent1       = [string]$item['CanvasContent1']
            LayoutWebpartsContent = [string]$item['LayoutWebpartsContent']
            BannerImageUrl       = [string]$banner
        }
    }
}
