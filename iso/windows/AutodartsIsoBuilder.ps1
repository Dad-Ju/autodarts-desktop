#Requires -Version 5.1
<#
.SYNOPSIS
  WinForms UI for building and flashing the Autodarts Debian netinst ISO.
#>
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
[System.Windows.Forms.Application]::EnableVisualStyles()

. (Join-Path $PSScriptRoot 'AutodartsIsoCommon.ps1')

$buildScript = Join-Path $PSScriptRoot 'Build-AutodartsIso.ps1'

$form = New-Object System.Windows.Forms.Form
$form.Text = 'Autodarts ISO builder'
$form.Size = New-Object System.Drawing.Size(640, 560)
$form.StartPosition = 'CenterScreen'
$form.MinimumSize = New-Object System.Drawing.Size(560, 480)
$form.Font = New-Object System.Drawing.Font('Segoe UI', 9)

$chkAx = New-Object System.Windows.Forms.CheckBox
$chkAx.Text = 'AX900 Wi-Fi driver (--ax900)'
$chkAx.AutoSize = $true
$chkAx.Location = New-Object System.Drawing.Point(16, 16)

$chkMt = New-Object System.Windows.Forms.CheckBox
$chkMt.Text = 'MT7601U firmware (--mt7601u)'
$chkMt.AutoSize = $true
$chkMt.Location = New-Object System.Drawing.Point(16, 42)

$chkUvc = New-Object System.Windows.Forms.CheckBox
$chkUvc.Text = 'Camera bandwidth helper (--uvc)'
$chkUvc.AutoSize = $true
$chkUvc.Location = New-Object System.Drawing.Point(16, 68)

$chkHub = New-Object System.Windows.Forms.CheckBox
$chkHub.Text = 'Darts-Hub (--darts-hub)'
$chkHub.AutoSize = $true
$chkHub.Location = New-Object System.Drawing.Point(16, 94)

$chkBeta = New-Object System.Windows.Forms.CheckBox
$chkBeta.Text = 'Autodarts beta track (--beta)'
$chkBeta.AutoSize = $true
$chkBeta.Location = New-Object System.Drawing.Point(16, 120)

$lblRepo = New-Object System.Windows.Forms.Label
$lblRepo.Text = 'Kiosk repo URL (--repo-url):'
$lblRepo.AutoSize = $true
$lblRepo.Location = New-Object System.Drawing.Point(16, 148)

$txtRepo = New-Object System.Windows.Forms.TextBox
$txtRepo.Text = 'https://github.com/dartflight-labs/ad-kiosk.git'
$txtRepo.Location = New-Object System.Drawing.Point(16, 168)
$txtRepo.Width = 582

$lblDrive = New-Object System.Windows.Forms.Label
$lblDrive.Text = 'USB disk (optional flash):'
$lblDrive.AutoSize = $true
$lblDrive.Location = New-Object System.Drawing.Point(16, 200)

$chkShowFixed = New-Object System.Windows.Forms.CheckBox
$chkShowFixed.Text = 'Show non-removable disks (advanced)'
$chkShowFixed.AutoSize = $true
$chkShowFixed.Location = New-Object System.Drawing.Point(16, 220)

$cmbDrive = New-Object System.Windows.Forms.ComboBox
$cmbDrive.DropDownStyle = 'DropDownList'
$cmbDrive.Location = New-Object System.Drawing.Point(16, 244)
$cmbDrive.Width = 480

$btnRefresh = New-Object System.Windows.Forms.Button
$btnRefresh.Text = 'Refresh'
$btnRefresh.Location = New-Object System.Drawing.Point(508, 242)
$btnRefresh.Width = 90

$btnBuild = New-Object System.Windows.Forms.Button
$btnBuild.Text = 'Build ISO'
$btnBuild.Location = New-Object System.Drawing.Point(16, 278)
$btnBuild.Width = 120

$btnFlash = New-Object System.Windows.Forms.Button
$btnFlash.Text = 'Flash USB'
$btnFlash.Location = New-Object System.Drawing.Point(148, 278)
$btnFlash.Width = 120

