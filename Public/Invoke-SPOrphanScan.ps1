function Invoke-SPOrphanScan {
    <#
    .SYNOPSIS
        End-to-end orchestrator: connect, scan, report, optionally recycle, optionally audit.

    .DESCRIPTION
        Default behavior is dry-run: scan one site (or sweep all sites) and emit the orphan
        list as objects. Pass -Recycle to actually move detected orphans to the recycle bin.

        Supports two auth modes:
            -Interactive  -ClientId <appId>     local dev / one-off runs
            -ManagedIdentity                    Azure Automation runbook with system-assigned MI

        Optional audit logging writes one row per detected orphan to a SharePoint list
        identified by -AuditListUrl. The list must already exist with at least these columns:
            Title (default), SiteUrl, FileUrl, Action, FileSize, RunId

        Recycled files remain in the site recycle bin for ~93 days. To restore, see
        the project README for the recovery procedure.

    .EXAMPLE
        # Local dry-run against one site:
        Invoke-SPOrphanScan -SiteUrl https://contoso.sharepoint.com/sites/foo `
                            -Interactive -ClientId 'abc-123-...'

    .EXAMPLE
        # Recycle, with audit log, in an Azure Automation runbook:
        Invoke-SPOrphanScan -TenantSweep `
                            -AdminUrl https://contoso-admin.sharepoint.com `
                            -ManagedIdentity `
                            -Recycle `
                            -AuditListUrl https://contoso.sharepoint.com/sites/it/Lists/OrphanAudit
    #>
    [CmdletBinding(DefaultParameterSetName = 'SingleSiteInteractive', SupportsShouldProcess, ConfirmImpact = 'High')]
    param(
        [Parameter(Mandatory, ParameterSetName = 'SingleSiteInteractive')]
        [Parameter(Mandatory, ParameterSetName = 'SingleSiteManagedIdentity')]
        [string]$SiteUrl,

        [Parameter(Mandatory, ParameterSetName = 'TenantSweepInteractive')]
        [Parameter(Mandatory, ParameterSetName = 'TenantSweepManagedIdentity')]
        [switch]$TenantSweep,

        [Parameter(Mandatory, ParameterSetName = 'TenantSweepInteractive')]
        [Parameter(Mandatory, ParameterSetName = 'TenantSweepManagedIdentity')]
        [string]$AdminUrl,

        [Parameter(ParameterSetName = 'SingleSiteInteractive')]
        [Parameter(ParameterSetName = 'TenantSweepInteractive')]
        [switch]$Interactive,

        [Parameter(Mandatory, ParameterSetName = 'SingleSiteInteractive')]
        [Parameter(Mandatory, ParameterSetName = 'TenantSweepInteractive')]
        [string]$ClientId,

        [Parameter(Mandatory, ParameterSetName = 'SingleSiteManagedIdentity')]
        [Parameter(Mandatory, ParameterSetName = 'TenantSweepManagedIdentity')]
        [switch]$ManagedIdentity,

        [switch]$Recycle,

        [string]$AuditListUrl,

        [string[]]$ExcludeSiteUrl
    )

    $useMI = $ManagedIdentity.IsPresent
    $runId = [guid]::NewGuid().ToString('N').Substring(0, 12)
    Write-Verbose "Run ID: $runId"

    # Resolve target site list
    $sites = if ($TenantSweep) {
        $bootstrapAuth = if ($useMI) { @{ ManagedIdentity = $true } } else { @{ Interactive = $true; ClientId = $ClientId } }
        Connect-PnPOnline -Url $AdminUrl @bootstrapAuth -ErrorAction Stop
        $all = Get-PnPTenantSite -ErrorAction Stop |
            Where-Object { $_.Template -notmatch '^(REDIRECT|RedirectSite)' }
        Disconnect-PnPOnline -ErrorAction SilentlyContinue
        $all | Where-Object { $ExcludeSiteUrl -notcontains $_.Url } | Select-Object -ExpandProperty Url
    } else {
        @($SiteUrl)
    }

    Write-Verbose "Will scan $($sites.Count) site(s)."

    foreach ($url in $sites) {
        Write-Verbose "Connecting to $url ..."
        $authParams = if ($useMI) {
            @{ ManagedIdentity = $true }
        } else {
            @{ Interactive = $true; ClientId = $ClientId }
        }

        try {
            Connect-SPOrphanContext -Url $url @authParams
        } catch {
            Write-Warning "Skipping $url - connect failed: $($_.Exception.Message)"
            continue
        }

        $orphans = @(Get-SPOrphanAsset)
        Write-Verbose "$url`: $($orphans.Count) orphan file(s) detected."

        if ($AuditListUrl) {
            Write-Verbose "Writing audit rows to $AuditListUrl"
            Write-SPOrphanAudit -AuditListUrl $AuditListUrl -RunId $runId -Orphan $orphans -Recycled:$Recycle
        }

        if ($Recycle -and $orphans.Count -gt 0) {
            if ($PSCmdlet.ShouldProcess("$url ($($orphans.Count) files)", 'Recycle orphan assets')) {
                $results = $orphans | Remove-SPOrphanAsset -Force
                $results
            }
        } else {
            # Dry-run: emit the orphan objects so the caller can pipe them
            $orphans
        }

        Disconnect-PnPOnline -ErrorAction SilentlyContinue
    }
}

function Write-SPOrphanAudit {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$AuditListUrl,
        [Parameter(Mandatory)][string]$RunId,
        [object[]]$Orphan,
        [switch]$Recycled
    )

    if (-not $Orphan -or $Orphan.Count -eq 0) { return }

    # Audit list URL is "https://.../sites/X/Lists/AuditListName" - we need the site URL portion
    if ($AuditListUrl -notmatch '^(https?://[^/]+(?:/sites/[^/]+|/teams/[^/]+)?)/(?:lists|Lists)/([^/?]+)') {
        Write-Warning "AuditListUrl '$AuditListUrl' does not match expected pattern; skipping audit."
        return
    }
    $auditSiteUrl = $Matches[1]
    $auditListName = $Matches[2]

    # Use a separate connection so we don't disturb the scan's context
    $current = Get-PnPConnection
    Connect-PnPOnline -Url $auditSiteUrl -Connection $current -ReturnConnection -ErrorAction Stop | Out-Null

    foreach ($o in $Orphan) {
        $values = @{
            Title    = $o.Name
            SiteUrl  = $o.SiteUrl
            FileUrl  = $o.ServerRelativeUrl
            Action   = if ($Recycled) { 'Recycled' } else { 'Detected' }
            FileSize = [int64]$o.Size
            RunId    = $RunId
        }
        try {
            Add-PnPListItem -List $auditListName -Values $values -ErrorAction Stop | Out-Null
        } catch {
            Write-Warning "Audit row write failed for '$($o.ServerRelativeUrl)': $($_.Exception.Message)"
        }
    }
}
