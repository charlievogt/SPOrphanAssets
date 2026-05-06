<#
.SYNOPSIS
    Creates a known state on a SharePoint Online site for live-fire orphan-detection tests.

.DESCRIPTION
    Builds five scenarios that together cover the reliability cases the script must handle:

      1. NormalPage   - a page with an image; references its own folder. NOT an orphan.
      2. RenamedPage  - created as "OrphanFixture-OriginalName-<runId>" with an image, then
                        renamed to "OrphanFixture-NewName-<runId>". The asset folder retains
                        the original name; CanvasContent1 still references it. NOT an orphan.
      3. DeletedPage  - created with an image, then the page (.aspx) is deleted/recycled,
                        leaving the asset folder with files behind. SHOULD be flagged orphan.
      4. StrayUpload  - a file uploaded directly into SiteAssets/SitePages/<runId>-Strays/
                        that no page references. SHOULD be flagged orphan.
      5. CrossRefPage - a page that references an image inside the NormalPage's folder
                        (cross-folder reference). The cross-referenced file must NOT be
                        flagged orphan even though its 'home' page is something else.

    All created pages and folders are tagged with the run ID so teardown can find them.

.PARAMETER SiteUrl
    Target site collection. MUST be the dev tenant; do not run against production.

.PARAMETER ClientId
    Entra ID app client ID for interactive auth.

.PARAMETER RunId
    Optional tag suffix; defaults to a random 8-char id. Save this; pass to Teardown.

.OUTPUTS
    A PSCustomObject with the run ID, the expected orphan set, and the expected non-orphan set.
    Save its output - the test runner asserts the orphan scan against this expected set.

.EXAMPLE
    $fixture = . ./Setup-TestFixture.ps1 -SiteUrl https://contoso.sharepoint.com/sites/devtest -ClientId $cid
    $fixture | ConvertTo-Json -Depth 5 | Set-Content fixture-state.json
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$SiteUrl,
    [Parameter(Mandatory)][string]$ClientId,
    [string]$RunId = ([guid]::NewGuid().ToString('N').Substring(0,8))
)

$ErrorActionPreference = 'Stop'

# Tiny 1x1 transparent PNG, base64-decoded into a temp file we can upload.
$pngB64 = 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII='
$tmpRoot = Join-Path ([System.IO.Path]::GetTempPath()) "sporphan-fixture-$RunId"
New-Item -Path $tmpRoot -ItemType Directory -Force | Out-Null

function New-FixtureImage {
    param([string]$Name)
    $path = Join-Path $tmpRoot $Name
    [System.IO.File]::WriteAllBytes($path, [Convert]::FromBase64String($pngB64))
    $path
}

Connect-PnPOnline -Url $SiteUrl -Interactive -ClientId $ClientId -ErrorAction Stop
$web = Get-PnPWeb -Includes ServerRelativeUrl
$webRel = $web.ServerRelativeUrl.TrimEnd('/')
Write-Host "Connected to $SiteUrl  (web: $webRel)"

# Communication sites lazy-create Site Assets when first needed. Force-create it now
# so we can pre-stage folders and files. This is idempotent.
$siteAssets = Get-PnPList -Identity 'SiteAssets' -ErrorAction SilentlyContinue
if (-not $siteAssets) {
    Write-Host "Site Assets library missing - creating..."
    $absoluteUrl = "$SiteUrl/_api/web/lists/EnsureSiteAssetsLibrary"
    Invoke-PnPSPRestMethod -Method POST -Url $absoluteUrl | Out-Null
    Start-Sleep -Seconds 2
    $siteAssets = Get-PnPList -Identity 'SiteAssets' -ErrorAction Stop
    Write-Host "  created."
} else {
    Write-Host "Site Assets library exists."
}

# Ensure the SitePages subfolder exists under SiteAssets
try {
    Get-PnPFolder -Url 'SiteAssets/SitePages' -ErrorAction Stop | Out-Null
} catch {
    Add-PnPFolder -Name 'SitePages' -Folder 'SiteAssets' -ErrorAction Stop | Out-Null
    Write-Host "Created SiteAssets/SitePages."
}

$expectedOrphans   = New-Object System.Collections.Generic.List[string]
$expectedRetained  = New-Object System.Collections.Generic.List[string]

# ---- 1. NormalPage ---------------------------------------------------------
$normalName = "OrphanFixture-Normal-$RunId"
$normalFolder = "SiteAssets/SitePages/$normalName"
$normalImg = New-FixtureImage 'normal.png'
Add-PnPFolder -Name $normalName -Folder 'SiteAssets/SitePages' -ErrorAction SilentlyContinue | Out-Null
$f = Add-PnPFile -Path $normalImg -Folder $normalFolder
$normalAssetUrl = $f.ServerRelativeUrl
$expectedRetained.Add($normalAssetUrl)

$normalPage = Add-PnPPage -Name $normalName -LayoutType Article
Add-PnPPageSection -Page $normalName -SectionTemplate OneColumn
Add-PnPPageImageWebPart -Page $normalName -ImageUrl $normalAssetUrl
Set-PnPPage -Identity $normalName -CommentsEnabled:$false -Publish

