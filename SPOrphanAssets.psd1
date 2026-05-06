@{
    RootModule        = 'SPOrphanAssets.psm1'
    ModuleVersion     = '0.1.0'
    GUID              = 'f17eebdf-1452-4b80-ab6e-c45a6aa97cd0'
    Author            = 'Charlie Vogt'
    CompanyName       = 'charlie.tools'
    Copyright         = '(c) Charlie Vogt. MIT licensed.'
    Description       = 'Detect and recycle orphaned files in SharePoint Online SiteAssets/SitePages folders by reference-scanning every page (CanvasContent1, LayoutWebpartsContent, BannerImageUrl). Survives page renames and custom-template GUID folders, which a naive name-diff misses.'
    PowerShellVersion = '7.2'

    RequiredModules = @(
        @{ ModuleName = 'PnP.PowerShell'; ModuleVersion = '1.11.95' }
    )

    FunctionsToExport = @(
        'Invoke-SPOrphanScan',
        'Get-SPOrphanAsset',
        'Remove-SPOrphanAsset'
    )
    CmdletsToExport   = @()
    VariablesToExport = @()
    AliasesToExport   = @()

    PrivateData = @{
        PSData = @{
            Tags         = @('SharePoint','SharePointOnline','M365','PnP','Cleanup','SitePages','Automation')
            LicenseUri   = 'https://github.com/charlievogt/SPOrphanAssets/blob/main/LICENSE'
            ProjectUri   = 'https://github.com/charlievogt/SPOrphanAssets'
            ReleaseNotes = 'Initial release: reference-scan orphan detection, dry-run by default, recycle (not hard-delete), interactive and managed-identity auth, optional audit list logging.'
        }
    }
}
