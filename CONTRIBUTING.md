# Contributing

## Dev environment

- PowerShell 7.2 or newer
- PnP.PowerShell 1.11.95+ (`Install-Module PnP.PowerShell`)
- Pester 5.x for tests (`Install-Module Pester -MinimumVersion 5.0`)

## Running tests

```powershell
Invoke-Pester ./Tests/SPOrphanAssets.Tests.ps1 -Output Detailed
```

The unit tests dot-source the `Private/` files directly and **do not require a SharePoint connection** or PnP.PowerShell to be installed. CI runs them against a clean PowerShell 7 image.

The live-fire fixture under `Tests/Fixtures/` does require a SharePoint dev tenant. See README → Development for the run order.

## Code style

- Functions in `Public/` are exported and documented (comment-based help required).
- Functions in `Private/` are pure where possible. Anything that takes strings and returns strings (parsing, normalization) belongs there and gets unit-tested.
- Cmdlets that take action use `[CmdletBinding(SupportsShouldProcess, ConfirmImpact='High')]` and honor `-WhatIf` / `-Confirm`.
- Default to recycle, never hard-delete. SharePoint Online's recycle bin is the safety net.

## PRs

- Tests must pass: unit tests in CI, live-fire pass on a real dev tenant.
- Add a `CHANGELOG.md` entry under `[Unreleased]`.
- Keep the parsing logic decoupled from PnP cmdlets. Anything in `Private/` that can take strings should take strings.
