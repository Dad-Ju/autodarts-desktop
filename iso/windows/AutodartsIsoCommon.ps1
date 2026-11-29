# Shared helpers for the Windows Autodarts ISO builder.
# Dot-sourced by Build-AutodartsIso.ps1 and AutodartsIsoBuilder.ps1.
Set-StrictMode -Version Latest

$Script:WindowsDir = $PSScriptRoot
$Script:IsoDir = Split-Path -Parent $Script:WindowsDir
$Script:RepoDir = Split-Path -Parent $Script:IsoDir
$Script:CacheDir = Join-Path $Script:IsoDir 'cache'
$Script:WorkDir = Join-Path $Script:IsoDir 'work'
$Script:OutDir = Join-Path $Script:IsoDir 'out'
$Script:ToolsDir = Join-Path $Script:WindowsDir 'tools'
$Script:PinPath = Join-Path $Script:IsoDir 'debian-netinst.pin'
$Script:ToolsPinPath = Join-Path $Script:WindowsDir 'tools.pin'
$Script:PatchBoot = Join-Path $Script:IsoDir 'patch-boot.py'
$Script:Preseed = Join-Path $Script:IsoDir 'preseed.cfg'
$Script:UserAgent = 'autodarts-runner'
$Script:XorrisoMode = 'native'
$Script:LogAction = {
  param([string]$Message)
  Write-Host "$(Get-Date -Format 'HH:mm:ss')  $Message"
}

function Write-Log {
  param([string]$Message)
  & $Script:LogAction $Message
}

function Get-PinValue {
  param(
    [Parameter(Mandatory)][string]$Path,
    [Parameter(Mandatory)][string]$Key
  )
  foreach ($line in Get-Content -LiteralPath $Path) {
    $t = $line.Trim()
    if (-not $t -or $t.StartsWith('#')) { continue }
    $eq = $t.IndexOf('=')
    if ($eq -lt 1) { continue }
    if ($t.Substring(0, $eq) -eq $Key) {
      return $t.Substring($eq + 1)
    }
  }
  return $null
}

function Get-FileSha256 {
  param([Parameter(Mandatory)][string]$Path)
  return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
}

function Test-FileSha256 {
  param(
    [Parameter(Mandatory)][string]$Path,
    [Parameter(Mandatory)][string]$Expected
  )
  if (-not (Test-Path -LiteralPath $Path)) { return $false }
  return (Get-FileSha256 -Path $Path) -eq $Expected.ToLowerInvariant()
}

function Invoke-Download {
  param(
    [Parameter(Mandatory)][string]$Uri,
    [Parameter(Mandatory)][string]$OutFile
  )
  $partial = "$OutFile.partial"
  if (Test-Path -LiteralPath $partial) {
    Remove-Item -LiteralPath $partial -Force
  }
  $dir = Split-Path -Parent $OutFile
  if (-not (Test-Path -LiteralPath $dir)) {
    New-Item -ItemType Directory -Path $dir -Force | Out-Null
  }
  Write-Log "downloading $Uri"
  $wc = New-Object System.Net.WebClient
  $wc.Headers['User-Agent'] = $Script:UserAgent
  try {
    $wc.DownloadFile($Uri, $partial)
  }
  finally {
    $wc.Dispose()
  }
  Move-Item -LiteralPath $partial -Destination $OutFile -Force
}

function Find-Python {
  foreach ($name in @('python', 'python3', 'py')) {
    $cmd = Get-Command $name -ErrorAction SilentlyContinue
    if (-not $cmd) { continue }
    if ($name -eq 'py') {
      try {
        & $cmd.Source -3 -c "import sys; assert sys.version_info >= (3, 8)" 2>$null
        if ($LASTEXITCODE -eq 0) {
          return @{ Exe = $cmd.Source; Args = @('-3') }
        }
      }
      catch { }
      continue
    }
    try {
      & $cmd.Source -c "import sys; assert sys.version_info >= (3, 8)" 2>$null
      if ($LASTEXITCODE -eq 0) {
        return @{ Exe = $cmd.Source; Args = @() }
      }
    }
    catch { }
  }
  return $null
}

