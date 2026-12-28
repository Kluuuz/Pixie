param(
    [string]$Seeds = "$PSScriptRoot/../build/app/outputs/mapping/release/seeds.txt"
)

# Flutter tests skip the release shrinker. Commons Compress calls this
# constructor through reflection before the first download can start.
$ErrorActionPreference = "Stop"
$constructor = "org.apache.commons.compress.archivers.zip.AsiExtraField: AsiExtraField()"
if ((Get-Content -LiteralPath $Seeds) -cnotcontains $constructor) {
    throw "R8 did not explicitly retain $constructor. Check app/proguard-rules.pro."
}
Write-Output "R8 retained the downloader's AsiExtraField constructor."
