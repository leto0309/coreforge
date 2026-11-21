#requires -Version 7.2
<#
.SYNOPSIS
  執行 CoreForge 的 headless 自動測試與煙霧測試。任何腳本錯誤都視為失敗。
.PARAMETER Godot
  Godot 4 主控台執行檔路徑；預設讀環境變數 GODOT，再找 PATH 與 winget 安裝位置。
#>
[CmdletBinding()]
param([string]$Godot = $env:GODOT)
$ErrorActionPreference = 'Stop'
$project = Split-Path $PSScriptRoot -Parent

if (-not $Godot) {
    $cmd = Get-Command godot_console, godot -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($cmd) { $Godot = $cmd.Source }
}
if (-not $Godot) {
    $wingetDir = Join-Path $env:LOCALAPPDATA 'Microsoft/WinGet/Packages'
    $found = Get-ChildItem $wingetDir -Recurse -Filter 'Godot_v4*_console.exe' -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($found) { $Godot = $found.FullName }
}
if (-not $Godot -or -not (Test-Path $Godot)) { throw 'Godot 4 not found. Install Godot 4 or set GODOT to the *_console.exe path.' }

function Invoke-GodotStep([string]$Name, [string[]]$GodotArgs) {
    Write-Host "== $Name"
    $output = & $Godot @GodotArgs 2>&1 | ForEach-Object { "$_" }
    $code = $LASTEXITCODE
    $output | ForEach-Object { Write-Host $_ }
    $errors = $output | Where-Object { $_ -match 'SCRIPT ERROR|Parse Error|ERROR:|Failed to load script|FAILED' }
    if ($code -ne 0 -or $errors) {
        throw "$Name failed (exit $code)"
    }
}

Invoke-GodotStep 'import' @('--headless', '--path', $project, '--import')
Invoke-GodotStep 'simulation tests' @('--headless', '--path', $project, '-s', 'res://tests/test_world.gd')
Invoke-GodotStep 'main scene smoke test' @('--headless', '--path', $project, '-s', 'res://tests/smoke.gd')
Write-Host 'ALL TESTS PASSED'