function Invoke-BootPatchNative {
  param([Parameter(Mandatory)][string]$Root)

  $append = "priority=high preseed/file=/cdrom/preseed.cfg vga=788 initrd=/install.amd/initrd.gz --- quiet"
  $label = @"
label autodarts
    menu label ^Autodarts install
    menu default
    kernel /install.amd/vmlinuz
    append $append

"@

  $isoDir = Join-Path $Root 'isolinux'
  $txt = Join-Path $isoDir 'txt.cfg'
  if (-not (Test-Path -LiteralPath $txt)) {
    throw "isolinux/txt.cfg is missing; this is not the expected netinst layout"
  }

  Get-ChildItem -LiteralPath $isoDir -Filter '*.cfg' | ForEach-Object {
    $content = Get-Content -LiteralPath $_.FullName -Raw
    $content = $content.Replace("menu default`n", "")
    $content = $content.Replace("menu default`r`n", "")
    $content = $content.Replace('timeout 0', 'timeout 20')
    [System.IO.File]::WriteAllText($_.FullName, $content, [System.Text.UTF8Encoding]::new($false))
  }

  $body = Get-Content -LiteralPath $txt -Raw
  if ($body -notmatch 'label autodarts') {
    $body = $label + $body
    [System.IO.File]::WriteAllText($txt, $body, [System.Text.UTF8Encoding]::new($false))
  }

  $grub = Join-Path $Root 'boot\grub\grub.cfg'
  if (-not (Test-Path -LiteralPath $grub)) {
    throw "boot/grub/grub.cfg is missing; this is not the expected netinst layout"
  }
  $grubText = Get-Content -LiteralPath $grub -Raw
  $entry = @"
menuentry 'Autodarts install' {
    linux    /install.amd/vmlinuz priority=high preseed/file=/cdrom/preseed.cfg vga=788 --- quiet
    initrd   /install.amd/initrd.gz
}

"@
  if ($grubText -notmatch 'Autodarts install') {
    $idx = $grubText.IndexOf('menuentry ')
    if ($idx -lt 0) {
      throw 'grub.cfg has no menuentry'
    }
    $grubText = $grubText.Substring(0, $idx) + $entry + $grubText.Substring($idx)
  }
  $grubText = $grubText.Replace('set timeout=0', 'set timeout=2').Replace('set timeout=5', 'set timeout=2')
  if ($grubText -notmatch 'set timeout=') {
    $grubText = "set timeout=2`n" + $grubText
  }
  if ($grubText -notmatch 'set default=') {
    $grubText = "set default=0`n" + $grubText
  }
  [System.IO.File]::WriteAllText($grub, $grubText, [System.Text.UTF8Encoding]::new($false))

  $vmlinuz = Join-Path $Root 'install.amd\vmlinuz'
  $initrd = Join-Path $Root 'install.amd\initrd.gz'
  if (-not (Test-Path -LiteralPath $vmlinuz) -or -not (Test-Path -LiteralPath $initrd)) {
    throw 'install.amd kernel or initrd is missing'
  }
}

