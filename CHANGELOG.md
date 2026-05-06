# Changelog

All notable changes to this project will be documented in this file. The format follows [Keep a Changelog](https://keepachangelog.com/), and this project adheres to [Semantic Versioning](https://semver.org/).

## [Unreleased]

## [0.1.0] - 2026-05-05

Initial release.

### Added
- `Get-SPOrphanAsset`: scans pages and SiteAssets/SitePages, returns orphan file objects.
- `Remove-SPOrphanAsset`: recycles orphan files (first-stage recycle bin, 93-day total retention).
- `Invoke-SPOrphanScan`: orchestrator. Single-site or tenant-sweep, dry-run by default, optional audit-list logging, supports interactive and managed-identity auth.
- Pester unit tests for the parsing logic (no SharePoint connection required).
- Live-fire fixture scripts that exercise renamed-page, deleted-page, custom-template, cross-reference, and stray-upload scenarios.
