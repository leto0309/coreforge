#requires -Version 7.2
<#
.SYNOPSIS
  Run CoreForge headless tests (simulation, input, smoke). Any script error fails the run.
.PARAMETER Godot
  Path to the Godot 4 console executable. Defaults to $env:GODOT, then PATH, then the winget install location.
.PARAMETER TimeoutSec
  Per-step timeout. A hung Godot process is killed and the step fails.
#>
[CmdletBinding()]
param([string]$Godot = $env:GODOT, [ValidateRange(10, 3600)][int]$TimeoutSec = 180)
$ErrorActionPreference = 'Stop'
$project = Split-Path $PSScriptRoot -Parent

if (-not $Godot) {
    $cmd = Get-Command godot_console, godot -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($cmd) { $Godot = $cmd.Source }
}
if (-not $Godot) {
    $wingetDir = Join-Path $env:LOCALAPPDATA 'Microsoft/WinGet/Packages'
    $found = Get-ChildItem -LiteralPath $wingetDir -Recurse -Filter 'Godot_v4*_console.exe' -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($found) { $Godot = $found.FullName }
}
if (-not $Godot -or -not (Test-Path -LiteralPath $Godot -PathType Leaf)) {
    throw 'Godot 4 not found. Install Godot 4 or set GODOT to the *_console.exe path.'
}
$Godot = (Get-Item -LiteralPath $Godot).FullName   # 轉成絕對路徑，避免目前目錄不同造成找不到

function Invoke-GodotStep([string]$Name, [string[]]$GodotArgs) {
    Write-Host "== $Name"
    $psi = [System.Diagnostics.ProcessStartInfo]::new($Godot)
    foreach ($a in $GodotArgs) { $psi.ArgumentList.Add($a) }
    $psi.UseShellExecute = $false
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.StandardOutputEncoding = [System.Text.Encoding]::UTF8
    $psi.StandardErrorEncoding = [System.Text.Encoding]::UTF8
    $p = [System.Diagnostics.Process]::Start($psi)
    $outTask = $p.StandardOutput.ReadToEndAsync()
    $errTask = $p.StandardError.ReadToEndAsync()
    $timedOut = -not $p.WaitForExit($TimeoutSec * 1000)
    if ($timedOut) { $p.Kill($true) }
    $p.WaitForExit()
    $output = ($outTask.Result + "`n" + $errTask.Result) -split "`r?`n" | Where-Object { $_ -ne '' }
    $output | ForEach-Object { Write-Host $_ }
    $script:lastOutput = $output
    $errors = $output | Where-Object { $_ -match 'SCRIPT ERROR|Parse Error|ERROR:|Failed to load script|FAILED' }
    if ($timedOut) { throw "$Name timed out after $TimeoutSec s" }
    if ($p.ExitCode -ne 0 -or $errors) { throw "$Name failed (exit $($p.ExitCode))" }
}

Invoke-GodotStep 'import' @('--headless', '--path', $project, '--import')
Invoke-GodotStep 'art matches tools/art_gen.gd' @('--headless', '--path', $project, '-s', 'res://tools/art_gen.gd')
# 全新的副本（沒有 assets/、沒有 .godot/）也能重建出一模一樣的圖
$fresh = Join-Path ([System.IO.Path]::GetTempPath()) ("coreforge-art-" + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path (Join-Path $fresh 'scripts'), (Join-Path $fresh 'tools') | Out-Null
try {
    Copy-Item -LiteralPath (Join-Path $project 'project.godot') -Destination $fresh
    Copy-Item -LiteralPath (Join-Path $project 'scripts/weapon_heads.gd') -Destination (Join-Path $fresh 'scripts')
    Copy-Item -LiteralPath (Join-Path $project 'scripts/sprite_layout.gd') -Destination (Join-Path $fresh 'scripts')
    Copy-Item -LiteralPath (Join-Path $project 'tools/art_gen.gd') -Destination (Join-Path $fresh 'tools')
    Invoke-GodotStep 'art rebuilds in a fresh copy' @('--headless', '--path', $fresh, '-s', 'res://tools/art_gen.gd', '--', '--write')
    foreach ($png in Get-ChildItem -LiteralPath (Join-Path $project 'assets') -Recurse -File -Filter '*.png') {
        $rel = [System.IO.Path]::GetRelativePath($project, $png.FullName)
        $copy = Join-Path $fresh $rel
        if (-not (Test-Path -LiteralPath $copy) -or (Get-FileHash -LiteralPath $copy).Hash -ne (Get-FileHash -LiteralPath $png.FullName).Hash) {
            throw "Rebuilt art differs from the committed file: $rel"
        }
    }
    Write-Host 'Rebuilt art matches the committed files'
} finally {
    Remove-Item -LiteralPath $fresh -Recurse -Force -ErrorAction SilentlyContinue
}
Invoke-GodotStep 'simulation tests' @('--headless', '--path', $project, '-s', 'res://tests/test_world.gd')
Invoke-GodotStep 'water and level 2 tests' @('--headless', '--path', $project, '-s', 'res://tests/test_water.gd')
Invoke-GodotStep 'enemy base tests' @('--headless', '--path', $project, '-s', 'res://tests/test_enemy_base.gd')
Invoke-GodotStep 'unit factory tests' @('--headless', '--path', $project, '-s', 'res://tests/test_units.gd')
Invoke-GodotStep 'storage tests' @('--headless', '--path', $project, '-s', 'res://tests/test_storage.gd')
Invoke-GodotStep 'level 3 terrain tests' @('--headless', '--path', $project, '-s', 'res://tests/test_terrain.gd')
Invoke-GodotStep 'level 3 win/loss tests' @('--headless', '--path', $project, '-s', 'res://tests/test_assault.gd')
Invoke-GodotStep 'level 3 screen tests' @('--headless', '--path', $project, '-s', 'res://tests/test_assault_ui.gd')
Invoke-GodotStep 'input tests' @('--headless', '--path', $project, '-s', 'res://tests/test_input.gd')
Invoke-GodotStep 'main scene smoke test' @('--headless', '--path', $project, '-s', 'res://tests/smoke.gd')
Invoke-GodotStep 'release self-check mode' @('--headless', '--path', $project, '--', '--self-check')
if (-not ($script:lastOutput | Where-Object { $_ -match 'SELF-CHECK OK' })) { throw 'self-check did not print SELF-CHECK OK' }
Write-Host 'ALL TESTS PASSED'