function Ensure-Xorriso {
  $file = Get-PinValue -Path $Script:ToolsPinPath -Key 'file'
  $sha = Get-PinValue -Path $Script:ToolsPinPath -Key 'sha256'
  $url = Get-PinValue -Path $Script:ToolsPinPath -Key 'url'
  $mode = Get-PinValue -Path $Script:ToolsPinPath -Key 'mode'
  if (-not $file -or -not $sha -or -not $url) {
    throw "iso/windows/tools.pin is incomplete"
  }
  $exe = Join-Path $Script:ToolsDir $file
  if ($mode -eq 'cygwin_bundle') {
    $zip = Join-Path $Script:ToolsDir 'xorriso-bundle.zip'
    $extractDir = Join-Path $Script:ToolsDir 'xorriso-bundle'
    $need = @($exe, (Join-Path $Script:ToolsDir 'cygwin1.dll'), (Join-Path $Script:ToolsDir 'cygiconv-2.dll'))
    $missing = @($need | Where-Object { -not (Test-Path -LiteralPath $_) })
    if ($missing.Count -gt 0 -or -not (Test-FileSha256 -Path $exe -Expected $sha)) {
      Write-Log "fetching Windows xorriso bundle"
      if ($url -match '\.zip($|\?)') {
        Invoke-Download -Uri $url -OutFile $zip
      }
      else {
        # Default zip source for cygwin bundle mode.
        Invoke-Download -Uri 'https://github.com/PeyTy/xorriso-exe-for-windows/archive/refs/heads/master.zip' -OutFile $zip
      }
      if (Test-Path -LiteralPath $extractDir) {
        Remove-Item -LiteralPath $extractDir -Recurse -Force
      }
      Expand-Archive -LiteralPath $zip -DestinationPath $extractDir -Force
      $bundleRoot = Get-ChildItem -LiteralPath $extractDir -Directory | Select-Object -First 1
      if (-not $bundleRoot) {
        throw 'xorriso bundle extraction failed'
      }
      Copy-Item -LiteralPath (Join-Path $bundleRoot.FullName 'xorriso.exe') -Destination $exe -Force
      Copy-Item -LiteralPath (Join-Path $bundleRoot.FullName 'cygwin1.dll') -Destination (Join-Path $Script:ToolsDir 'cygwin1.dll') -Force
      Copy-Item -LiteralPath (Join-Path $bundleRoot.FullName 'cygiconv-2.dll') -Destination (Join-Path $Script:ToolsDir 'cygiconv-2.dll') -Force
    }
  }
  else {
    if (-not (Test-FileSha256 -Path $exe -Expected $sha)) {
      Write-Log "fetching Windows xorriso"
      Invoke-Download -Uri $url -OutFile $exe
      if (-not (Test-FileSha256 -Path $exe -Expected $sha)) {
        throw "xorriso.exe checksum mismatch after download"
      }
    }
  }
  if (-not (Test-FileSha256 -Path $exe -Expected $sha)) {
    throw "xorriso.exe checksum mismatch after download"
  }
  $Script:XorrisoMode = if ($mode) { $mode } else { 'native' }
  Write-Log "xorriso mode: $Script:XorrisoMode"
  return $exe
}

