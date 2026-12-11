#requires -Version 7.2
<#
.SYNOPSIS
  Build a Windows release of CoreForge: run all tests, export the game, verify the
  exported build with its --self-check mode, then zip it with a SHA256SUMS file.
.DESCRIPTION
  Everything is built in a fresh temporary folder under build/. Only after every step
  succeeds are this version's two files swapped into dist/ together (old ones restored
  on failure); other versions in dist/ are kept.
.PARAMETER Version
  Version label (ASCII digits), e.g. 0.1.0.
.PARAMETER Godot
  Path to the Godot 4 console executable (same lookup as test.ps1).
.PARAMETER TimeoutSec
  Per-step timeout, also passed to test.ps1.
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
Add-Type -AssemblyName System.IO.Compression.FileSystem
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
& $pwsh -NoProfile -File (Join-Path $PSScriptRoot 'test.ps1') -Godot $Godot -TimeoutSec $TimeoutSec
if ($LASTEXITCODE -ne 0) { throw "Tests failed (exit $LASTEXITCODE); nothing was packaged." }

## Runs a process with a timeout. Fails on non-zero exit, on Godot error diagnostics
## (case-sensitive line prefixes, so resource names such as wave_failed.tscn do not match),
## or when RequiredMarker is missing.
function Invoke-Checked([string]$Name, [string]$Exe, [string[]]$Arguments, [string]$RequiredMarker = '', [string]$WorkingDirectory = '') {
    Write-Host "== $Name"
    $psi = [System.Diagnostics.ProcessStartInfo]::new($Exe)
    foreach ($a in $Arguments) { $psi.ArgumentList.Add($a) }
    if ($WorkingDirectory) { $psi.WorkingDirectory = $WorkingDirectory }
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
    $errors = $output | Where-Object { $_ -cmatch '^\s*(SCRIPT ERROR|ERROR:|Parse Error)|SELF-CHECK FAILED|No export template|Failed to load script' }
    if ($p.ExitCode -ne 0 -or $errors) { throw "$Name failed (exit $($p.ExitCode))" }
    if ($RequiredMarker -and -not ($output | Where-Object { $_.Contains($RequiredMarker) })) {
        throw "$Name did not print '$RequiredMarker'"
    }
}

