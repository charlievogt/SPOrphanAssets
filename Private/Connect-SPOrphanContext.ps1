function Connect-SPOrphanContext {
    <#
    .SYNOPSIS
        Centralized PnP connection helper supporting interactive (local dev) and
        managed identity (Azure Automation runbook) auth.

    .PARAMETER Url
        Site collection URL.

    .PARAMETER Interactive
        Use interactive browser auth. Requires -ClientId for an Entra ID app registration.

    .PARAMETER ManagedIdentity
        Use the system-assigned managed identity of the Azure Automation account.
        The MI must have Sites.FullControl.All granted via:
            Add-PnPAzureADServicePrincipalAppRole -Principal <miName> `
                -AppRole "Sites.FullControl.All" -BuiltInType SharePointOnline

    .PARAMETER ClientId
        Entra ID app (client) ID. Required for -Interactive in PnP.PowerShell 2.x+.

    .PARAMETER ReturnConnection
        Return the PnPConnection object instead of mutating the default connection.
    #>
    [CmdletBinding(DefaultParameterSetName = 'Interactive')]
    param(
        [Parameter(Mandatory)][string]$Url,

        [Parameter(ParameterSetName = 'Interactive')]
        [switch]$Interactive,

        [Parameter(Mandatory, ParameterSetName = 'ManagedIdentity')]
        [switch]$ManagedIdentity,

        [Parameter(ParameterSetName = 'Interactive')]
        [string]$ClientId,

        [switch]$ReturnConnection
    )

    $params = @{ Url = $Url; ErrorAction = 'Stop' }
    if ($ReturnConnection) { $params.ReturnConnection = $true }

    if ($PSCmdlet.ParameterSetName -eq 'ManagedIdentity') {
        $params.ManagedIdentity = $true
    } else {
        if (-not $ClientId) {
            throw "Connect-SPOrphanContext: -Interactive requires -ClientId (Entra ID app registration). " +
                  "Register an app with Sites.FullControl.All (or Sites.Selected) and pass its client ID."
        }
        $params.Interactive = $true
        $params.ClientId = $ClientId
    }

    Connect-PnPOnline @params
}
