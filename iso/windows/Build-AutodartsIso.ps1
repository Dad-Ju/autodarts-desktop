#Requires -Version 5.1
<#
.SYNOPSIS
  Rebuild a Debian netinst ISO with the Autodarts kiosk embedded (Windows).

.DESCRIPTION
  Downloads the pinned Debian netinst, extracts it with xorriso, embeds this
  tree, rewrites the boot menus, and writes a hybrid ISO. Optional raw write
  to a removable USB disk. Run with -Gui (or with no other switches) for the
  WinForms app.

  Needs Python 3.8+ on PATH (for iso/patch-boot.py). Downloads a pinned
  xorriso.exe into iso/windows/tools/ on first run.

.EXAMPLE
  .\Build-AutodartsIso.ps1 -Gui
  .\Build-AutodartsIso.ps1 -Ax900 -Mt7601u -Uvc -DartsHub
  .\Build-AutodartsIso.ps1 -Ax900 -FlashDrive 1
  .\Build-AutodartsIso.ps1 -ListDrives
#>
[CmdletBinding(DefaultParameterSetName = 'Build')]
param(
  [Parameter(ParameterSetName = 'Gui')]
  [switch]$Gui,

  [Parameter(ParameterSetName = 'Build')]
  [switch]$Ax900,

  [Parameter(ParameterSetName = 'Build')]
  [switch]$Mt7601u,

  [Parameter(ParameterSetName = 'Build')]
  [switch]$Beta,

  [Parameter(ParameterSetName = 'Build')]
  [switch]$Uvc,

  [Parameter(ParameterSetName = 'Build')]
  [switch]$DartsHub,

  [Parameter(ParameterSetName = 'Build')]
  [string]$RepoUrl = 'https://github.com/dartflight-labs/ad-kiosk.git',

  [Parameter(ParameterSetName = 'Build')]
  [ValidateScript({ $_ -eq -1 -or ($_ -ge 0 -and $_ -le 64) })]
  [int]$FlashDrive = -1,

  [Parameter(ParameterSetName = 'Build')]
  [switch]$ListDrives,

  [Parameter(ParameterSetName = 'Build')]
  [switch]$IncludeFixedDisks,

  [Parameter(ParameterSetName = 'Build')]
  [switch]$AllowFixedDisks,

  [Parameter(ParameterSetName = 'Build')]
  [string]$ErrorLogPath = '',

  [Parameter(ParameterSetName = 'Build')]
  [switch]$SkipBuild
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

. (Join-Path $PSScriptRoot 'AutodartsIsoCommon.ps1')

try {
  $bound = $PSBoundParameters
  $hasBuildSwitch = $bound.ContainsKey('Ax900') -or $bound.ContainsKey('Mt7601u') -or
    $bound.ContainsKey('Beta') -or $bound.ContainsKey('Uvc') -or $bound.ContainsKey('DartsHub') -or
    $bound.ContainsKey('RepoUrl') -or
    $bound.ContainsKey('FlashDrive') -or $bound.ContainsKey('ListDrives') -or $bound.ContainsKey('SkipBuild') -or
    $bound.ContainsKey('IncludeFixedDisks') -or $bound.ContainsKey('AllowFixedDisks')

  if ($Gui -or (-not $hasBuildSwitch -and $FlashDrive -lt 0 -and -not $ListDrives)) {
    & (Join-Path $PSScriptRoot 'AutodartsIsoBuilder.ps1')
    exit $LASTEXITCODE
  }

  if ($ListDrives) {
    $drives = @(Get-FlashableDisks -IncludeFixed:$IncludeFixedDisks)
    if (@($drives).Count -eq 0) {
      Write-Log 'no flashable disks found for current filter'
    }
    else {
      $drives | Format-Table Number, FriendlyName, BusType, SizeGB, Letters -AutoSize
    }
    if ($FlashDrive -lt 0 -and -not $SkipBuild -and -not (
        $bound.ContainsKey('Ax900') -or $bound.ContainsKey('Mt7601u') -or
        $bound.ContainsKey('Beta') -or $bound.ContainsKey('Uvc') -or $bound.ContainsKey('DartsHub')
      )) {
      exit 0
    }
  }

  $isoPath = $null
  if (-not $SkipBuild) {
    $isoPath = Build-AutodartsIso -Ax900:$Ax900 -Mt7601u:$Mt7601u -Beta:$Beta -Uvc:$Uvc -DartsHub:$DartsHub -RepoUrl $RepoUrl
  }
  else {
    $file = Get-PinValue -Path $Script:PinPath -Key 'file'
    $isoPath = Join-Path $Script:OutDir ('autodarts-' + ($file -replace '^debian-', ''))
    if (-not (Test-Path -LiteralPath $isoPath)) {
      throw "no built ISO at $isoPath; run without -SkipBuild first"
    }
  }

  if ($FlashDrive -ge 0) {
    Write-IsoToDisk -IsoPath $isoPath -DiskNumber $FlashDrive -AllowFixedDisks:$AllowFixedDisks
  }
}
catch {
  $msg = $_ | Out-String
  if ($ErrorLogPath) {
    try {
      $dir = Split-Path -Parent $ErrorLogPath
      if ($dir -and -not (Test-Path -LiteralPath $dir)) {
        New-Item -ItemType Directory -Path $dir -Force | Out-Null
      }
      [System.IO.File]::WriteAllText($ErrorLogPath, $msg, [System.Text.UTF8Encoding]::new($false))
    }
    catch { }
  }
  throw
}
