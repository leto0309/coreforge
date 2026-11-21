#requires -Version 7.2
<#
.SYNOPSIS
  Build a Windows release of CoreForge: run all tests, export CoreForge.exe,
  check that the exported exe starts and loads its data, then zip it with SHA256SUMS.
.PARAMETER Version
  Version label used in the zip name, e.g. 0.1.0.
.PARAMETER Godot
  Path to the Godot 4 console executable (same lookup as test.ps1).
.NOTES
  Needs the Godot export templates matching the editor version
  (Editor > Manage Export Templates, or the official *_export_templates.tpz).
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidatePattern('^\d+\.\d+\.\d+$')][string]$Version,
    [string]$Godot = $env:GODOT,
    [ValidateRange(10, 3600)][int]$TimeoutSec = 300
)
$ErrorActionPreference = 'Stop'
$project = Split-Path $PSScriptRoot -Parent

# 1. Tests first: never package a build whose tests fail.
& (Join-Path $PSScriptRoot 'test.ps1') -Godot $Godot

if (-not $Godot) {
    $cmd = Get-Command godot_console, godot -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($cmd) { $Godot = $cmd.Source }
}
if (-not $Godot) {
    $wingetDir = Join-Path $env:LOCALAPPDATA 'Microsoft/WinGet/Packages'
    $found = Get-ChildItem -LiteralPath $wingetDir -Recurse -Filter 'Godot_v4*_console.exe' -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($found) { $Godot = $found.FullName }
}
$Godot = (Get-Item -LiteralPath $Godot).FullName

function Invoke-Checked([string]$Name, [string]$Exe, [string[]]$Arguments) {
    Write-Host "== $Name"
    $psi = [System.Diagnostics.ProcessStartInfo]::new($Exe)
    foreach ($a in $Arguments) { $psi.ArgumentList.Add($a) }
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
    if ($timedOut) { throw "$Name timed out after $TimeoutSec s" }
    $errors = $output | Where-Object { $_ -match 'SCRIPT ERROR|Parse Error|ERROR:|Failed to load|FAILED|No export template' }
    if ($p.ExitCode -ne 0 -or $errors) { throw "$Name failed (exit $($p.ExitCode))" }
}

# 2. Export into a clean build folder.
$build = Join-Path $project 'build'
if (Test-Path -LiteralPath $build) { Remove-Item -LiteralPath $build -Recurse -Force }
New-Item -ItemType Directory -Path $build | Out-Null
$exe = Join-Path $build 'CoreForge.exe'
Invoke-Checked 'export' $Godot @('--headless', '--path', $project, '--export-release', 'Windows Desktop', $exe)
if (-not (Test-Path -LiteralPath $exe -PathType Leaf)) { throw "Export did not produce $exe" }

# 3. The exported exe must start, load data/defs.json from its embedded pack and run frames without errors.
Invoke-Checked 'exported exe self-check' $exe @('--headless', '--quit-after', '120')

# 4. Zip + checksums into dist/.
$dist = Join-Path $project 'dist'
if (Test-Path -LiteralPath $dist) { Remove-Item -LiteralPath $dist -Recurse -Force }
New-Item -ItemType Directory -Path $dist | Out-Null
$stage = Join-Path $build 'stage'
New-Item -ItemType Directory -Path $stage | Out-Null
Copy-Item -LiteralPath $exe -Destination $stage
$readme = @"
CoreForge 核心熔爐 v$Version（Windows 64 位元）

執行：雙擊 CoreForge.exe。不需要安裝 Godot。
這個執行檔沒有程式碼簽章，第一次執行時 Windows SmartScreen 可能會跳出警告，
請按「其他資訊」→「仍要執行」。

操作：WASD 移動鏡頭、滾輪縮放、1–7 選建築、R 旋轉、左鍵放置、右鍵取消或拆除、
Space 暫停、F 兩倍速、N 提前開始下一波、H 顯示說明。
目標：鑽頭挖礦 → 輸送帶送進核心 → 用砲塔守住核心，撐過 10 波。
"@
Set-Content -LiteralPath (Join-Path $stage '遊玩說明.txt') -Value $readme -Encoding utf8BOM
$zipName = "CoreForge-v$Version-windows-x64.zip"
$zip = Join-Path $dist $zipName
Compress-Archive -Path (Join-Path $stage '*') -DestinationPath $zip
$hash = (Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash.ToLowerInvariant()
Set-Content -LiteralPath (Join-Path $dist 'SHA256SUMS.txt') -Value "$hash  $zipName" -Encoding ascii -NoNewline
Remove-Item -LiteralPath $stage -Recurse -Force
Write-Host "PACKAGED: $zip"
Write-Host "SHA256:   $hash"
