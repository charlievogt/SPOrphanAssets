# SPOrphanAssets

Detect and recycle orphaned files in SharePoint Online's `SiteAssets/SitePages/` folders by reference-scanning every page, not by name-diffing folders.

When you delete a SharePoint page, the page's asset folder under `SiteAssets/SitePages/<PageName>/` is left behind. Over years and hundreds of pages, those folders accumulate. The obvious cleanup approach (list pages, list folders, diff by name) fails on two real cases:

1. **Renamed pages.** SharePoint does not rename the asset folder when you rename a page. The page's `CanvasContent1` keeps pointing at the original folder URL. A name-diff flags the original folder as orphan and would recycle live assets.
2. **Custom-template pages.** Pages created from a custom page template name their SitePages folder with a GUID, not the page title. A name-diff misses these entirely.

This module instead reads `CanvasContent1`, `LayoutWebpartsContent`, and `BannerImageUrl` on every current page, builds a set of every URL they actually reference, walks `SiteAssets/SitePages/` recursively, and recycles anything with no referrer.

## Status

`0.1.0`, pre-release. Local unit tests pass; live-fire tested against a single dev tenant site. Not yet published to the PowerShell Gallery.

## Requirements

- PowerShell 7.2+
- [PnP.PowerShell](https://pnp.github.io/powershell/) 1.11.95+ (managed-identity support for SharePoint Online cmdlets requires this version)
- An Entra ID app registration for interactive auth (PnP.PowerShell 2.x dropped the built-in client ID)

## Install

From the cloned repo:

```powershell
Import-Module ./SPOrphanAssets.psd1
```

PowerShell Gallery once published:

```powershell
Install-Module SPOrphanAssets
```

## Usage

### Dry run on a single site

```powershell
Invoke-SPOrphanScan -SiteUrl https://contoso.sharepoint.com/sites/foo `
                    -Interactive -ClientId '<entra-app-client-id>' |
    Format-Table Name, PageFolder, Size, ServerRelativeUrl
```

### Recycle (default ConfirmImpact is High; pass `-Confirm:$false` for unattended runs)

```powershell
Invoke-SPOrphanScan -SiteUrl https://contoso.sharepoint.com/sites/foo `
                    -Interactive -ClientId '<entra-app-client-id>' `
                    -Recycle -Confirm:$false
```

### Tenant-wide sweep with audit log

```powershell
Invoke-SPOrphanScan -TenantSweep `
                    -AdminUrl https://contoso-admin.sharepoint.com `
                    -Interactive -ClientId '<entra-app-client-id>' `
                    -AuditListUrl https://contoso.sharepoint.com/sites/it/Lists/OrphanAudit `
                    -Recycle -Confirm:$false
```

### Get orphan list as objects (no action)

```powershell
$orphans = Get-SPOrphanAsset
$orphans | Export-Csv orphans.csv -NoTypeInformation
```

## Azure Automation deployment (managed identity)

Recommended for scheduled runs. The managed identity has nothing to leak (no client secret, no certificate to expire).

1. Create or pick an Azure Automation account. Enable the **system-assigned managed identity** (Account Settings → Identity → System assigned → On).
2. Add the PnP.PowerShell module to the account (Modules → Add a module → Browse from gallery → `PnP.PowerShell`, runtime version 7.2).
3. Grant the MI Sites.FullControl.All on SharePoint Online. From any machine with PnP, signed in as a tenant admin:

   ```powershell
   Connect-PnPOnline -Url https://contoso-admin.sharepoint.com -Interactive -ClientId '<your-app-id>'
   Add-PnPAzureADServicePrincipalAppRole -Principal '<automation-account-name>' `
                                          -AppRole 'Sites.FullControl.All' `
                                          -BuiltInType SharePointOnline
   ```

   `Sites.Selected` is also viable if you want a least-privilege grant per site, but the per-site grant flow is its own setup.

4. Create a runbook (PowerShell 7.2). Sample body:

   ```powershell
   Import-Module SPOrphanAssets
   Invoke-SPOrphanScan -TenantSweep `
                       -AdminUrl https://contoso-admin.sharepoint.com `
                       -ManagedIdentity `
                       -AuditListUrl https://contoso.sharepoint.com/sites/it/Lists/OrphanAudit `
                       -Recycle -Confirm:$false -Verbose
   ```

5. Schedule it. Monthly on a weekend is a reasonable default.

## Recovery: I recycled something I needed

Recycled files go to the **first-stage recycle bin** of the site they belonged to. After 30 days they age into the **second-stage recycle bin**, accessible only to site collection admins. The total retention window is **93 days**.

To restore a file:

```powershell
Connect-PnPOnline -Url https://contoso.sharepoint.com/sites/foo -Interactive -ClientId '<id>'

# First-stage (per site)
Get-PnPRecycleBinItem |
    Where-Object { $_.LeafName -eq 'lost-file.png' } |
    Restore-PnPRecycleBinItem -Force

# Second-stage (site-collection admin)
Get-PnPRecycleBinItem -SecondStage |
    Where-Object { $_.LeafName -eq 'lost-file.png' } |
    Restore-PnPRecycleBinItem -Force
```

The audit log (if you enabled `-AuditListUrl`) records every recycled file with its `ServerRelativeUrl`, run ID, and timestamp; that's where to look first when reconstructing a recovery.

## Limitations

- Pages that are **checked out / unpublished** at scan time only contribute their published version's references. If a page is mid-edit and the new draft adds an asset reference, the script won't see it until the page is published. Run scans during quiet periods, or accept that recycled assets are recoverable for 93 days.
- Custom SPFx web parts that store asset URLs in **encoded or non-string form** (base64, custom serialization) won't be reference-scanned. The regex catches anything that looks like a URL containing `/SiteAssets/SitePages/`. Uncommon edge case, but document it for your environment.
- The script recycles **files**. Empty folders left behind after recycling are not removed by this run; SharePoint doesn't auto-clean them. Re-run the scan and they'll still be empty (no orphan files), or remove them with a one-line follow-up if it bothers you.
- **Translation/multilingual pages** each have their own page entry in the Site Pages library. Their references are scanned independently, so shared assets that any translation references are correctly retained.
- This tool only looks at `SiteAssets/SitePages/`. Files in other parts of `SiteAssets` (logos, theme assets, list attachments, etc.) are not in scope.

## Development

```powershell
# Run unit tests (no SharePoint connection needed)
Invoke-Pester ./Tests/SPOrphanAssets.Tests.ps1

# Run live-fire fixture (requires a disposable dev tenant site)
$state = . ./Tests/Fixtures/Setup-TestFixture.ps1 -SiteUrl <url> -ClientId <cid>
. ./Tests/Fixtures/Invoke-FixtureScan.ps1 -State $state -ClientId <cid>
. ./Tests/Fixtures/Teardown-TestFixture.ps1 -SiteUrl <url> -ClientId <cid> -RunId $state.RunId
```

See [CONTRIBUTING.md](CONTRIBUTING.md) for the dev-loop details.

## License

[MIT](LICENSE).
