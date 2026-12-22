param(
    [string]$Apk = "$PSScriptRoot/../build/app/outputs/flutter-apk/app-release.apk",
    [string]$Aapt2 = "aapt2"
)

# Widget tests cannot detect Android resource shrinking in the packaged app.
$ErrorActionPreference = "Stop"
$resources = & $Aapt2 dump resources $Apk
if ($LASTEXITCODE -ne 0) { throw "Could not inspect $Apk" }

$required = @(
    "ic_playback",
    "audio_service_play_arrow",
    "audio_service_pause",
    "audio_service_skip_previous",
    "audio_service_skip_next"
)
foreach ($name in $required) {
    if (!($resources -cmatch "\bdrawable/$name\b")) {
        throw "Missing playback resource drawable/$name in $Apk"
    }
}
Write-Output "All five playback icons are present in $Apk"
