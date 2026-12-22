# Builds the game and pushes it to itch.io with butler.
#
#   .\tools\itch_push.ps1 1.4.5    sets the version to 1.4.5, then builds and pushes
#   .\tools\itch_push.ps1          builds and pushes the version already in project.godot
#
# Needs: ITCH_TARGET set in scripts/game_data.gd ("username/game-name"),
# butler in ..\butler and logged in once (..\butler\butler.exe login).
# Pushes the Windows build to the "windows" channel and the Linux build to
# "linux", tagged with the version, so the itch app updates testers and the
# game's title menu can tell them a new version is out.
param([string]$Version = "")
$ErrorActionPreference = "Stop"
$repo = Split-Path -Parent $PSScriptRoot
$godot = Join-Path (Split-Path -Parent $repo) "Godot_v4.8-stable_win64.exe"
$butler = Join-Path (Split-Path -Parent $repo) "butler\butler.exe"
Set-Location $repo

$target = [regex]::Match((Get-Content scripts\game_data.gd -Raw), 'const ITCH_TARGET := "([^"]*)"').Groups[1].Value
if ($target -eq "") { throw "Set ITCH_TARGET in scripts/game_data.gd first (username/game-name)." }

$proj = Get-Content project.godot -Raw
if ($Version -ne "") {
    if ($Version -notmatch '^\d+(\.\d+)*$') { throw "Version should look like 1.4.5" }
    $proj = $proj -replace 'config/version="[^"]*"', "config/version=""$Version"""
    [IO.File]::WriteAllText((Join-Path $repo "project.godot"), $proj)
}
$Version = [regex]::Match($proj, 'config/version="([^"]*)"').Groups[1].Value
Write-Host "Pushing version $Version to $target"

$win = "export\itch\windows"
$lin = "export\itch\linux"
foreach ($d in @($win, $lin)) {
    if (Test-Path $d) { Remove-Item -Recurse -Force $d }
    New-Item -ItemType Directory -Force $d | Out-Null
}
# Both exports at once
$jobs = @(
    (Start-Process $godot -ArgumentList "--headless --path . --export-release ""Windows Desktop"" $win\CloakAndDagger.exe" -NoNewWindow -PassThru),
    (Start-Process $godot -ArgumentList "--headless --path . --export-release ""Linux"" $lin\CloakAndDagger.x86_64" -NoNewWindow -PassThru)
)
$jobs | Wait-Process
if (-not (Test-Path "$win\CloakAndDagger.exe") -or -not (Test-Path "$lin\CloakAndDagger.x86_64")) { throw "An export failed." }

& $butler push $win "${target}:windows" --userversion $Version
if ($LASTEXITCODE -ne 0) { throw "butler push (windows) failed." }
& $butler push $lin "${target}:linux" --userversion $Version
if ($LASTEXITCODE -ne 0) { throw "butler push (linux) failed." }
& $butler status $target
Write-Host "Done. Commit project.godot if the version changed."