# ---- 2. RenamedPage --------------------------------------------------------
$origName = "OrphanFixture-OriginalName-$RunId"
$origFolder = "SiteAssets/SitePages/$origName"
$renImg = New-FixtureImage 'renamed.png'
Add-PnPFolder -Name $origName -Folder 'SiteAssets/SitePages' -ErrorAction SilentlyContinue | Out-Null
$f = Add-PnPFile -Path $renImg -Folder $origFolder
$renamedAssetUrl = $f.ServerRelativeUrl
$expectedRetained.Add($renamedAssetUrl)

$renamedPage = Add-PnPPage -Name $origName -LayoutType Article
Add-PnPPageSection -Page $origName -SectionTemplate OneColumn
Add-PnPPageImageWebPart -Page $origName -ImageUrl $renamedAssetUrl
Set-PnPPage -Identity $origName -Publish

# Now rename the page file. Asset folder ($origFolder) is intentionally left as-is.
$newName = "OrphanFixture-NewName-$RunId"
$pageFileUrl = "$webRel/SitePages/$origName.aspx"
$newPageFileUrl = "$webRel/SitePages/$newName.aspx"
Move-PnPFile -SourceUrl $pageFileUrl -TargetUrl $newPageFileUrl -Force -ErrorAction Stop

# ---- 3. DeletedPage --------------------------------------------------------
$delName = "OrphanFixture-Deleted-$RunId"
$delFolder = "SiteAssets/SitePages/$delName"
$delImg = New-FixtureImage 'deleted.png'
Add-PnPFolder -Name $delName -Folder 'SiteAssets/SitePages' -ErrorAction SilentlyContinue | Out-Null
$f = Add-PnPFile -Path $delImg -Folder $delFolder
$deletedAssetUrl = $f.ServerRelativeUrl
$expectedOrphans.Add($deletedAssetUrl)   # Page will be deleted; this file becomes a true orphan.

$delPage = Add-PnPPage -Name $delName -LayoutType Article
Add-PnPPageSection -Page $delName -SectionTemplate OneColumn
Add-PnPPageImageWebPart -Page $delName -ImageUrl $deletedAssetUrl
Set-PnPPage -Identity $delName -Publish

# Recycle the page file (asset folder remains)
$delPageFileUrl = "$webRel/SitePages/$delName.aspx"
Remove-PnPFile -ServerRelativeUrl $delPageFileUrl -Recycle -Force -ErrorAction Stop

# ---- 4. StrayUpload --------------------------------------------------------
$strayFolderName = "OrphanFixture-Strays-$RunId"
$strayFolderRel = "SiteAssets/SitePages/$strayFolderName"
$strayImg = New-FixtureImage 'manual-upload.pdf'
Add-PnPFolder -Name $strayFolderName -Folder 'SiteAssets/SitePages' -ErrorAction SilentlyContinue | Out-Null
$f = Add-PnPFile -Path $strayImg -Folder $strayFolderRel
$expectedOrphans.Add($f.ServerRelativeUrl)

# ---- 5. CrossRefPage -------------------------------------------------------
$xrefName = "OrphanFixture-CrossRef-$RunId"
$xrefImgName = 'crossref-source.png'
$xrefSourceImg = New-FixtureImage $xrefImgName

# Upload to NormalPage's folder, but reference it from CrossRefPage's content.
$f = Add-PnPFile -Path $xrefSourceImg -Folder $normalFolder
$crossRefAssetUrl = $f.ServerRelativeUrl
$expectedRetained.Add($crossRefAssetUrl)   # Referenced from CrossRefPage; must NOT be orphan.

$xrefPage = Add-PnPPage -Name $xrefName -LayoutType Article
Add-PnPPageSection -Page $xrefName -SectionTemplate OneColumn
Add-PnPPageImageWebPart -Page $xrefName -ImageUrl $crossRefAssetUrl
Set-PnPPage -Identity $xrefName -Publish

# ---- Summary ---------------------------------------------------------------
$state = [PSCustomObject]@{
    RunId             = $RunId
    SiteUrl           = $SiteUrl
    NormalPage        = $normalName
    RenamedPageOrig   = $origName
    RenamedPageNew    = $newName
    DeletedPage       = $delName
    StrayFolder       = $strayFolderName
    CrossRefPage      = $xrefName
    ExpectedOrphans   = $expectedOrphans
    ExpectedRetained  = $expectedRetained
    Created           = (Get-Date).ToUniversalTime().ToString('o')
}

Write-Host ""
Write-Host "Fixture created. Run ID: $RunId" -ForegroundColor Green
Write-Host "  Expected orphans:  $($expectedOrphans.Count)"
Write-Host "  Expected retained: $($expectedRetained.Count)"
Write-Host ""
Write-Host "Save this state for teardown:"
Write-Host "  `$state | ConvertTo-Json -Depth 5 | Set-Content fixture-state-$RunId.json"

return $state