$btnOpen = New-Object System.Windows.Forms.Button
$btnOpen.Text = 'Open output'
$btnOpen.Location = New-Object System.Drawing.Point(280, 278)
$btnOpen.Width = 120

$btnBoth = New-Object System.Windows.Forms.Button
$btnBoth.Text = 'Build and flash'
$btnBoth.Location = New-Object System.Drawing.Point(412, 278)
$btnBoth.Width = 120

$log = New-Object System.Windows.Forms.TextBox
$log.Multiline = $true
$log.ScrollBars = 'Vertical'
$log.ReadOnly = $true
$log.Font = New-Object System.Drawing.Font('Consolas', 9)
$log.Location = New-Object System.Drawing.Point(16, 318)
$log.Anchor = 'Top,Bottom,Left,Right'
$log.Width = 582
$log.Height = 180

$form.Controls.AddRange(@(
    $chkAx, $chkMt, $chkUvc, $chkHub, $chkBeta,
    $lblRepo, $txtRepo,
    $lblDrive, $chkShowFixed, $cmbDrive, $btnRefresh,
    $btnBuild, $btnFlash, $btnOpen, $btnBoth, $log
  ))

function Add-LogLine {
  param([string]$Message)
  if ($log.InvokeRequired) {
    [void]$log.Invoke([Action[string]] { param($m) Add-LogLine $m }, $Message)
    return
  }
  $log.AppendText("$(Get-Date -Format 'HH:mm:ss')  $Message`r`n")
}

$Script:LogAction = {
  param([string]$Message)
  Add-LogLine $Message
}

function Refresh-Drives {
  $cmbDrive.Items.Clear()
  [void]$cmbDrive.Items.Add([pscustomobject]@{ Number = -1; Label = '(do not flash)' })
  try {
    foreach ($d in @(Get-FlashableDisks -IncludeFixed:$chkShowFixed.Checked)) {
      [void]$cmbDrive.Items.Add($d)
    }
  }
  catch {
    Add-LogLine "could not list disks: $_"
  }
  $cmbDrive.DisplayMember = 'Label'
  $cmbDrive.SelectedIndex = 0
}

function Get-SelectedDiskNumber {
  $item = $cmbDrive.SelectedItem
  if (-not $item) { return -1 }
  return [int]$item.Number
}

function Get-LatestIsoPath {
  $file = Get-PinValue -Path $Script:PinPath -Key 'file'
  if (-not $file) { return $null }
  $path = Join-Path $Script:OutDir ('autodarts-' + ($file -replace '^debian-', ''))
  if (Test-Path -LiteralPath $path) { return $path }
  return $null
}

function Set-Busy {
  param([bool]$Busy)
  foreach ($c in @($btnBuild, $btnFlash, $btnBoth, $btnRefresh, $btnOpen, $chkAx, $chkMt, $chkUvc, $chkHub, $chkBeta, $chkShowFixed, $cmbDrive)) {
    $c.Enabled = -not $Busy
  }
  [System.Windows.Forms.Application]::DoEvents()
}

function Confirm-Flash {
  param([int]$DiskNumber, [string]$IsoPath)
  $disk = Assert-SafeFlashTarget -DiskNumber $DiskNumber -AllowFixedDisks:$chkShowFixed.Checked
  $letters = @(
    Get-Partition -DiskNumber $DiskNumber -ErrorAction SilentlyContinue |
      Where-Object { $_.DriveLetter } |
      ForEach-Object { "$($_.DriveLetter):" }
  ) -join ', '
  $sizeGb = [math]::Round($disk.Size / 1GB, 1)
  $msg = @"
This will ERASE the whole disk and write the ISO.

Disk $($disk.Number): $($disk.FriendlyName)
Size: $sizeGb GB ($($disk.BusType))
Letters: $letters
ISO: $IsoPath

Continue?
"@
  $r = [System.Windows.Forms.MessageBox]::Show(
    $msg,
    'Confirm USB flash',
    'YesNo',
    'Warning',
    [System.Windows.Forms.MessageBoxDefaultButton]::Button2
  )
  if ($r -ne [System.Windows.Forms.DialogResult]::Yes) {
    return $false
  }

  if ($disk.BusType -notin @('USB', 'SD', 'Multi-Media')) {
    $r2 = [System.Windows.Forms.MessageBox]::Show(
      "You selected a non-removable disk (BusType=$($disk.BusType)).`n`nThis can wipe a normal hard disk/SSD.`n`nClick YES only if this is intentional.",
      'Second confirmation (advanced disk)',
      'YesNo',
      'Warning',
      [System.Windows.Forms.MessageBoxDefaultButton]::Button2
    )
    return ($r2 -eq [System.Windows.Forms.DialogResult]::Yes)
  }
  return $true
}

