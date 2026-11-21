#requires -Version 7.2
<#
.SYNOPSIS
  Build a Windows release of CoreForge: run all tests, export the game, verify the
  exported build with its --self-check mode, then zip it with a SHA256SUMS file.
.DESCRIPTION
  Everything is built in a fresh temporary folder under build/. Only after every step
  succeeds are this version's files placed in dist/; other versions in dist/ are kept.
.PARAMETER Version
  Version label (ASCII digits), e.g. 0.1.0.
.PARAMETER Godot
  Path to the Godot 4 console executable (same lookup as test.ps1).
.NOTES
  Needs the Godot export templates matching the editor version (see README).
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidatePattern('\A[0-9]+\.[0-9]+\.[0-9]+\z')][string]$Version,
    [string]$Godot = $env:GODOT,
    [ValidateRange(10, 3600)][int]$TimeoutSec = 300
)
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
$Godot = (Get-Item -LiteralPath $Godot).FullName

# 1. Tests in a separate process; a non-zero exit code stops packaging before anything is written.
$pwsh = (Get-Process -Id $PID).Path
& $pwsh -NoProfile -File (Join-Path $PSScriptRoot 'test.ps1') -Godot $Godot
if ($LASTEXITCODE -ne 0) { throw "Tests failed (exit $LASTEXITCODE); nothing was packaged." }

function Invoke-Checked([string]$Name, [string]$Exe, [string[]]$Arguments, [string]$RequiredMarker = '') {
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
    if ($RequiredMarker -and -not ($output | Where-Object { $_ -match [regex]::Escape($RequiredMarker) })) {
        throw "$Name did not print '$RequiredMarker'"
    }
}

# 2. Build in a fresh per-run folder; nothing outside it is touched until the end.
$buildRoot = Join-Path $project 'build'
New-Item -ItemType Directory -Path $buildRoot -Force | Out-Null
$work = Join-Path $buildRoot ("run-$Version-" + [guid]::NewGuid().ToString('N').Substring(0, 8))
$export = Join-Path $work 'export'
$check = Join-Path $work 'unzipped'
New-Item -ItemType Directory -Path $export, $check | Out-Null
try {
    $exe = Join-Path $export 'CoreForge.exe'
    Invoke-Checked 'export' $Godot @('--headless', '--path', $project, '--export-release', 'Windows Desktop', $exe)
    if (-not (Test-Path -LiteralPath $exe -PathType Leaf)) { throw "Export did not produce $exe" }

    # 3. Package every file the export produced (exe plus any runtime DLLs), plus the player notes.
    $readme = @"
CoreForge 核心熔爐 v$Version（Windows 64 位元）

執行：雙擊 CoreForge.exe。不需要安裝 Godot。
這個執行檔沒有程式碼簽章，第一次執行時 Windows SmartScreen 可能會跳出警告，
請按「其他資訊」→「仍要執行」。

操作：WASD 移動鏡頭、滾輪縮放、1–7 選建築、R 旋轉、左鍵放置、右鍵取消或拆除、
Space 暫停、F 兩倍速、N 提前開始下一波、H 顯示說明。
目標：鑽頭挖礦 → 輸送帶送進核心 → 用砲塔守住核心，撐過 10 波。
"@
    Set-Content -LiteralPath (Join-Path $export '遊玩說明.txt') -Value $readme -Encoding utf8BOM
    $files = @(Get-ChildItem -LiteralPath $export -File | ForEach-Object { $_.FullName })
    Write-Host "Files to package: $((Get-ChildItem -LiteralPath $export -File).Name -join ', ')"
    $zipName = "CoreForge-v$Version-windows-x64.zip"
    $zip = Join-Path $work $zipName
    Compress-Archive -LiteralPath $files -DestinationPath $zip

    # 4. Verify the build exactly as players get it: unzip into an empty folder and self-check from there.
    Expand-Archive -LiteralPath $zip -DestinationPath $check
    $packedExe = Join-Path $check 'CoreForge.exe'
    if ((Get-FileHash -LiteralPath $packedExe).Hash -ne (Get-FileHash -LiteralPath $exe).Hash) { throw 'Zipped exe differs from the exported exe' }
    Invoke-Checked 'self-check of the unzipped exe' $packedExe @('--headless', '--', '--self-check') 'SELF-CHECK OK'

    # 5. Publish this version's files into dist/ (other versions are kept).
    $hash = (Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash.ToLowerInvariant()
    $sumsName = "CoreForge-v$Version-SHA256SUMS.txt"
    $sums = Join-Path $work $sumsName
    [System.IO.File]::WriteAllText($sums, "$hash  $zipName`n", [System.Text.UTF8Encoding]::new($false))
    $dist = Join-Path $project 'dist'
    New-Item -ItemType Directory -Path $dist -Force | Out-Null
    Move-Item -LiteralPath $zip -Destination (Join-Path $dist $zipName) -Force
    Move-Item -LiteralPath $sums -Destination (Join-Path $dist $sumsName) -Force
    Write-Host "PACKAGED: $(Join-Path $dist $zipName)"
    Write-Host "SHA256:   $hash"
}
finally {
    # Only the temporary folder created by this run is removed.
    if (Test-Path -LiteralPath $work) { Remove-Item -LiteralPath $work -Recurse -Force }
}
