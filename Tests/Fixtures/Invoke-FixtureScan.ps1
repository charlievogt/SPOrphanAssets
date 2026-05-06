<#
.SYNOPSIS
    Runs Get-SPOrphanAsset against a fixture-prepared site and asserts the result
    matches the expected orphan/retained sets.

.DESCRIPTION
    Pass the state object returned by Setup-TestFixture.ps1. This script:
      1. Connects to the same site
      2. Runs Get-SPOrphanAsset (dry-run, no recycle)
      3. Filters the result to entries with this fixture's RunId tag
      4. Asserts every ExpectedOrphan IS in the orphan output
      5. Asserts no ExpectedRetained URL is in the orphan output
      6. Reports false positives, false negatives, or PASS

.OUTPUTS
    A PSCustomObject with the boolean Pass result and detailed diff lists.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][object]$State,
    [Parameter(Mandatory)][string]$ClientId
)

$ErrorActionPreference = 'Stop'

# Module is already imported by the caller (or we import it from the repo)
if (-not (Get-Command Get-SPOrphanAsset -ErrorAction SilentlyContinue)) {
    Import-Module (Join-Path $PSScriptRoot '..\..\SPOrphanAssets.psd1') -Force
}

Connect-PnPOnline -Url $State.SiteUrl -Interactive -ClientId $ClientId -ErrorAction Stop

$detected = @(Get-SPOrphanAsset -Verbose:$VerbosePreference)
$detectedUrls = $detected.ServerRelativeUrl | ForEach-Object { $_.ToLowerInvariant() }

$expectedOrphans  = @($State.ExpectedOrphans  | ForEach-Object { $_.ToLowerInvariant() })
$expectedRetained = @($State.ExpectedRetained | ForEach-Object { $_.ToLowerInvariant() })

# False negatives: expected orphan that wasn't detected
$missed = $expectedOrphans | Where-Object { $_ -notin $detectedUrls }

# False positives: expected-retained file that WAS flagged as orphan
$wronglyFlagged = $expectedRetained | Where-Object { $_ -in $detectedUrls }

# Bonus orphans: anything detected that we don't recognize from this fixture (could be
# pre-existing orphans on the site, or garbage from a prior fixture run that wasn't
# torn down). Flag for visibility but don't fail on these.
$known = $expectedOrphans + $expectedRetained
$bonus = $detectedUrls | Where-Object { $_ -notin $known -and $_ -match "OrphanFixture-.*-$($State.RunId)" }

$pass = ($missed.Count -eq 0) -and ($wronglyFlagged.Count -eq 0)

[PSCustomObject]@{
    Pass             = $pass
    RunId            = $State.RunId
    DetectedCount    = $detected.Count
    Missed           = $missed
    WronglyFlagged   = $wronglyFlagged
    UnclassifiedHits = $bonus
}