function Invoke-LoggedFlash {
  param([string]$IsoPath, [int]$DiskNumber)
  if (-not (Test-IsAdministrator)) {
    $flashErrorLog = Join-Path $env:TEMP 'autodarts-flash-error.log'
    if (Test-Path -LiteralPath $flashErrorLog) {
      Remove-Item -LiteralPath $flashErrorLog -Force -ErrorAction SilentlyContinue
    }
    $argList = @(
      '-NoProfile', '-ExecutionPolicy', 'Bypass',
      '-File', $buildScript,
      '-SkipBuild',
      '-FlashDrive', "$DiskNumber",
      '-ErrorLogPath', $flashErrorLog
    )
    if ($chkShowFixed.Checked) {
      $argList += '-AllowFixedDisks'
    }
    Add-LogLine 'requesting administrator rights for USB write…'
    $p = Start-Process -FilePath 'powershell.exe' -Verb RunAs -ArgumentList $argList -Wait -PassThru
    if ($null -eq $p -or $p.ExitCode -ne 0) {
      $code = if ($p) { $p.ExitCode } else { 'cancelled' }
      $details = ''
      if (Test-Path -LiteralPath $flashErrorLog) {
        $details = (Get-Content -LiteralPath $flashErrorLog -Raw)
      }
      if ($details) {
        throw ("elevated flash exited with code {0}.`n`n{1}" -f $code, $details.Trim())
      }
      throw "elevated flash exited with code $code"
    }
    Add-LogLine 'flash finished'
    return
  }
  Write-IsoToDisk -IsoPath $IsoPath -DiskNumber $DiskNumber -AllowFixedDisks:$chkShowFixed.Checked
}

function Invoke-BuildAction {
  Set-Busy $true
  try {
    Add-LogLine 'starting build…'
    $repo = $txtRepo.Text.Trim()
    if (-not $repo) { $repo = 'https://github.com/dartflight-labs/ad-kiosk.git' }
    $out = Build-AutodartsIso `
      -Ax900:$chkAx.Checked `
      -Mt7601u:$chkMt.Checked `
      -Beta:$chkBeta.Checked `
      -Uvc:$chkUvc.Checked `
      -DartsHub:$chkHub.Checked `
      -RepoUrl $repo
    Add-LogLine "done: $out"
    return $out
  }
  finally {
    Set-Busy $false
  }
}

function Invoke-FlashAction {
  param([Parameter(Mandatory)][string]$IsoPath)

  $n = Get-SelectedDiskNumber
  if ($n -lt 0) {
    [System.Windows.Forms.MessageBox]::Show(
      'Pick a USB disk first.',
      'Flash USB',
      'OK',
      'Information'
    ) | Out-Null
    return $false
  }
  if (-not (Confirm-Flash -DiskNumber $n -IsoPath $IsoPath)) {
    Add-LogLine 'flash cancelled'
    return $false
  }
  Set-Busy $true
  try {
    Invoke-LoggedFlash -IsoPath $IsoPath -DiskNumber $n
    return $true
  }
  finally {
    Set-Busy $false
    Refresh-Drives
  }
}

$btnRefresh.Add_Click({ Refresh-Drives })
$chkShowFixed.Add_CheckedChanged({ Refresh-Drives })