## Relative path -> SHA256 for every file, and "<dir>" for every folder, under Root
## (recursive, hidden items included, so empty or hidden folders are compared too).
function Get-TreeHashes([string]$Root) {
    $map = [System.Collections.Generic.Dictionary[string, string]]::new()
    $base = (Get-Item -LiteralPath $Root -Force).FullName.TrimEnd('\', '/')
    foreach ($f in Get-ChildItem -LiteralPath $Root -Recurse -Force) {
        $rel = $f.FullName.Substring($base.Length + 1).Replace('\', '/')
        $map[$rel] = if ($f.PSIsContainer) { '<dir>' } else { (Get-FileHash -LiteralPath $f.FullName -Algorithm SHA256).Hash }
    }
    return , $map
}

# 2. Build in a fresh per-run folder; nothing outside it is touched until step 5.
$buildRoot = Join-Path $project 'build'
New-Item -ItemType Directory -Path $buildRoot -Force | Out-Null
$work = Join-Path $buildRoot ("run-$Version-" + [guid]::NewGuid().ToString('N').Substring(0, 8))
New-Item -ItemType Directory -Path $work | Out-Null
try {
    $export = Join-Path $work 'export'
    $check = Join-Path $work 'unzipped'
    New-Item -ItemType Directory -Path $export, $check | Out-Null
    $exe = Join-Path $export 'CoreForge.exe'
    Invoke-Checked 'export' $Godot @('--headless', '--path', $project, '--export-release', 'Windows Desktop', $exe)
    if (-not (Test-Path -LiteralPath $exe -PathType Leaf)) { throw "Export did not produce $exe" }

    # 3. Package the whole export folder (exe plus any runtime files, subfolders included) and the player notes.
    $creditsBlock = @"
Art: all graphics are original, drawn for CoreForge by the script
tools/art_gen.gd in the source repository. No third-party assets.
"@
    $readme = @"
CoreForge v$Version (Windows 64-bit)

How to run: double-click CoreForge.exe. Godot does not need to be installed.
The exe is not code-signed, so Windows SmartScreen may warn you the first time:
click "More info", then "Run anyway".

Start: pick a level on the title screen. Level 1 has 10 waves; Level 2 adds
water, power and storage and has 15 stronger waves; Level 3 is an assault on
an enemy base. Storage: a container keeps up to 100 of each item; an unloader
next to it passes the chosen item on (click it to change the item).

Controls: WASD move the builder drone (it builds what you place near it, one
at a time; the camera follows it, middle drag pans), mouse wheel zoom
(never the whole map: red arrows at the screen edge point to enemies and
spawn points off screen; with a conveyor or pipe selected the wheel rotates
it; Ctrl + wheel always zooms). Build menu (bottom right):
click a category, then a building; or Tab / Shift+Tab switch category and
1-9 select the Nth building in it. R rotate, left click place,
right click cancel or demolish, X demolish tool, Space pause, F 2x speed,
N start the next wave early, H show help. The faint red circle around each
enemy spawn is a spawn zone: nothing can be built there and the drone cannot
fly in.
Goal: drills mine ore, conveyors carry it to the core, and turrets protect the core.
Cannons need alloy from a smelter (copper + coal) and hit groups of enemies.
A junction lets two conveyor lines cross. You can't build on a tile an enemy
stands on, and demolishing refunds half the cost.
On Level 2, pumps and pipes bring water that speeds up drills and turrets,
and coal generators linked by power nodes run spark towers (no ammo needed)
and repair beacons.
Survive the last wave to win Levels 1 and 2.
Level 3 (assault): destroy every enemy core to win; bugs keep attacking your
base in waves, but surviving them does not win. Build a Light Factory (copper)
or a Heavy Factory (copper + alloy) from the Crafting menu and feed it with
conveyors; its units gather in groups of 6 next to the factory, then walk to
the enemy base together and attack it. Enemy
buildings cannot be built on, demolished or replaced. The top bar shows the
enemy core's HP and your unit count.

$creditsBlock
"@
    Set-Content -LiteralPath (Join-Path $export 'README.txt') -Value $readme -Encoding utf8BOM
    $zipName = "CoreForge-v$Version-windows-x64.zip"
    $zip = Join-Path $work $zipName
    [System.IO.Compression.ZipFile]::CreateFromDirectory($export, $zip, [System.IO.Compression.CompressionLevel]::Optimal, $false, [System.Text.Encoding]::UTF8)

    # 4. Verify the build exactly as players get it: unzip into an empty folder, compare every file,
    #    then self-check from there with that folder as the working directory.
    [System.IO.Compression.ZipFile]::ExtractToDirectory($zip, $check, [System.Text.Encoding]::UTF8)
    $expected = Get-TreeHashes $export
    $actual = Get-TreeHashes $check
    # Typed Dictionary: .Keys is always the key collection (a file named "keys" cannot shadow it).
    $expectedKeys = @($expected.Keys | Sort-Object)
    $actualKeys = @($actual.Keys | Sort-Object)
    $diff = Compare-Object $expectedKeys $actualKeys
    if ($diff) { throw "Zip contents differ from the export folder: $($diff.InputObject -join ', ')" }
    foreach ($k in $expectedKeys) { if ($expected[$k] -ne $actual[$k]) { throw "Zipped file differs: $k" } }
    Write-Host "Packaged files: $($expectedKeys -join ', ')"
    $notes = Get-Content -LiteralPath (Join-Path $check 'README.txt') -Raw
    # The art note must be there word for word.
    if (-not $notes.Contains($creditsBlock)) { throw 'README.txt in the zip is missing the art note' }
    Invoke-Checked 'self-check of the unzipped exe' (Join-Path $check 'CoreForge.exe') @('--headless', '--', '--self-check') 'SELF-CHECK OK' $check

    $hash = (Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash.ToLowerInvariant()
    $sumsName = "CoreForge-v$Version-SHA256SUMS.txt"
    $sums = Join-Path $work $sumsName
    [System.IO.File]::WriteAllText($sums, "$hash  $zipName`n", [System.Text.UTF8Encoding]::new($false))

    # 5. Swap this version's zip + checksums into dist/ as one unit, under a per-version lock.
    $dist = Join-Path $project 'dist'
    New-Item -ItemType Directory -Path $dist -Force | Out-Null
    $lock = [System.IO.File]::Open((Join-Path $dist ".package-v$Version.lock"), 'OpenOrCreate', 'ReadWrite', 'None')
    try {
        $pairs = @(@{ New = $zip; Final = (Join-Path $dist $zipName) }, @{ New = $sums; Final = (Join-Path $dist $sumsName) })
        # A previous run killed mid-swap leaves "<name>.bak" files: restore that old, consistent pair first.
        foreach ($p in $pairs) {
            $bak = "$($p.Final).bak"
            if (Test-Path -LiteralPath $bak -PathType Leaf) {
                Write-Warning "Restoring $bak left by an interrupted run"
                Move-Item -LiteralPath $bak -Destination $p.Final -Force
            }
        }
        foreach ($p in $pairs) {   # never move or delete a folder that happens to have the target name
            if (Test-Path -LiteralPath $p.Final -PathType Container) { throw "Conflict: $($p.Final) is a folder; nothing was changed." }
        }
        $backups = @()   # old files moved aside
        $placed = @()    # new files already moved into dist/
        try {
            foreach ($p in $pairs) {   # move old files aside first (fails early if one is locked)
                if (Test-Path -LiteralPath $p.Final -PathType Leaf) {
                    Move-Item -LiteralPath $p.Final -Destination "$($p.Final).bak"
                    $backups += $p.Final
                }
            }
            foreach ($p in $pairs) {
                Move-Item -LiteralPath $p.New -Destination $p.Final
                $placed += $p.Final
            }
        }
        catch {
            # Roll back as a unit. Every step is attempted even if an earlier one fails.
            $problems = @()
            foreach ($f in $placed) {
                try { Remove-Item -LiteralPath $f -Force } catch { $problems += "could not remove new $f ($_)" }
            }
            foreach ($f in $backups) {
                try { Move-Item -LiteralPath "$f.bak" -Destination $f -Force } catch { $problems += "old file is still at $f.bak ($_)" }
            }
            if ($problems) { throw "Could not publish into dist/: $_`nRollback incomplete: $($problems -join '; ')" }
            throw "Could not publish into dist/ (previous files restored): $_"
        }
        foreach ($f in $backups) { Remove-Item -LiteralPath "$f.bak" -Force }
    }
    finally {
        $lock.Dispose()
        Remove-Item -LiteralPath (Join-Path $dist ".package-v$Version.lock") -Force -ErrorAction SilentlyContinue
    }
    Write-Host "PACKAGED: $(Join-Path $dist $zipName)"
    Write-Host "SHA256:   $hash"
}
finally {
    # Only the temporary folder created by this run is removed.
    if (Test-Path -LiteralPath $work) { Remove-Item -LiteralPath $work -Recurse -Force }
}
