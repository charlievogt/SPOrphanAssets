function Get-SitePagesFile {
    <#
    .SYNOPSIS
        Walks SiteAssets/SitePages recursively, returning every file underneath.

    .DESCRIPTION
        Wraps Get-PnPFolderItem with -Recursive -ItemType File. Returns an empty array if
        the folder doesn't exist (sites without SitePages haven't generated any orphans).
    #>
    [CmdletBinding()]
    param(
        [string]$FolderSiteRelativeUrl = 'SiteAssets/SitePages'
    )

    try {
        Get-PnPFolderItem -FolderSiteRelativeUrl $FolderSiteRelativeUrl `
                          -Recursive `
                          -ItemType File `
                          -ErrorAction Stop
    } catch {
        $msg = $_.Exception.Message
        if ($msg -match 'File Not Found' -or $msg -match 'does not exist' -or $msg -match 'Folder Not Found') {
            Write-Verbose "Folder '$FolderSiteRelativeUrl' does not exist on this site - no orphan candidates."
            return @()
        }
        throw
    }
}