$btnOpen.Add_Click({
    if (-not (Test-Path -LiteralPath $Script:OutDir)) {
      New-Item -ItemType Directory -Path $Script:OutDir -Force | Out-Null
    }
    Start-Process explorer.exe -ArgumentList $Script:OutDir
  })

$btnBuild.Add_Click({
    try {
      $out = Invoke-BuildAction
      Add-LogLine "done: $out"
      [System.Windows.Forms.MessageBox]::Show(
        "Built:`n$out",
        'Autodarts ISO builder',
        'OK',
        'Information'
      ) | Out-Null
    }
    catch {
      Add-LogLine "ERROR: $_"
      [System.Windows.Forms.MessageBox]::Show(
        "$_",
        'Build failed',
        'OK',
        'Error'
      ) | Out-Null
    }
  })

$btnFlash.Add_Click({
    $iso = Get-LatestIsoPath
    if (-not $iso) {
      [System.Windows.Forms.MessageBox]::Show(
        'No built ISO found. Build one first.',
        'Flash USB',
        'OK',
        'Information'
      ) | Out-Null
      return
    }
    try {
      if (Invoke-FlashAction -IsoPath $iso) {
        [System.Windows.Forms.MessageBox]::Show(
          'USB flash finished.',
          'Autodarts ISO builder',
          'OK',
          'Information'
        ) | Out-Null
      }
    }
    catch {
      Add-LogLine "ERROR: $_"
      [System.Windows.Forms.MessageBox]::Show(
        "$_",
        'Flash failed',
        'OK',
        'Error'
      ) | Out-Null
    }
  })

$btnBoth.Add_Click({
    try {
      $out = Invoke-BuildAction
      Add-LogLine "done: $out"
      if (Invoke-FlashAction -IsoPath $out) {
        [System.Windows.Forms.MessageBox]::Show(
          "Built and flashed:`n$out",
          'Autodarts ISO builder',
          'OK',
          'Information'
        ) | Out-Null
      }
    }
    catch {
      Add-LogLine "ERROR: $_"
      [System.Windows.Forms.MessageBox]::Show(
        "$_",
        'Build and flash failed',
        'OK',
        'Error'
      ) | Out-Null
    }
  })

Add-LogLine "repo: $Script:RepoDir"
Add-LogLine 'Startup flow: existing ISO asks for flash, otherwise a new ISO build starts.'
Refresh-Drives
if ($cmbDrive.Items.Count -eq 2) {
  $cmbDrive.SelectedIndex = 1
}

$startupIso = Get-LatestIsoPath
if ($startupIso) {
  Add-LogLine "found current ISO: $startupIso"
  $ask = [System.Windows.Forms.MessageBox]::Show(
    "An ISO for the current pin already exists:`n$startupIso`n`nWrite it to USB now?",
    'Autodarts ISO builder',
    'YesNo',
    'Question'
  )
  if ($ask -eq [System.Windows.Forms.DialogResult]::Yes) {
    try {
      if (Invoke-FlashAction -IsoPath $startupIso) {
        [System.Windows.Forms.MessageBox]::Show(
          'USB flash finished.',
          'Autodarts ISO builder',
          'OK',
          'Information'
        ) | Out-Null
      }
    }
    catch {
      Add-LogLine "ERROR: $_"
      [System.Windows.Forms.MessageBox]::Show(
        "$_",
        'Flash failed',
        'OK',
        'Error'
      ) | Out-Null
    }
  }
}
else {
  Add-LogLine 'no current ISO found for pinned netinst; starting a new build'
  try {
    $newIso = Invoke-BuildAction
    [System.Windows.Forms.MessageBox]::Show(
      "Built:`n$newIso",
      'Autodarts ISO builder',
      'OK',
      'Information'
    ) | Out-Null
  }
  catch {
    Add-LogLine "ERROR: $_"
    [System.Windows.Forms.MessageBox]::Show(
      "$_",
      'Build failed',
      'OK',
      'Error'
    ) | Out-Null
  }
}

[void]$form.ShowDialog()