function Convert-ToXorrisoPath {
  param([Parameter(Mandatory)][string]$Path)
  $norm = $Path.Replace('\', '/')
  if ($Script:XorrisoMode -eq 'cygwin' -or $Script:XorrisoMode -eq 'cygwin_bundle') {
    if ($norm -match '^([A-Za-z]):/(.*)$') {
      $drive = $matches[1].ToLowerInvariant()
      $rest = $matches[2]
      if ($rest) {
        return "/cygdrive/$drive/$rest"
      }
      return "/cygdrive/$drive"
    }
  }
  return $norm
}

function Ensure-Netinst {
  $file = Get-PinValue -Path $Script:PinPath -Key 'file'
  $sha = Get-PinValue -Path $Script:PinPath -Key 'sha256'
  $base = Get-PinValue -Path $Script:PinPath -Key 'url'
  if (-not $file -or -not $sha -or -not $base) {
    throw "iso/debian-netinst.pin is incomplete"
  }

  New-Item -ItemType Directory -Path $Script:CacheDir -Force | Out-Null
  $sums = Join-Path $Script:CacheDir 'SHA256SUMS'
  $isoSrc = Join-Path $Script:CacheDir $file

  Write-Log 'checking published checksums'
  Invoke-Download -Uri "$base/SHA256SUMS" -OutFile $sums
  $wanted = "$sha  $file"
  $found = Get-Content -LiteralPath $sums | Where-Object { $_ -eq $wanted }
  if (-not $found) {
    throw "published SHA256SUMS does not contain the pinned $file; update iso/debian-netinst.pin on purpose if Debian published a new image"
  }

  if (-not (Test-FileSha256 -Path $isoSrc -Expected $sha)) {
    Invoke-Download -Uri "$base/$file" -OutFile $isoSrc
    if (-not (Test-FileSha256 -Path $isoSrc -Expected $sha)) {
      throw "netinst checksum mismatch after download"
    }
  }

  return @{
    File   = $file
    Sha256 = $sha
    Path   = $isoSrc
  }
}

function Invoke-Xorriso {
  param(
    [Parameter(Mandatory)][string]$Exe,
    [Parameter(Mandatory)][string[]]$Arguments
  )
  Write-Log ("xorriso " + ($Arguments -join ' '))
  $oldEap = $ErrorActionPreference
  try {
    $ErrorActionPreference = 'Continue'
    $lines = & $Exe @Arguments 2>&1
    foreach ($line in @($lines)) {
      if ($null -ne $line -and "$line".Length -gt 0) {
        Write-Log "$line"
      }
    }
  }
  finally {
    $ErrorActionPreference = $oldEap
  }
  if ($LASTEXITCODE -ne 0) {
    throw "xorriso failed with exit code $LASTEXITCODE"
  }
}

function Copy-RepoTree {
  param([Parameter(Mandatory)][string]$Dest)
  if (Test-Path -LiteralPath $Dest) {
    Remove-Item -LiteralPath $Dest -Recurse -Force
  }
  New-Item -ItemType Directory -Path $Dest -Force | Out-Null

  $excludeIsoDirs = @('cache', 'work', 'out')
  Get-ChildItem -LiteralPath $Script:RepoDir -Force | ForEach-Object {
    $name = $_.Name
    if ($name -eq '.git') { return }
    if ($_.PSIsContainer -and $name -eq 'iso') {
      $isoDest = Join-Path $Dest 'iso'
      New-Item -ItemType Directory -Path $isoDest -Force | Out-Null
      Get-ChildItem -LiteralPath $_.FullName -Force | ForEach-Object {
        if ($_.PSIsContainer -and ($excludeIsoDirs -contains $_.Name)) { return }
        if ($_.PSIsContainer -and $_.Name -eq 'windows') {
          $winDest = Join-Path $isoDest 'windows'
          New-Item -ItemType Directory -Path $winDest -Force | Out-Null
          Get-ChildItem -LiteralPath $_.FullName -Force | ForEach-Object {
            if ($_.PSIsContainer -and $_.Name -eq 'tools') { return }
            Copy-Item -LiteralPath $_.FullName -Destination (Join-Path $winDest $_.Name) -Recurse -Force
          }
          return
        }
        Copy-Item -LiteralPath $_.FullName -Destination (Join-Path $isoDest $_.Name) -Recurse -Force
      }
      return
    }
    Copy-Item -LiteralPath $_.FullName -Destination (Join-Path $Dest $name) -Recurse -Force
  }
}

function Write-KioskFlags {
  param(
    [Parameter(Mandatory)][string]$Path,
    [bool]$Ax900,
    [bool]$Mt7601u,
    [bool]$Beta,
    [bool]$Uvc,
    [bool]$DartsHub,
    [string]$RepoUrl = 'https://github.com/Dad-Ju/autodarts-desktop.git'
  )
  $lines = New-Object System.Collections.Generic.List[string]
  if (-not [string]::IsNullOrWhiteSpace($RepoUrl)) {
    [void]$lines.Add('--repo-url')
    [void]$lines.Add($RepoUrl.Trim())
  }
  if ($Ax900) { [void]$lines.Add('--ax900') }
  if ($Mt7601u) { [void]$lines.Add('--mt7601u') }
  if ($Beta) { [void]$lines.Add('--beta') }
  if ($Uvc) { [void]$lines.Add('--uvc') }
  if ($DartsHub) { [void]$lines.Add('--darts-hub') }
  $dir = Split-Path -Parent $Path
  if (-not (Test-Path -LiteralPath $dir)) {
    New-Item -ItemType Directory -Path $dir -Force | Out-Null
  }
  # UTF-8 without BOM, LF endings like the Linux builder
  $text = if ($lines.Count) { ($lines -join "`n") + "`n" } else { '' }
  $utf8 = New-Object System.Text.UTF8Encoding $false
  [System.IO.File]::WriteAllText($Path, $text, $utf8)
  Write-Log ("first boot will run setup.sh with: " + ($lines -join ' '))
}

function Write-MbrTemplate {
  param(
    [Parameter(Mandatory)][string]$IsoPath,
    [Parameter(Mandatory)][string]$OutPath
  )
  $fs = [System.IO.File]::Open($IsoPath, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, [System.IO.FileShare]::Read)
  try {
    $buf = New-Object byte[] 432
    $read = $fs.Read($buf, 0, 432)
    if ($read -ne 432) { throw "could not read MBR template from netinst" }
    [System.IO.File]::WriteAllBytes($OutPath, $buf)
  }
  finally {
    $fs.Dispose()
  }
}

function Expand-NetinstIso {
  param(
    [Parameter(Mandatory)][string]$IsoPath,
    [Parameter(Mandatory)][string]$TreePath,
    [Parameter(Mandatory)][string]$XorrisoExe
  )

  try {
    Write-Log 'extracting netinst via Windows ISO mount'
    $img = Mount-DiskImage -ImagePath $IsoPath -PassThru
    try {
      $vol = $img | Get-Volume
      if (-not $vol -or -not $vol.DriveLetter) {
        throw 'mounted ISO has no drive letter'
      }
      $src = ($vol.DriveLetter + ':\')
      & robocopy $src $TreePath /E /R:1 /W:1 /NFL /NDL /NJH /NJS | Out-Null
      $rc = $LASTEXITCODE
      if ($rc -gt 7) {
        throw "robocopy failed with exit code $rc"
      }
      if (Test-Path -LiteralPath (Join-Path $TreePath 'isolinux\txt.cfg')) {
        return
      }
      throw 'mounted copy did not produce expected netinst layout'
    }
    finally {
      Dismount-DiskImage -ImagePath $IsoPath -ErrorAction SilentlyContinue | Out-Null
    }
  }
  catch {
    Write-Log "ISO mount extraction failed: $_"
  }

  Write-Log 'extracting netinst with xorriso fallback'
  $isoX = Convert-ToXorrisoPath -Path $IsoPath
  $destParent = Split-Path -Parent $TreePath
  $destLeaf = Split-Path -Leaf $TreePath
  Push-Location $destParent
  try {
    Invoke-Xorriso -Exe $XorrisoExe -Arguments @(
      '-osirrox', 'on',
      '-error_behavior', 'image_loading', 'best_effort',
      '-indev', $isoX,
      '-extract', '/', $destLeaf
    )
  }
  finally {
    Pop-Location
  }
}

function Build-AutodartsIso {
  param(
    [bool]$Ax900 = $false,
    [bool]$Mt7601u = $false,
    [bool]$Beta = $false,
    [bool]$Uvc = $false,
    [bool]$DartsHub = $false,
    [string]$RepoUrl = 'https://github.com/Dad-Ju/autodarts-desktop.git'
  )

  if (-not (Test-Path -LiteralPath $Script:PinPath)) {
    throw "missing $Script:PinPath"
  }
  if (-not (Test-Path -LiteralPath $Script:PatchBoot)) {
    throw "missing $Script:PatchBoot"
  }
  if (-not (Test-Path -LiteralPath $Script:Preseed)) {
    throw "missing $Script:Preseed"
  }

  $python = Find-Python
  $xorriso = Ensure-Xorriso
  $netinst = Ensure-Netinst

  New-Item -ItemType Directory -Path $Script:WorkDir -Force | Out-Null
  New-Item -ItemType Directory -Path $Script:OutDir -Force | Out-Null

  $tree = Join-Path $Script:WorkDir 'iso'
  if (Test-Path -LiteralPath $tree) {
    Remove-Item -LiteralPath $tree -Recurse -Force
  }
  New-Item -ItemType Directory -Path $tree -Force | Out-Null

  Expand-NetinstIso -IsoPath $netinst.Path -TreePath $tree -XorrisoExe $xorriso

  # Make sure extracted files are writable (xorriso may preserve RO bits).
  Get-ChildItem -LiteralPath $tree -Recurse -Force | ForEach-Object {
    if ($_.Attributes -band [System.IO.FileAttributes]::ReadOnly) {
      $_.Attributes = $_.Attributes -band (-bnot [System.IO.FileAttributes]::ReadOnly)
    }
  }

  Write-Log 'embedding the kiosk'
  $embed = Join-Path $tree 'autodarts-runner'
  Copy-RepoTree -Dest $embed
  Copy-Item -LiteralPath $Script:Preseed -Destination (Join-Path $tree 'preseed.cfg') -Force
  Write-KioskFlags -Path (Join-Path $embed 'iso\kiosk.flags') `
    -Ax900:$Ax900 -Mt7601u:$Mt7601u -Beta:$Beta -Uvc:$Uvc -DartsHub:$DartsHub `
    -RepoUrl $RepoUrl

  Write-Log 'patching boot menus'
  if ($python) {
    Write-Log ("using Python patch helper: " + $python.Exe)
    $pyArgs = @($python.Args + @($Script:PatchBoot, $tree))
    & $python.Exe @pyArgs
    if ($LASTEXITCODE -ne 0) {
      throw "patch-boot.py failed with exit code $LASTEXITCODE"
    }
  }
  else {
    Write-Log 'python not found; using native PowerShell boot patch'
    Invoke-BootPatchNative -Root $tree
  }

  $mbr = Join-Path $Script:WorkDir 'isohdpfx.bin'
  Write-MbrTemplate -IsoPath $netinst.Path -OutPath $mbr

  $isolinuxBin = Join-Path $tree 'isolinux\isolinux.bin'
  $efiImg = Join-Path $tree 'boot\grub\efi.img'
  if (-not (Test-Path -LiteralPath $isolinuxBin) -or -not (Test-Path -LiteralPath $efiImg)) {
    throw 'boot images missing from the extracted netinst'
  }

  $outName = 'autodarts-' + ($netinst.File -replace '^debian-', '')
  $out = Join-Path $Script:OutDir $outName
  if (Test-Path -LiteralPath $out) {
    Remove-Item -LiteralPath $out -Force
  }

  $volid = 'AUTODARTS138'
  $outX = Convert-ToXorrisoPath -Path $out
  $mbrX = Convert-ToXorrisoPath -Path $mbr
  $treeX = Convert-ToXorrisoPath -Path $tree
  Write-Log "writing $out"
  $mkisoBase = @(
    '-as', 'mkisofs',
    '-r', '-V', $volid,
    '-o', $outX,
    '-J', '-joliet-long',
    '-c', 'isolinux/boot.cat',
    '-b', 'isolinux/isolinux.bin',
    '-no-emul-boot', '-boot-load-size', '4', '-boot-info-table',
    '-eltorito-alt-boot',
    '-e', 'boot/grub/efi.img',
    '-no-emul-boot'
  )

  try {
    Invoke-Xorriso -Exe $xorriso -Arguments @(
      $mkisoBase +
      @('-isohybrid-mbr', $mbrX, '-isohybrid-gpt-basdat', $treeX)
    )
  }
  catch {
    Write-Log "hybrid MBR build failed, retrying without isohybrid flags: $_"
    Invoke-Xorriso -Exe $xorriso -Arguments @($mkisoBase + @($treeX))
  }

  $builtSha = Get-FileSha256 -Path $out
  $sizeMb = [math]::Round((Get-Item -LiteralPath $out).Length / 1MB, 1)
  Write-Log "built $out ($sizeMb MB)"
  Write-Log "sha256 $builtSha"
  return $out
}

function Get-FlashableDisks {
  param([switch]$IncludeFixed)

  $disks = @()
  Get-Disk | Where-Object {
    if ($_.IsSystem -or $_.IsBoot -or $_.IsOffline) { return $false }
    $isRemovableBus = ($_.BusType -eq 'USB' -or $_.BusType -eq 'SD' -or $_.BusType -eq 'Multi-Media')
    if ($isRemovableBus) { return $true }
    if ($IncludeFixed) { return $true }
    return $false
  } | ForEach-Object {
    $letters = @(
      Get-Partition -DiskNumber $_.Number -ErrorAction SilentlyContinue |
        Where-Object { $_.DriveLetter } |
        ForEach-Object { "$($_.DriveLetter):" }
    ) -join ' '
    $sizeGb = [math]::Round($_.Size / 1GB, 1)
    $isFixedLike = ($_.BusType -notin @('USB', 'SD', 'Multi-Media'))
    $disks += [pscustomobject]@{
      Number = $_.Number
      FriendlyName = $_.FriendlyName
      BusType = [string]$_.BusType
      SizeGB = $sizeGb
      Letters = $letters
      IsFixedLike = $isFixedLike
      Label = ("Disk {0}: {1} {2} GB [{3}] {4}{5}" -f $_.Number, $_.FriendlyName, $sizeGb, $_.BusType, $letters, ($(if ($isFixedLike) { '  (advanced)' } else { '' }))).Trim()
    }
  }
  return $disks
}

function Test-IsAdministrator {
  $id = [Security.Principal.WindowsIdentity]::GetCurrent()
  $principal = New-Object Security.Principal.WindowsPrincipal($id)
  return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Assert-SafeFlashTarget {
  param(
    [Parameter(Mandatory)][int]$DiskNumber,
    [switch]$AllowFixedDisks
  )
  $disk = Get-Disk -Number $DiskNumber -ErrorAction Stop
  if ($disk.IsSystem -or $disk.IsBoot) {
    throw "refusing to write to system/boot disk $DiskNumber"
  }
  if (-not $AllowFixedDisks -and $disk.BusType -notin @('USB', 'SD', 'Multi-Media')) {
    throw "disk $DiskNumber bus type $($disk.BusType) is not removable USB/SD"
  }
  $sysDrive = $env:SystemDrive.TrimEnd(':')
  $parts = Get-Partition -DiskNumber $DiskNumber -ErrorAction SilentlyContinue
  foreach ($p in $parts) {
    if ($p.DriveLetter -and ([string]$p.DriveLetter -eq $sysDrive)) {
      throw "refusing to write to the system volume on disk $DiskNumber"
    }
  }
  return $disk
}

function Write-IsoToDisk {
  param(
    [Parameter(Mandatory)][string]$IsoPath,
    [Parameter(Mandatory)][int]$DiskNumber,
    [switch]$AllowFixedDisks
  )

  if (-not (Test-Path -LiteralPath $IsoPath)) {
    throw "ISO not found: $IsoPath"
  }
  if (-not (Test-IsAdministrator)) {
    throw "flashing a USB disk needs an elevated PowerShell (Run as administrator)"
  }

  $disk = Assert-SafeFlashTarget -DiskNumber $DiskNumber -AllowFixedDisks:$AllowFixedDisks
  $letters = @(
    Get-Partition -DiskNumber $DiskNumber -ErrorAction SilentlyContinue |
      Where-Object { $_.DriveLetter } |
      ForEach-Object { "$($_.DriveLetter):" }
  ) -join ', '
  $sizeGb = [math]::Round($disk.Size / 1GB, 1)
  Write-Log ("target Disk {0}: {1} ({2} GB, {3}) {4}" -f $DiskNumber, $disk.FriendlyName, $sizeGb, $disk.BusType, $letters)

  Write-Log 'taking disk offline and clearing partition table'
  try {
    Clear-Disk -Number $DiskNumber -RemoveData -RemoveOEM -Confirm:$false -ErrorAction Stop
  }
  catch {
    $msg = "$_"
    # Fresh lab/VM disks may report "not initialized". Raw write can continue.
    if ($msg -match 'not been initialized') {
      Write-Log "Clear-Disk skipped: disk is not initialized"
    }
    else {
      throw
    }
  }
  Set-Disk -Number $DiskNumber -IsOffline $true

  $isoLen = (Get-Item -LiteralPath $IsoPath).Length
  if ($isoLen -gt $disk.Size) {
    Set-Disk -Number $DiskNumber -IsOffline $false -ErrorAction SilentlyContinue
    throw "ISO ($isoLen bytes) is larger than disk $DiskNumber ($($disk.Size) bytes)"
  }

  $phys = "\\.\PhysicalDrive$DiskNumber"
  Write-Log "writing ISO to $phys"
  $written = [int64]0
  $src = [System.IO.File]::Open($IsoPath, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, [System.IO.FileShare]::Read)
  try {
    $dst = [System.IO.FileStream]::new(
      $phys,
      [System.IO.FileMode]::Open,
      [System.IO.FileAccess]::ReadWrite,
      [System.IO.FileShare]::None,
      1048576,
      [System.IO.FileOptions]::WriteThrough
    )
    try {
      $buf = New-Object byte[] (4 * 1024 * 1024)
      $lastPct = -1
      while (($n = $src.Read($buf, 0, $buf.Length)) -gt 0) {
        $dst.Write($buf, 0, $n)
        $written += $n
        $pct = [int](($written * 100) / $isoLen)
        if ($pct -ne $lastPct -and ($pct % 5 -eq 0)) {
          Write-Log "wrote $pct%"
          $lastPct = $pct
        }
      }
      $dst.Flush()
    }
    finally {
      $dst.Dispose()
    }
  }
  finally {
    $src.Dispose()
    Set-Disk -Number $DiskNumber -IsOffline $false -ErrorAction SilentlyContinue
  }
  Write-Log "flash complete ($written bytes)"
}
