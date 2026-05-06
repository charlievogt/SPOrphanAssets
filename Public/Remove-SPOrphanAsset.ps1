function Remove-SPOrphanAsset {
    <#
    .SYNOPSIS
        Recycles orphan asset files (sends to first-stage recycle bin, NOT hard-deletes).

    .DESCRIPTION
        Accepts orphan objects (from Get-SPOrphanAsset) on the pipeline and recycles
        each via Remove-PnPFile -Recycle. Recycled files are recoverable from the
        site recycle bin for ~93 days (first + second stage combined).

        Defaults to ConfirmImpact=High - callers must pass -Confirm:$false or use
        -Force to skip per-file prompts.

    .EXAMPLE
        Get-SPOrphanAsset | Remove-SPOrphanAsset -Confirm:$false
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
    param(
        [Parameter(Mandatory, ValueFromPipeline)]
        [AllowNull()]
        $InputObject,

        [switch]$Force
    )

    process {
        if ($null -eq $InputObject) { return }

        $url = if ($InputObject -is [string]) {
            $InputObject
        } elseif ($InputObject.PSObject.Properties['ServerRelativeUrl']) {
            $InputObject.ServerRelativeUrl
        } else {
            Write-Error "Remove-SPOrphanAsset: input lacks a ServerRelativeUrl property: $InputObject"
            return
        }

        $target = "Recycle '$url'"
        if ($Force -or $PSCmdlet.ShouldProcess($url, 'Move to recycle bin')) {
            try {
                Remove-PnPFile -ServerRelativeUrl $url -Recycle -Force -ErrorAction Stop
                [PSCustomObject]@{
                    ServerRelativeUrl = $url
                    Action            = 'Recycled'
                    Timestamp         = (Get-Date).ToUniversalTime()
                    Error             = $null
                }
            } catch {
                Write-Warning "Failed to recycle '$url': $($_.Exception.Message)"
                [PSCustomObject]@{
                    ServerRelativeUrl = $url
                    Action            = 'Failed'
                    Timestamp         = (Get-Date).ToUniversalTime()
                    Error             = $_.Exception.Message
                }
            }
        }
    }
}
