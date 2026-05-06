#Requires -Version 7.2

# Dot-source private helpers first, then public cmdlets.
$privateFiles = @(Get-ChildItem -Path (Join-Path $PSScriptRoot 'Private') -Filter '*.ps1' -ErrorAction SilentlyContinue)
$publicFiles  = @(Get-ChildItem -Path (Join-Path $PSScriptRoot 'Public')  -Filter '*.ps1' -ErrorAction SilentlyContinue)

foreach ($file in $privateFiles + $publicFiles) {
    try {
        . $file.FullName
    } catch {
        Write-Error "SPOrphanAssets: failed to import $($file.FullName): $($_.Exception.Message)"
    }
}

if ($publicFiles.Count -gt 0) {
    Export-ModuleMember -Function $publicFiles.BaseName
}
