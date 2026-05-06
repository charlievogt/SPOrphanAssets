<#
.SYNOPSIS
    Removes everything created by Setup-TestFixture.ps1.

.PARAMETER SiteUrl
    Target site - same as the setup ran against.

.PARAMETER ClientId
    Entra ID app client ID for interactive auth.

.PARAMETER RunId
    The run ID returned by Setup-TestFixture.ps1.

.PARAMETER PurgeRecycleBin
    If set, also second-stage-purges recycled items so the fixture leaves no trace.
    Default false: items remain in recycle bin and are recoverable.

.NOTES
    Idempotent. Missing items are warned and skipped.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$SiteUrl,
    [Parameter(Mandatory)][string]$ClientId,
    [Parameter(Mandatory)][string]$RunId,
    [switch]$PurgeRecycleBin
)

$ErrorActionPreference = 'Continue'

Connect-PnPOnline -Url $SiteUrl -Interactive -ClientId $ClientId -ErrorAction Stop
$web = Get-PnPWeb -Includes ServerRelativeUrl
$webRel = $web.ServerRelativeUrl.TrimEnd('/')

$pageNames = @(
    "OrphanFixture-Normal-$RunId"
    "OrphanFixture-NewName-$RunId"     # post-rename name
    "OrphanFixture-OriginalName-$RunId" # in case the rename failed
    "OrphanFixture-CrossRef-$RunId"
)

$folderNames = @(
    "OrphanFixture-Normal-$RunId"
    "OrphanFixture-OriginalName-$RunId"
    "OrphanFixture-Deleted-$RunId"
    "OrphanFixture-Strays-$RunId"
    "OrphanFixture-CrossRef-$RunId"     # in case anything ended up here
)

# Recycle pages
foreach ($name in $pageNames) {
    $url = "$webRel/SitePages/$name.aspx"
    try {
        Remove-PnPFile -ServerRelativeUrl $url -Recycle -Force -ErrorAction Stop
        Write-Host "Recycled page: $name"
    } catch {
        Write-Verbose "Page not found (already gone?): $name"
    }
}

# Recycle asset folders
foreach ($folder in $folderNames) {
    $rel = "SiteAssets/SitePages/$folder"
    try {
        Remove-PnPFolder -Name $folder -Folder 'SiteAssets/SitePages' -Recycle -Force -ErrorAction Stop
        Write-Host "Recycled folder: $rel"
    } catch {
        Write-Verbose "Folder not found (already gone?): $rel"
    }
}

if ($PurgeRecycleBin) {
    Write-Host "Purging recycle bin entries matching this fixture..."
    $bin = Get-PnPRecycleBinItem -RowLimit 5000 -ErrorAction SilentlyContinue |
        Where-Object { $_.LeafName -match "OrphanFixture-.*-$RunId" }
    foreach ($item in $bin) {
        Clear-PnPRecycleBinItem -Identity $item.Id -Force -ErrorAction SilentlyContinue
    }
    Write-Host "Purged $(@($bin).Count) recycle bin item(s)."
}

Write-Host "Teardown complete for run $RunId." -ForegroundColor Green
