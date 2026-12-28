param(
  # Silent mode: when Components is bound the UI is skipped and the listed
  # components are installed with the supplied endpoints. Escape hatch for
  # Group-Policy/AppLocker hosts where the WinForms UI cannot run, and for
  # scripted deployment.
  # Validated below, not by ValidateSet: powershell -File (install_fraktal.cmd)
  # delivers `HMI,Gateway` as one string.
  [string[]]$Components,
  [string]$HmiEndpoint,
  # Single-gateway shorthand. One gateway process serves one PLC.
  [string]$GatewayEndpoint,
  # One gateway instance per PLC. A repeated field starts the next instance, so
  # one value can carry several (PowerShell refuses a parameter given twice):
  #   name=<label>;endpoint=<uri>;port=<loopback port>;origin=<https://host[:port]>
  #   ;writeroot=<root Unit path[,root Unit path...]>;webuser=<CPU web user>
  # webuser= (s7web:// only) takes its password from FRAKTAL_TIA_WEB_PASSWORD
  # and stores the login sealed for the installing Windows user.
  # Only endpoint is required; name defaults to 'default' then instance2,
  # instance3, …, and port to 8080, 8081, ….
  [string[]]$GatewayInstance,
  # The published root Unit path(s) the BROWSER may command, comma-separated.
  # Omitted = a read-only viewer: the Web HMI displays everything the PLC
  # publishes and the gateway refuses every operator command before it reaches
  # the PLC. Shape follows the gateway's transport - `PneumaticPress` over ADS,
  # `PLC1/MAIN/PneumaticPress` over OPC UA. The native HMI is unaffected, and
  # the PLC re-checks its own release/access gates either way.
  [string]$WriteRoot,
  [switch]$EnableRemoteAccess,
  [string]$PublicOrigin,
  [string]$ProxyUsername = 'fraktal',
  [switch]$ConfigureFirewall,
  [switch]$TrustProxyCaForCurrentUser
)

. (Join-Path $PSScriptRoot 'fraktal_instances.ps1')

# Runs one component's install script synchronously (IExpress deletes the extract
# dir when this wizard exits, so installs must complete before return) and
# returns $true on success. [string]$Output collects a one-line result.
function Invoke-ComponentInstall(
  [string]$Name,
  [string]$Script,
  [string]$Detail,
  [string[]]$Arguments
) {
  $scriptPath = Join-Path $PSScriptRoot $Script
  if (-not (Test-Path -LiteralPath $scriptPath)) {
    Write-WizardLog "[$Name] install script missing: $scriptPath"
    return $false
  }
  Write-WizardLog "[$Name] installing ($Detail) ..."
  # The child runs hidden, so WITHOUT capturing its streams a stall here is
  # invisible: the wizard just sits on "installing ..." forever with no clue
  # which step is blocking. Redirect to files (not pipes — a full pipe buffer
  # would deadlock a hidden child that nobody is draining) and replay them into
  # the wizard log, so the install script's own progress markers are visible.
  #
  # -Unattended stops the child opening Notepad, which would block this wait
  # behind an invisible window.
  $childArgs = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $scriptPath,
    '-Unattended')
  $childArgs += $Arguments
  $outFile = [System.IO.Path]::GetTempFileName()
  $errFile = [System.IO.Path]::GetTempFileName()
  $commandLine = (@($childArgs | ForEach-Object {
        ConvertTo-CommandLineArgument ([string]$_)
      }) -join ' ')
  $proc = Start-Process -FilePath 'powershell.exe' -ArgumentList $commandLine `
    -PassThru -WindowStyle Hidden `
    -RedirectStandardOutput $outFile -RedirectStandardError $errFile

  # Touch .Handle NOW, while the child is still alive. `Start-Process -PassThru`
  # (without -Wait) hands back a Process object that has not cached the native
  # handle; once the child exits, Windows releases it and .ExitCode reads back as
  # $null. That makes a completely successful install report "FAILED (exit )".
  # Reading .Handle forces the object to cache it, keeping .ExitCode valid.
  $null = $proc.Handle

  # Bounded wait. An unbounded one turns any unforeseen stall into a wizard that
  # can never be closed; a timeout degrades that to a reported failure.
  $timedOut = -not $proc.WaitForExit($script:InstallTimeoutMs)
  if ($timedOut) {
    try { $proc.Kill() } catch {}
    try { $proc.WaitForExit(5000) | Out-Null } catch {}
  }

  foreach ($f in @($outFile, $errFile)) {
    if (Test-Path -LiteralPath $f) {
      Get-Content -LiteralPath $f -ErrorAction SilentlyContinue |
        Where-Object { $_ -and $_.Trim() } |
        ForEach-Object { Write-WizardLog "    | $_" }
      Remove-Item -LiteralPath $f -Force -ErrorAction SilentlyContinue
    }
  }

  if ($timedOut) {
    Write-WizardLog ("[$Name] TIMED OUT after " +
      [int]($script:InstallTimeoutMs / 1000) +
      's - the last line above is the step that stalled.')
    return $false
  }
  $exit = $null
  try { $exit = $proc.ExitCode } catch { $exit = $null }
  if ($exit -eq 0) {
    Write-WizardLog "[$Name] done."
    return $true
  }
  if ($null -eq $exit) {
    # Should not happen now the handle is cached. Never render this as a bare
    # "FAILED (exit )" — that reads as a real failure and hides the fact that the
    # install itself may have completed.
    Write-WizardLog "[$Name] FAILED (exit code unavailable - install state unknown)."
  } else {
    Write-WizardLog "[$Name] FAILED (exit $exit)."
  }
  return $false
}

# Per-component install timeout. Generous — an industrial IPC unpacking ~50 MB
# over a slow disk is legitimately slow — but finite, so a stalled step reports
# itself instead of leaving a wizard that can never be closed.
$script:InstallTimeoutMs = 900000  # 15 minutes

$script:LogLines = New-Object System.Collections.Generic.List[string]
function Write-WizardLog([string]$Line) {
  $script:LogLines.Add($line) | Out-Null
  if ($script:progressBox) {
    $script:progressBox.AppendText("$line`r`n")
  } else {
    # Silent -Components mode has no window: the log goes to the console,
    # or a scripted install that fails says nothing about why (L18). Not
    # Write-Output, which would join the caller's return value.
    [Console]::Out.WriteLine($line)
  }
}

function Run-SelectedInstalls(
  [string[]]$Selected,
  [string]$Hmi,
  [object[]]$Instances,
  [bool]$RemoteAccess,
  [string]$RemoteUsername,
  [bool]$OpenFirewall,
  [bool]$TrustLocalProxyCa
) {
  $script:LogLines.Clear()
  $ok = $true
  foreach ($comp in $Selected) {
    if ($comp -eq 'HMI') {
      if (-not (Test-FraktalEndpoint $Hmi)) { Write-WizardLog '[HMI] invalid endpoint.'; $ok = $false; continue }
      $ok = (Invoke-ComponentInstall 'HMI' 'install_hmi.ps1' $Hmi @('-Endpoint', $Hmi)) -and $ok
    } elseif ($comp -eq 'Gateway') {
      $problem = Get-FraktalInstanceSetError $Instances
      if ($problem) { Write-WizardLog "[Gateway] $problem"; $ok = $false; continue }
      if ($RemoteAccess -and $RemoteUsername -notmatch '^[A-Za-z0-9._-]{1,64}$') {
        Write-WizardLog '[Gateway] invalid remote-access username.'
        $ok = $false
        continue
      }
      # CPU web logins entered this session are sealed for this Windows user
      # BEFORE the installer runs, by the packaged gateway itself; they never
      # reach the instances file below.
      $sealed = $true
      foreach ($instance in $Instances) {
        if (-not (Test-FraktalS7WebEndpoint $instance.Endpoint)) { continue }
        if ($instance.PlcLogin) {
          try {
            Save-FraktalPlcLogin (Join-Path $PSScriptRoot 'fraktal_gateway.exe') `
              $instance.Name $instance.PlcLogin.User $instance.PlcLogin.Password | Out-Null
            Write-WizardLog "[Gateway] $($instance.Name): CPU web login stored for $env:USERNAME."
          } catch {
            Write-WizardLog "[Gateway] $($instance.Name): $($_.Exception.Message)"
            $sealed = $false
          }
        } elseif (-not (Test-Path -LiteralPath (Get-FraktalPlcLoginPath $instance.Name))) {
          Write-WizardLog "[Gateway] $($instance.Name): s7web:// needs the CPU web user and password."
          $sealed = $false
        }
      }
      if (-not $sealed) { $ok = $false; continue }
      # The instance set is handed over as a file: a name, a URI, and an origin
      # per instance do not survive nested PowerShell quoting reliably.
      $instancesFile = Join-Path $env:TEMP `
        ('fraktal-instances-' + [guid]::NewGuid().ToString('N') + '.json')
      Write-FraktalInstancesFile $instancesFile $Instances
      try {
        $extra = @('-InstancesFile', $instancesFile)
        if ($RemoteAccess) {
          $extra += @('-EnableRemoteAccess', '-ProxyUsername', $RemoteUsername)
          if ($OpenFirewall) { $extra += '-ConfigureFirewall' }
          if ($TrustLocalProxyCa) { $extra += '-TrustProxyCaForCurrentUser' }
        }
        $detail = ($Instances | ForEach-Object { "$($_.Name)=$($_.Endpoint)@$($_.Port)" }) -join ', '
        $ok = (Invoke-ComponentInstall 'Gateway' 'install_gateway.ps1' $detail $extra) -and $ok
      } finally {
        Remove-Item -LiteralPath $instancesFile -Force -ErrorAction SilentlyContinue
      }
    }
  }
  Write-WizardLog ''
  Write-WizardLog "$(if ($ok) { 'Installation finished.' } else { 'Installation finished with errors — see the lines above.' })"
  return $ok
}

# ---- Silent path -----------------------------------------------------------
if ($PSBoundParameters.ContainsKey('Components')) {
  $Components = @($Components | ForEach-Object { "$_" -split ',' } |
    ForEach-Object { $_.Trim() } | Where-Object { $_ })
  $unknown = @($Components | Where-Object { @('HMI', 'Gateway') -notcontains $_ })
  if ($unknown.Count -gt 0) {
    [Console]::Error.WriteLine("Unknown component: $($unknown -join ', '). Pass -Components HMI and/or Gateway.")
    exit 2
  }
  if ($Components.Count -eq 0) {
    [Console]::Error.WriteLine('No components selected. Pass -Components HMI and/or Gateway.')
    exit 2
  }
  if (-not $HmiEndpoint) { $HmiEndpoint = (Get-LocalAdsEndpoint).Endpoint }
  $instances = @()
  if ($GatewayInstance) {
    $index = 0
    try {
      $specs = @(ConvertFrom-FraktalInstanceSpec $GatewayInstance)
    } catch {
      [Console]::Error.WriteLine($_.Exception.Message)
      exit 2
    }
    foreach ($fields in $specs) {
      $name = if ($fields.ContainsKey('name')) {
        $fields['name']
      } elseif ($index -eq 0) {
        'default'
      } else {
        "instance$($index + 1)"
      }
      $port = 8080 + $index
      if ($fields.ContainsKey('port')) { $port = [int]$fields['port'] }
      $endpoint = if ($fields.ContainsKey('endpoint')) { $fields['endpoint'] } else { $HmiEndpoint }
      $origin = if ($fields.ContainsKey('origin')) { $fields['origin'] } else { '' }
      # writeroot= is what makes the instance commandable; omitting it installs
      # a read-only viewer, exactly as clearing the wizard's checkbox does.
      $roots = if ($fields.ContainsKey('writeroot')) {
        ConvertTo-FraktalBrowseRoots $fields['writeroot']
      } else {
        @()
      }
      $instance = New-FraktalInstance $name $endpoint $port $origin $roots
      # webuser= names the CPU web user of an s7web:// instance; its password
      # comes only from FRAKTAL_TIA_WEB_PASSWORD, never from the command line.
      if ($fields.ContainsKey('webuser')) {
        $webPassword = $env:FRAKTAL_TIA_WEB_PASSWORD
        if (-not $webPassword) {
          [Console]::Error.WriteLine('webuser= needs the password in FRAKTAL_TIA_WEB_PASSWORD.')
          exit 2
        }
        $secure = ConvertTo-SecureString $webPassword -AsPlainText -Force
        $instance.PlcLogin = @{ User = $fields['webuser']; Password = $secure }
      }
      $instances += $instance
      $index++
    }
  } else {
    if (-not $GatewayEndpoint) { $GatewayEndpoint = $HmiEndpoint }
    $instances = @(New-FraktalInstance 'default' $GatewayEndpoint 8080 $PublicOrigin `
      (ConvertTo-FraktalBrowseRoots $WriteRoot))
  }
  if ($EnableRemoteAccess -and
      -not (@($instances | Where-Object { $_.PublicOrigin }).Count)) {
    [Console]::Error.WriteLine('-PublicOrigin (or an origin= field) is required with -EnableRemoteAccess.')
    exit 2
  }
  $ok = Run-SelectedInstalls $Components $HmiEndpoint $instances `
    $EnableRemoteAccess.IsPresent $ProxyUsername `
    $ConfigureFirewall.IsPresent $TrustProxyCaForCurrentUser.IsPresent
  if (-not $ok) { exit 1 }
  exit 0
}

# ---- WinForms wizard -------------------------------------------------------
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
[System.Windows.Forms.Application]::EnableVisualStyles()
try {
  Add-Type -Namespace FraktalSetupNative -Name DpiHelper -MemberDefinition @'
[System.Runtime.InteropServices.DllImport("user32.dll")]
public static extern bool SetProcessDPIAware();
'@ -ErrorAction SilentlyContinue
  [FraktalSetupNative.DpiHelper]::SetProcessDPIAware() | Out-Null
} catch {}

$script:dpiScale = 1.0
try {
  $probeGraphics = [System.Drawing.Graphics]::FromHwnd([IntPtr]::Zero)
  $script:dpiScale = [Math]::Max(1.0, $probeGraphics.DpiX / 96.0)
  $probeGraphics.Dispose()
} catch {
  $script:dpiScale = 1.0
}

function Px([int]$Value) {
  return [int][Math]::Round($Value * $script:dpiScale)
}

function New-Font([float]$SizePt, [System.Drawing.FontStyle]$Style = [System.Drawing.FontStyle]::Regular, [string]$Family = 'Segoe UI') {
  return New-Object System.Drawing.Font($Family, $SizePt, $Style)
}

$cNavy = [System.Drawing.Color]::FromArgb(15, 23, 42)
$cTeal = [System.Drawing.Color]::FromArgb(15, 118, 110)
$cMint = [System.Drawing.Color]::FromArgb(45, 212, 191)
$cMintSoft = [System.Drawing.Color]::FromArgb(240, 253, 250)
$cSurface = [System.Drawing.Color]::FromArgb(248, 250, 252)
$cInfoBg = [System.Drawing.Color]::FromArgb(241, 245, 249)
$cBorder = [System.Drawing.Color]::FromArgb(203, 213, 225)
$cDivider = [System.Drawing.Color]::FromArgb(226, 232, 240)
$cMuted = [System.Drawing.Color]::FromArgb(71, 85, 105)
$cSubtle = [System.Drawing.Color]::FromArgb(100, 116, 139)
$cHeaderSub = [System.Drawing.Color]::FromArgb(203, 213, 225)
$cHeaderDim = [System.Drawing.Color]::FromArgb(100, 116, 139)
$cDanger = [System.Drawing.Color]::FromArgb(185, 28, 28)

$fTitle = New-Font 14 ([System.Drawing.FontStyle]::Bold)
$fSection = New-Font 10.5 ([System.Drawing.FontStyle]::Bold)
$fCardTitle = New-Font 10.5 ([System.Drawing.FontStyle]::Bold)
$fBody = New-Font 9.25 ([System.Drawing.FontStyle]::Regular)
$fBodyBold = New-Font 9.25 ([System.Drawing.FontStyle]::Bold)
$fSmall = New-Font 8.5 ([System.Drawing.FontStyle]::Regular)
$fStep = New-Font 8.5 ([System.Drawing.FontStyle]::Bold)
$fMono = New-Font 8.5 ([System.Drawing.FontStyle]::Regular) 'Consolas'

$script:appIcon = $null
try {
  $iconBmp = New-Object System.Drawing.Bitmap(32, 32)
  $ig = [System.Drawing.Graphics]::FromImage($iconBmp)
  $ig.Clear($cNavy)
  $tileBrush = New-Object System.Drawing.SolidBrush($cMint)
  foreach ($pt in @(@(0,0), @(1,0), @(2,0), @(0,1), @(1,1), @(0,2))) {
    $ig.FillRectangle($tileBrush, 5 + $pt[0] * 8, 5 + $pt[1] * 8, 6, 6)
  }
  $tileBrush.Dispose()
  $ig.Dispose()
  $script:appIcon = [System.Drawing.Icon]::FromHandle($iconBmp.GetHicon())
  $iconBmp.Dispose()
} catch {
  $iconPath = Join-Path $PSScriptRoot 'fraktal.ico'
  if (Test-Path -LiteralPath $iconPath) {
    try { $script:appIcon = New-Object System.Drawing.Icon($iconPath) } catch { $script:appIcon = $null }
  }
}

$installedProxyConfig = Join-Path (Get-FraktalDataRoot) 'proxy\Caddyfile'
$proxyAlreadyConfigured = Test-Path -LiteralPath $installedProxyConfig
# The account an upgrade preserves is the stored one; prefill its user name
# rather than 'fraktal', which may not be it (M47).
$storedProxyUser = $null
$storedCredential = Join-Path (Get-FraktalDataRoot) 'proxy\basic-auth.txt'
try {
  if (Test-Path -LiteralPath $storedCredential) {
    $parts = ((Get-Content -LiteralPath $storedCredential -Raw).Trim()) -split '\s+', 2
    if ($parts.Count -eq 2 -and $parts[1].StartsWith('$argon2id$')) {
      $storedProxyUser = $parts[0]
    }
  }
  if (-not $storedProxyUser -and $proxyAlreadyConfigured) {
    foreach ($line in (Get-Content -LiteralPath $installedProxyConfig)) {
      if ($line -match '^\s*(\S+)\s+(\$argon2id\$\S+)\s*$') {
        $storedProxyUser = $Matches[1]
        break
      }
    }
  }
} catch {
  $storedProxyUser = $null
}
$localAds = Get-LocalAdsEndpoint

# Prefill from the installation on this PC when there is one, so an upgrade
# never asks the operator to retype a working instance set.
$script:instances = New-Object System.Collections.Generic.List[object]
foreach ($installed in (Get-FraktalInstances)) {
  $script:instances.Add((New-FraktalInstance `
    $installed.Name $installed.Endpoint $installed.Port $installed.PublicOrigin `
    $installed.WriteRoots)) | Out-Null
}
if ($script:instances.Count -eq 0) {
  $script:instances.Add((New-FraktalInstance `
    'default' $localAds.Endpoint 8080 (Get-SuggestedPublicOrigin))) | Out-Null
}

function Add-CardPaint([System.Windows.Forms.Control]$Control, [scriptblock]$BorderColorBlock, [int]$Width = 1) {
  $Control.Tag = $BorderColorBlock
  $Control.Add_Paint({
    param($sender, $e)
    $color = & $sender.Tag
    $penWidth = [Math]::Max(1, [int][Math]::Round($Width * $script:dpiScale))
    $pen = New-Object System.Drawing.Pen($color, $penWidth)
    $inset = [int][Math]::Floor($penWidth / 2)
    $e.Graphics.DrawRectangle($pen, $inset, $inset, $sender.ClientSize.Width - $penWidth, $sender.ClientSize.Height - $penWidth)
    $pen.Dispose()
  })
}

$form = New-Object System.Windows.Forms.Form
$form.Text = 'Fraktal Setup'
$form.AutoScaleMode = [System.Windows.Forms.AutoScaleMode]::None
$form.ClientSize = New-Object System.Drawing.Size((Px 760), (Px 675))
$form.StartPosition = 'CenterScreen'
$form.FormBorderStyle = 'FixedDialog'
$form.MaximizeBox = $false
$form.MinimizeBox = $false
$form.BackColor = [System.Drawing.Color]::White
$form.ForeColor = $cNavy
$form.Font = $fBody
if ($script:appIcon) { $form.Icon = $script:appIcon }

# --- Branded header banner ---
$header = New-Object System.Windows.Forms.Panel
$header.Dock = 'Top'
$header.Height = Px 74
$header.BackColor = $cNavy
$header.Add_Paint({
  param($sender, $e)
  $accentH = [Math]::Max(2, (Px 3))
  $brush = New-Object System.Drawing.SolidBrush($cMint)
  $e.Graphics.FillRectangle($brush, 0, $sender.ClientSize.Height - $accentH, $sender.ClientSize.Width, $accentH)
  $brush.Dispose()
})

$headerLogo = New-Object System.Windows.Forms.Panel
$headerLogo.Location = New-Object System.Drawing.Point((Px 24), (Px 17))
$headerLogo.Size = New-Object System.Drawing.Size((Px 38), (Px 38))
$headerLogo.BackColor = $cNavy
$headerLogo.Add_Paint({
  param($sender, $e)
  $e.Graphics.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
  $bg = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(20, 40, 56))
  $e.Graphics.FillRectangle($bg, 0, 0, $sender.ClientSize.Width, $sender.ClientSize.Height)
  $bg.Dispose()
  $tileBrush = New-Object System.Drawing.SolidBrush($cMint)
  $gap = [Math]::Max(2, (Px 3))
  $pad = [Math]::Max(4, (Px 6))
  $cell = [int][Math]::Floor(($sender.ClientSize.Width - 2 * $pad - 2 * $gap) / 3)
  foreach ($pt in @(@(0,0), @(1,0), @(2,0), @(0,1), @(1,1), @(0,2))) {
    $x = $pad + $pt[0] * ($cell + $gap)
    $y = $pad + $pt[1] * ($cell + $gap)
    $e.Graphics.FillRectangle($tileBrush, $x, $y, $cell, $cell)
  }
  $tileBrush.Dispose()
})
$header.Controls.Add($headerLogo)
$titleLeft = Px 74

$headerTitle = New-Object System.Windows.Forms.Label
$headerTitle.Text = 'Fraktal Setup'
$headerTitle.Font = $fTitle
$headerTitle.ForeColor = [System.Drawing.Color]::White
$headerTitle.Location = New-Object System.Drawing.Point($titleLeft, (Px 12))
$headerTitle.Size = New-Object System.Drawing.Size((Px 340), (Px 28))

$headerSubtitle = New-Object System.Windows.Forms.Label
$headerSubtitle.Text = "Choose components to install for $env:USERNAME"
$headerSubtitle.Font = $fSmall
$headerSubtitle.ForeColor = $cHeaderSub
$headerSubtitle.Location = New-Object System.Drawing.Point($titleLeft, (Px 42))
$headerSubtitle.Size = New-Object System.Drawing.Size((Px 410), (Px 20))

$step1Lbl = New-Object System.Windows.Forms.Label
$step1Lbl.Text = '1 Components'
$step1Lbl.Font = $fStep
$step1Lbl.TextAlign = 'MiddleRight'
$step1Lbl.Location = New-Object System.Drawing.Point((Px 468), (Px 24))
$step1Lbl.Size = New-Object System.Drawing.Size((Px 92), (Px 22))

$stepSep1 = New-Object System.Windows.Forms.Label
$stepSep1.Text = [char]0x203A
$stepSep1.Font = $fStep
$stepSep1.ForeColor = $cHeaderDim
$stepSep1.TextAlign = 'MiddleCenter'
$stepSep1.Location = New-Object System.Drawing.Point((Px 560), (Px 24))
$stepSep1.Size = New-Object System.Drawing.Size((Px 14), (Px 22))

$step2Lbl = New-Object System.Windows.Forms.Label
$step2Lbl.Text = '2 Configure'
$step2Lbl.Font = $fStep
$step2Lbl.TextAlign = 'MiddleCenter'
$step2Lbl.Location = New-Object System.Drawing.Point((Px 574), (Px 24))
$step2Lbl.Size = New-Object System.Drawing.Size((Px 84), (Px 22))

$stepSep2 = New-Object System.Windows.Forms.Label
$stepSep2.Text = [char]0x203A
$stepSep2.Font = $fStep
$stepSep2.ForeColor = $cHeaderDim
$stepSep2.TextAlign = 'MiddleCenter'
$stepSep2.Location = New-Object System.Drawing.Point((Px 658), (Px 24))
$stepSep2.Size = New-Object System.Drawing.Size((Px 14), (Px 22))

$step3Lbl = New-Object System.Windows.Forms.Label
$step3Lbl.Text = '3 Install'
$step3Lbl.Font = $fStep
$step3Lbl.TextAlign = 'MiddleLeft'
$step3Lbl.Location = New-Object System.Drawing.Point((Px 674), (Px 24))
$step3Lbl.Size = New-Object System.Drawing.Size((Px 66), (Px 22))

$header.Controls.AddRange(@($headerTitle, $headerSubtitle, $step1Lbl, $stepSep1, $step2Lbl, $stepSep2, $step3Lbl))

# --- Bottom action bar ---
$buttonBar = New-Object System.Windows.Forms.Panel
$buttonBar.Dock = 'Bottom'
$buttonBar.Height = Px 56
$buttonBar.BackColor = $cSurface
$buttonBar.Add_Paint({
  param($sender, $e)
  $pen = New-Object System.Drawing.Pen($cDivider, 1)
  $e.Graphics.DrawLine($pen, 0, 0, $sender.ClientSize.Width, 0)
  $pen.Dispose()
})

$backBtn = New-Object System.Windows.Forms.Button
$backBtn.Text = 'Back'
$backBtn.FlatStyle = 'Flat'
$backBtn.BackColor = [System.Drawing.Color]::White
$backBtn.ForeColor = $cNavy
$backBtn.FlatAppearance.BorderColor = $cBorder
$backBtn.FlatAppearance.BorderSize = 1
$backBtn.Size = New-Object System.Drawing.Size((Px 92), (Px 34))
$backBtn.Location = New-Object System.Drawing.Point((Px 430), (Px 11))

$nextBtn = New-Object System.Windows.Forms.Button
$nextBtn.Text = 'Next'
$nextBtn.FlatStyle = 'Flat'
$nextBtn.BackColor = $cTeal
$nextBtn.ForeColor = [System.Drawing.Color]::White
$nextBtn.Font = $fBodyBold
$nextBtn.FlatAppearance.BorderSize = 0
$nextBtn.Size = New-Object System.Drawing.Size((Px 108), (Px 34))
$nextBtn.Location = New-Object System.Drawing.Point((Px 530), (Px 11))

$cancelBtn = New-Object System.Windows.Forms.Button
$cancelBtn.Text = 'Cancel'
$cancelBtn.FlatStyle = 'Flat'
$cancelBtn.BackColor = [System.Drawing.Color]::White
$cancelBtn.ForeColor = $cNavy
$cancelBtn.FlatAppearance.BorderColor = $cBorder
$cancelBtn.FlatAppearance.BorderSize = 1
$cancelBtn.Size = New-Object System.Drawing.Size((Px 92), (Px 34))
$cancelBtn.Location = New-Object System.Drawing.Point((Px 644), (Px 11))

$buttonBar.Controls.AddRange(@($backBtn, $nextBtn, $cancelBtn))

# --- Page 0: component selection ---
$componentsPage = New-Object System.Windows.Forms.Panel
$componentsPage.Dock = 'Fill'
$componentsPage.BackColor = [System.Drawing.Color]::White

$compTitle = New-Object System.Windows.Forms.Label
$compTitle.Text = 'What would you like to install?'
$compTitle.Font = $fSection
$compTitle.ForeColor = $cNavy
$compTitle.Location = New-Object System.Drawing.Point(0, (Px 2))
$compTitle.Size = New-Object System.Drawing.Size((Px 700), (Px 24))

$intro = New-Object System.Windows.Forms.Label
$intro.Text = 'Select one or both components. Re-run Setup later to add a component, update binaries or adjust gateway instances without losing saved settings.'
$intro.AutoSize = $false
$intro.ForeColor = $cMuted
$intro.Size = New-Object System.Drawing.Size((Px 712), (Px 38))
$intro.Location = New-Object System.Drawing.Point(0, (Px 28))

$hmiCard = New-Object System.Windows.Forms.Panel
$hmiCard.Location = New-Object System.Drawing.Point(0, (Px 78))
$hmiCard.Size = New-Object System.Drawing.Size((Px 712), (Px 128))
$hmiCard.BackColor = $cMintSoft
$hmiCard.Cursor = [System.Windows.Forms.Cursors]::Hand

$hmiCheck = New-Object System.Windows.Forms.CheckBox
$hmiCheck.Text = '  Fraktal HMI  (native Windows desktop application)'
$hmiCheck.Font = $fCardTitle
$hmiCheck.ForeColor = $cNavy
$hmiCheck.BackColor = [System.Drawing.Color]::Transparent
$hmiCheck.Checked = $true
$hmiCheck.Location = New-Object System.Drawing.Point((Px 16), (Px 14))
$hmiCheck.Size = New-Object System.Drawing.Size((Px 676), (Px 26))

$hmiDesc = New-Object System.Windows.Forms.Label
$hmiDesc.Text = 'Connects directly over ADS, OPC UA, Siemens S7 Web API or read-only CIP. Includes the built-in 3-station plant simulation so you can explore every view without a PLC.'
$hmiDesc.ForeColor = $cMuted
$hmiDesc.BackColor = [System.Drawing.Color]::Transparent
$hmiDesc.Location = New-Object System.Drawing.Point((Px 38), (Px 44))
$hmiDesc.Size = New-Object System.Drawing.Size((Px 654), (Px 42))

$hmiMeta = New-Object System.Windows.Forms.Label
$hmiMeta.Text = 'Install folder: %LOCALAPPDATA%\Programs\Fraktal HMI   |   Start Menu shortcut'
$hmiMeta.Font = $fSmall
$hmiMeta.ForeColor = $cSubtle
$hmiMeta.BackColor = [System.Drawing.Color]::Transparent
$hmiMeta.Location = New-Object System.Drawing.Point((Px 38), (Px 92))
$hmiMeta.Size = New-Object System.Drawing.Size((Px 654), (Px 20))

$hmiCard.Controls.AddRange(@($hmiCheck, $hmiDesc, $hmiMeta))
Add-CardPaint $hmiCard { if ($hmiCheck.Checked) { $cTeal } else { $cBorder } } 2
foreach ($ctrl in @($hmiCard, $hmiDesc, $hmiMeta)) {
  $ctrl.Add_Click({ $hmiCheck.Checked = -not $hmiCheck.Checked })
}

$gwCard = New-Object System.Windows.Forms.Panel
$gwCard.Location = New-Object System.Drawing.Point(0, (Px 222))
$gwCard.Size = New-Object System.Drawing.Size((Px 712), (Px 128))
$gwCard.BackColor = $cSurface
$gwCard.Cursor = [System.Windows.Forms.Cursors]::Hand

$gwCheck = New-Object System.Windows.Forms.CheckBox
$gwCheck.Text = '  Fraktal Gateway + Web HMI  (browser access and tray service)'
$gwCheck.Font = $fCardTitle
$gwCheck.ForeColor = $cNavy
$gwCheck.BackColor = [System.Drawing.Color]::Transparent
$gwCheck.Location = New-Object System.Drawing.Point((Px 16), (Px 14))
$gwCheck.Size = New-Object System.Drawing.Size((Px 676), (Px 26))

$gwDesc = New-Object System.Windows.Forms.Label
$gwDesc.Text = 'Serves the Web HMI on loopback (http://127.0.0.1:8080/) and optionally over authenticated LAN HTTPS via Caddy. Supports multiple PLCs from one tray.'
$gwDesc.ForeColor = $cMuted
$gwDesc.BackColor = [System.Drawing.Color]::Transparent
$gwDesc.Location = New-Object System.Drawing.Point((Px 38), (Px 44))
$gwDesc.Size = New-Object System.Drawing.Size((Px 654), (Px 42))

$gwMeta = New-Object System.Windows.Forms.Label
$gwMeta.Text = 'Install folder: %LOCALAPPDATA%\Programs\Fraktal Gateway   |   Tray auto-start'
$gwMeta.Font = $fSmall
$gwMeta.ForeColor = $cSubtle
$gwMeta.BackColor = [System.Drawing.Color]::Transparent
$gwMeta.Location = New-Object System.Drawing.Point((Px 38), (Px 92))
$gwMeta.Size = New-Object System.Drawing.Size((Px 654), (Px 20))

$gwCard.Controls.AddRange(@($gwCheck, $gwDesc, $gwMeta))
Add-CardPaint $gwCard { if ($gwCheck.Checked) { $cTeal } else { $cBorder } } 2
foreach ($ctrl in @($gwCard, $gwDesc, $gwMeta)) {
  $ctrl.Add_Click({ $gwCheck.Checked = -not $gwCheck.Checked })
}

$infoStrip = New-Object System.Windows.Forms.Panel
$infoStrip.Location = New-Object System.Drawing.Point(0, (Px 370))
$infoStrip.Size = New-Object System.Drawing.Size((Px 712), (Px 76))
$infoStrip.BackColor = $cInfoBg
$infoStrip.Add_Paint({
  param($sender, $e)
  $brush = New-Object System.Drawing.SolidBrush($cTeal)
  $e.Graphics.FillRectangle($brush, 0, 0, (Px 4), $sender.ClientSize.Height)
  $brush.Dispose()
})

$infoTitle = New-Object System.Windows.Forms.Label
$infoTitle.Text = "Per-user installation for $env:USERNAME"
$infoTitle.Font = $fBodyBold
$infoTitle.ForeColor = $cNavy
$infoTitle.Location = New-Object System.Drawing.Point((Px 16), (Px 12))
$infoTitle.Size = New-Object System.Drawing.Size((Px 680), (Px 20))

$infoBody = New-Object System.Windows.Forms.Label
$infoBody.Text = 'No administrator privileges are needed unless you enable the optional Windows Firewall rule for remote LAN browsers. Installs preserve existing HMI connection files, gateway instances and certificates.'
$infoBody.Font = $fSmall
$infoBody.ForeColor = $cMuted
$infoBody.Location = New-Object System.Drawing.Point((Px 16), (Px 34))
$infoBody.Size = New-Object System.Drawing.Size((Px 680), (Px 34))

$infoStrip.Controls.AddRange(@($infoTitle, $infoBody))
$componentsPage.Controls.AddRange(@($compTitle, $intro, $hmiCard, $gwCard, $infoStrip))

# --- Page 1: endpoints and gateway instances ---
$endpointsPage = New-Object System.Windows.Forms.Panel
$endpointsPage.Dock = 'Fill'
$endpointsPage.BackColor = [System.Drawing.Color]::White
$endpointsPage.AutoScroll = $true

$hmiEpCard = New-Object System.Windows.Forms.Panel
$hmiEpCard.Location = New-Object System.Drawing.Point(0, (Px 2))
$hmiEpCard.Size = New-Object System.Drawing.Size((Px 712), (Px 108))
$hmiEpCard.BackColor = $cSurface
Add-CardPaint $hmiEpCard { $cDivider } 1

$hmiEpLabel = New-Object System.Windows.Forms.Label
$hmiEpLabel.Text = 'Local PLC endpoint (ads://<AmsNetId>:<port>, opc.tcp://, s7web:// or cip://)'
$hmiEpLabel.Font = $fBodyBold
$hmiEpLabel.ForeColor = $cNavy
$hmiEpLabel.Location = New-Object System.Drawing.Point((Px 14), (Px 10))
$hmiEpLabel.Size = New-Object System.Drawing.Size((Px 684), (Px 20))

$hmiEpBox = New-Object System.Windows.Forms.TextBox
$hmiEpBox.Text = $localAds.Endpoint
$hmiEpBox.Location = New-Object System.Drawing.Point((Px 14), (Px 32))
$hmiEpBox.Size = New-Object System.Drawing.Size((Px 684), (Px 24))

$adsDetectionLabel = New-Object System.Windows.Forms.Label
$adsDetectionLabel.Text = $localAds.Detail
$adsDetectionLabel.Font = $fSmall
$adsDetectionLabel.ForeColor = if ($localAds.Detected) { $cTeal } else { [System.Drawing.Color]::FromArgb(180, 83, 9) }
$adsDetectionLabel.Location = New-Object System.Drawing.Point((Px 14), (Px 60))
$adsDetectionLabel.Size = New-Object System.Drawing.Size((Px 684), (Px 18))

$hmiSimTip = New-Object System.Windows.Forms.Label
$hmiSimTip.Text = 'No PLC yet? Keep this endpoint — the first-run wizard lets you choose Built-in simulation.'
$hmiSimTip.Font = $fSmall
$hmiSimTip.ForeColor = $cSubtle
$hmiSimTip.Location = New-Object System.Drawing.Point((Px 14), (Px 80))
$hmiSimTip.Size = New-Object System.Drawing.Size((Px 684), (Px 18))

$hmiEpCard.Controls.AddRange(@($hmiEpLabel, $hmiEpBox, $adsDetectionLabel, $hmiSimTip))

$gwEpCard = New-Object System.Windows.Forms.Panel
$gwEpCard.Location = New-Object System.Drawing.Point(0, (Px 116))
$gwEpCard.Size = New-Object System.Drawing.Size((Px 712), (Px 194))
$gwEpCard.BackColor = $cSurface
Add-CardPaint $gwEpCard { $cDivider } 1

$gwEpTitle = New-Object System.Windows.Forms.Label
$gwEpTitle.Text = 'Gateway instances (one per PLC)'
$gwEpTitle.Font = $fBodyBold
$gwEpTitle.ForeColor = $cNavy
$gwEpTitle.Location = New-Object System.Drawing.Point((Px 14), (Px 10))
$gwEpTitle.Size = New-Object System.Drawing.Size((Px 260), (Px 22))

$sameEndpointCheck = New-Object System.Windows.Forms.CheckBox
$sameEndpointCheck.Text = 'Use local PLC endpoint for first instance'
$sameEndpointCheck.Font = $fSmall
$sameEndpointCheck.ForeColor = $cMuted
$sameEndpointCheck.Checked = $true
$sameEndpointCheck.Location = New-Object System.Drawing.Point((Px 410), (Px 10))
$sameEndpointCheck.Size = New-Object System.Drawing.Size((Px 292), (Px 22))

$instancesLabel = New-Object System.Windows.Forms.Label
$instancesLabel.Text = 'New instances default to READ-ONLY for browser commands. Click Edit... to set commandable root Units.'
$instancesLabel.Font = $fSmall
$instancesLabel.ForeColor = $cMuted
$instancesLabel.Location = New-Object System.Drawing.Point((Px 14), (Px 32))
$instancesLabel.Size = New-Object System.Drawing.Size((Px 684), (Px 18))

$instancesList = New-Object System.Windows.Forms.ListView
$instancesList.View = 'Details'
$instancesList.FullRowSelect = $true
$instancesList.MultiSelect = $false
$instancesList.HideSelection = $false
$instancesList.BorderStyle = 'FixedSingle'
$instancesList.Location = New-Object System.Drawing.Point((Px 14), (Px 54))
$instancesList.Size = New-Object System.Drawing.Size((Px 684), (Px 94))
$instancesList.Columns.Add('Instance', (Px 86)) | Out-Null
$instancesList.Columns.Add('PLC endpoint', (Px 212)) | Out-Null
$instancesList.Columns.Add('Port', (Px 52)) | Out-Null
$instancesList.Columns.Add('Public HTTPS origin', (Px 190)) | Out-Null
$instancesList.Columns.Add('Commands', (Px 138)) | Out-Null

$addButton = New-Object System.Windows.Forms.Button
$addButton.Text = 'Add PLC...'
$addButton.FlatStyle = 'Flat'
$addButton.BackColor = [System.Drawing.Color]::White
$addButton.FlatAppearance.BorderColor = $cBorder
$addButton.FlatAppearance.BorderSize = 1
$addButton.Location = New-Object System.Drawing.Point((Px 14), (Px 156))
$addButton.Size = New-Object System.Drawing.Size((Px 104), (Px 28))

$editButton = New-Object System.Windows.Forms.Button
$editButton.Text = 'Edit...'
$editButton.FlatStyle = 'Flat'
$editButton.BackColor = [System.Drawing.Color]::White
$editButton.FlatAppearance.BorderColor = $cBorder
$editButton.FlatAppearance.BorderSize = 1
$editButton.Location = New-Object System.Drawing.Point((Px 126), (Px 156))
$editButton.Size = New-Object System.Drawing.Size((Px 104), (Px 28))

$removeButton = New-Object System.Windows.Forms.Button
$removeButton.Text = 'Remove'
$removeButton.FlatStyle = 'Flat'
$removeButton.BackColor = [System.Drawing.Color]::White
$removeButton.FlatAppearance.BorderColor = $cBorder
$removeButton.FlatAppearance.BorderSize = 1
$removeButton.Location = New-Object System.Drawing.Point((Px 238), (Px 156))
$removeButton.Size = New-Object System.Drawing.Size((Px 104), (Px 28))

$gwEpCard.Controls.AddRange(@($gwEpTitle, $sameEndpointCheck, $instancesLabel, $instancesList, $addButton, $editButton, $removeButton))

$remoteCard = New-Object System.Windows.Forms.Panel
$remoteCard.Location = New-Object System.Drawing.Point(0, (Px 318))
$remoteCard.Size = New-Object System.Drawing.Size((Px 712), (Px 188))
$remoteCard.BackColor = $cSurface
Add-CardPaint $remoteCard { $cDivider } 1

$remoteCheck = New-Object System.Windows.Forms.CheckBox
$remoteCheck.Text = if ($proxyAlreadyConfigured) {
  'Secure remote Web HMI is installed (upgrade preserves account and CA)'
} else {
  'Enable secure remote Web HMI (authenticated HTTPS reverse proxy on LAN)'
}
$remoteCheck.Font = $fBodyBold
$remoteCheck.ForeColor = $cNavy
$remoteCheck.Checked = $proxyAlreadyConfigured
$remoteCheck.Enabled = -not $proxyAlreadyConfigured
$remoteCheck.Location = New-Object System.Drawing.Point((Px 14), (Px 10))
$remoteCheck.Size = New-Object System.Drawing.Size((Px 684), (Px 24))

$userLabel = New-Object System.Windows.Forms.Label
$userLabel.Text = 'Remote username:'
$userLabel.Font = $fSmall
$userLabel.ForeColor = $cMuted
$userLabel.Location = New-Object System.Drawing.Point((Px 34), (Px 38))
$userLabel.Size = New-Object System.Drawing.Size((Px 204), (Px 18))
$userBox = New-Object System.Windows.Forms.TextBox
$userBox.Text = if ($storedProxyUser) { $storedProxyUser } else { 'fraktal' }
$userBox.Location = New-Object System.Drawing.Point((Px 34), (Px 58))
$userBox.Size = New-Object System.Drawing.Size((Px 204), (Px 24))

$passwordLabel = New-Object System.Windows.Forms.Label
$passwordLabel.Text = if ($proxyAlreadyConfigured) {
  'New password (blank keeps):'
} else {
  'Password (12+ chars):'
}
$passwordLabel.Font = $fSmall
$passwordLabel.ForeColor = $cMuted
$passwordLabel.Location = New-Object System.Drawing.Point((Px 254), (Px 38))
$passwordLabel.Size = New-Object System.Drawing.Size((Px 214), (Px 18))
$passwordBox = New-Object System.Windows.Forms.TextBox
$passwordBox.UseSystemPasswordChar = $true
$passwordBox.Location = New-Object System.Drawing.Point((Px 254), (Px 58))
$passwordBox.Size = New-Object System.Drawing.Size((Px 214), (Px 24))

$confirmLabel = New-Object System.Windows.Forms.Label
$confirmLabel.Text = 'Confirm password:'
$confirmLabel.Font = $fSmall
$confirmLabel.ForeColor = $cMuted
$confirmLabel.Location = New-Object System.Drawing.Point((Px 484), (Px 38))
$confirmLabel.Size = New-Object System.Drawing.Size((Px 214), (Px 18))
$confirmBox = New-Object System.Windows.Forms.TextBox
$confirmBox.UseSystemPasswordChar = $true
$confirmBox.Location = New-Object System.Drawing.Point((Px 484), (Px 58))
$confirmBox.Size = New-Object System.Drawing.Size((Px 214), (Px 24))

$firewallCheck = New-Object System.Windows.Forms.CheckBox
$firewallCheck.Text = 'Allow HTTPS/WSS from the local subnet in Windows Firewall (requires UAC)'
$firewallCheck.Font = $fSmall
$firewallCheck.Checked = $true
$firewallCheck.Location = New-Object System.Drawing.Point((Px 34), (Px 92))
$firewallCheck.Size = New-Object System.Drawing.Size((Px 664), (Px 22))

$trustCurrentUserCheck = New-Object System.Windows.Forms.CheckBox
$trustCurrentUserCheck.Text = 'Trust this gateway CA for the current Windows user on this PC'
$trustCurrentUserCheck.Font = $fSmall
$trustCurrentUserCheck.Checked = $true
$trustCurrentUserCheck.Location = New-Object System.Drawing.Point((Px 34), (Px 116))
$trustCurrentUserCheck.Size = New-Object System.Drawing.Size((Px 664), (Px 22))

$trustNotice = New-Object System.Windows.Forms.Label
$trustNotice.Text = if ($proxyAlreadyConfigured) {
  'Leave blank to preserve the existing proxy password and CA. Leave unchecked for loopback-only access on http://127.0.0.1:8080/.'
} else {
  'Unchecked uses http://127.0.0.1:8080/ locally without passwords, UAC or CA prompts. Remote PCs must import the exported root CA.'
}
$trustNotice.Font = $fSmall
$trustNotice.ForeColor = $cSubtle
$trustNotice.AutoSize = $false
$trustNotice.Location = New-Object System.Drawing.Point((Px 34), (Px 140))
$trustNotice.Size = New-Object System.Drawing.Size((Px 664), (Px 40))

$remoteCard.Controls.AddRange(@(
  $remoteCheck, $userLabel, $userBox, $passwordLabel, $passwordBox,
  $confirmLabel, $confirmBox, $firewallCheck, $trustCurrentUserCheck, $trustNotice
))

$endpointsPage.Controls.AddRange(@($hmiEpCard, $gwEpCard, $remoteCard))

# --- Page 2: progress ---
$progressPage = New-Object System.Windows.Forms.Panel
$progressPage.Dock = 'Fill'
$progressPage.BackColor = [System.Drawing.Color]::White

$progressCard = New-Object System.Windows.Forms.Panel
$progressCard.Location = New-Object System.Drawing.Point(0, (Px 2))
$progressCard.Size = New-Object System.Drawing.Size((Px 712), (Px 98))
$progressCard.BackColor = $cSurface
Add-CardPaint $progressCard { $cDivider } 1

$progressStatusLabel = New-Object System.Windows.Forms.Label
$progressStatusLabel.Text = 'Installing selected components...'
$progressStatusLabel.Font = $fSection
$progressStatusLabel.ForeColor = $cNavy
$progressStatusLabel.Location = New-Object System.Drawing.Point((Px 16), (Px 14))
$progressStatusLabel.Size = New-Object System.Drawing.Size((Px 680), (Px 24))

$progressDetailLabel = New-Object System.Windows.Forms.Label
$progressDetailLabel.Text = 'Copying binaries and registering shortcuts for the current Windows user.'
$progressDetailLabel.Font = $fSmall
$progressDetailLabel.ForeColor = $cMuted
$progressDetailLabel.Location = New-Object System.Drawing.Point((Px 16), (Px 40))
$progressDetailLabel.Size = New-Object System.Drawing.Size((Px 680), (Px 20))

$progressBar = New-Object System.Windows.Forms.ProgressBar
$progressBar.Style = [System.Windows.Forms.ProgressBarStyle]::Marquee
$progressBar.MarqueeAnimationSpeed = 30
$progressBar.Location = New-Object System.Drawing.Point((Px 16), (Px 66))
$progressBar.Size = New-Object System.Drawing.Size((Px 680), (Px 18))

$progressCard.Controls.AddRange(@($progressStatusLabel, $progressDetailLabel, $progressBar))

$finishActionsPanel = New-Object System.Windows.Forms.Panel
$finishActionsPanel.Location = New-Object System.Drawing.Point(0, (Px 110))
$finishActionsPanel.Size = New-Object System.Drawing.Size((Px 712), (Px 42))
$finishActionsPanel.BackColor = $cMintSoft
$finishActionsPanel.Visible = $false
Add-CardPaint $finishActionsPanel { $cTeal } 1

$launchHmiCheck = New-Object System.Windows.Forms.CheckBox
$launchHmiCheck.Text = 'Launch Fraktal HMI when Setup closes'
$launchHmiCheck.Font = $fBodyBold
$launchHmiCheck.ForeColor = $cNavy
$launchHmiCheck.BackColor = [System.Drawing.Color]::Transparent
$launchHmiCheck.Checked = $true
$launchHmiCheck.Location = New-Object System.Drawing.Point((Px 16), (Px 9))
$launchHmiCheck.Size = New-Object System.Drawing.Size((Px 380), (Px 24))

$openWebBtn = New-Object System.Windows.Forms.Button
$openWebBtn.Text = 'Open Web HMI'
$openWebBtn.FlatStyle = 'Flat'
$openWebBtn.BackColor = [System.Drawing.Color]::White
$openWebBtn.ForeColor = $cTeal
$openWebBtn.Font = $fSmall
$openWebBtn.FlatAppearance.BorderColor = $cTeal
$openWebBtn.FlatAppearance.BorderSize = 1
$openWebBtn.Location = New-Object System.Drawing.Point((Px 554), (Px 7))
$openWebBtn.Size = New-Object System.Drawing.Size((Px 142), (Px 28))
$openWebBtn.Visible = $false

$finishActionsPanel.Controls.AddRange(@($launchHmiCheck, $openWebBtn))

$logLabel = New-Object System.Windows.Forms.Label
$logLabel.Text = 'Setup log'
$logLabel.Font = $fBodyBold
$logLabel.ForeColor = $cNavy
$logLabel.Location = New-Object System.Drawing.Point(0, (Px 162))
$logLabel.Size = New-Object System.Drawing.Size((Px 200), (Px 20))

$script:progressBox = New-Object System.Windows.Forms.TextBox
$script:progressBox.Multiline = $true
$script:progressBox.ReadOnly = $true
$script:progressBox.ScrollBars = 'Vertical'
$script:progressBox.BorderStyle = 'FixedSingle'
$script:progressBox.BackColor = $cSurface
$script:progressBox.ForeColor = $cNavy
$script:progressBox.Font = $fMono
$script:progressBox.Location = New-Object System.Drawing.Point(0, (Px 186))
$script:progressBox.Size = New-Object System.Drawing.Size((Px 712), (Px 322))

$progressPage.Controls.AddRange(@($progressCard, $finishActionsPanel, $logLabel, $script:progressBox))

# --- Content host + page switching ---
$content = New-Object System.Windows.Forms.Panel
$content.Dock = 'Fill'
$content.BackColor = [System.Drawing.Color]::White
$content.Padding = New-Object System.Windows.Forms.Padding((Px 24), (Px 18), (Px 24), (Px 10))
$pages = @($componentsPage, $endpointsPage, $progressPage)
foreach ($p in $pages) { $content.Controls.Add($p) }

$form.Controls.Add($content)
$form.Controls.Add($buttonBar)
$form.Controls.Add($header)

$script:pageIndex = 0
$script:installOk = $false
$script:installedComponents = @()
$script:firstWebUrl = ''

# A modal editor for one instance. Returns the edited copy, or $null on cancel,
# so the caller decides whether to commit it to the list.
function Show-InstanceDialog(
  [string]$Title,
  [object]$Instance,
  [bool]$LockEndpoint
) {
  $dialog = New-Object System.Windows.Forms.Form
  $dialog.Text = $Title
  $dialog.AutoScaleMode = [System.Windows.Forms.AutoScaleMode]::None
  $dialog.ClientSize = New-Object System.Drawing.Size((Px 536), (Px 478))
  $dialog.StartPosition = 'CenterParent'
  $dialog.FormBorderStyle = 'FixedDialog'
  $dialog.MaximizeBox = $false
  $dialog.MinimizeBox = $false
  $dialog.BackColor = [System.Drawing.Color]::White
  $dialog.ForeColor = $cNavy
  $dialog.Font = $fBody
  if ($script:appIcon) { $dialog.Icon = $script:appIcon }

  $nameLabel = New-Object System.Windows.Forms.Label
  $nameLabel.Text = 'Instance name (folder + log):'
  $nameLabel.Font = $fBodyBold
  $nameLabel.Location = New-Object System.Drawing.Point((Px 20), (Px 16))
  $nameLabel.Size = New-Object System.Drawing.Size((Px 240), (Px 20))
  $nameBox = New-Object System.Windows.Forms.TextBox
  $nameBox.Text = $Instance.Name
  $nameBox.Location = New-Object System.Drawing.Point((Px 20), (Px 38))
  $nameBox.Size = New-Object System.Drawing.Size((Px 240), (Px 24))

  $portLabel = New-Object System.Windows.Forms.Label
  $portLabel.Text = 'Loopback port:'
  $portLabel.Font = $fBodyBold
  $portLabel.Location = New-Object System.Drawing.Point((Px 286), (Px 16))
  $portLabel.Size = New-Object System.Drawing.Size((Px 230), (Px 20))
  $portBox = New-Object System.Windows.Forms.TextBox
  $portBox.Text = "$($Instance.Port)"
  $portBox.Location = New-Object System.Drawing.Point((Px 286), (Px 38))
  $portBox.Size = New-Object System.Drawing.Size((Px 110), (Px 24))

  $endpointLabel = New-Object System.Windows.Forms.Label
  $endpointLabel.Text = if ($LockEndpoint) {
    'PLC endpoint (shared with the HMI / local endpoint):'
  } else {
    'PLC endpoint (ads://, opc.tcp://, s7web://<CPU>?pin=<SHA-256> or cip://<host>?slot=0&serial=<hex>):'
  }
  $endpointLabel.Font = $fBodyBold
  $endpointLabel.Location = New-Object System.Drawing.Point((Px 20), (Px 74))
  $endpointLabel.Size = New-Object System.Drawing.Size((Px 496), (Px 20))
  $endpointBox = New-Object System.Windows.Forms.TextBox
  $endpointBox.Text = $Instance.Endpoint
  $endpointBox.Enabled = -not $LockEndpoint
  $endpointBox.Location = New-Object System.Drawing.Point((Px 20), (Px 96))
  $endpointBox.Size = New-Object System.Drawing.Size((Px 496), (Px 24))

  $originLabel = New-Object System.Windows.Forms.Label
  $originLabel.Text = 'Public Web HMI origin (https://<host>[:port]; blank = local only):'
  $originLabel.Font = $fBodyBold
  $originLabel.Location = New-Object System.Drawing.Point((Px 20), (Px 132))
  $originLabel.Size = New-Object System.Drawing.Size((Px 496), (Px 20))
  $originBox = New-Object System.Windows.Forms.TextBox
  $originBox.Text = $Instance.PublicOrigin
  $originBox.Location = New-Object System.Drawing.Point((Px 20), (Px 154))
  $originBox.Size = New-Object System.Drawing.Size((Px 496), (Px 24))

  # The web path's command scope. Deliberately an explicit choice rather than a
  # blank field with a default: an instance with no scope is a viewer, and
  # discovering that from "every command is refused" at commissioning time is
  # exactly the failure this dialog exists to prevent.
  $commandCheck = New-Object System.Windows.Forms.CheckBox
  $commandCheck.Text = 'Allow operator commands from the browser'
  $commandCheck.Font = $fBodyBold
  $commandCheck.Checked = (@($Instance.WriteRoots).Count -gt 0)
  $commandCheck.Location = New-Object System.Drawing.Point((Px 20), (Px 190))
  $commandCheck.Size = New-Object System.Drawing.Size((Px 496), (Px 24))

  $rootLabel = New-Object System.Windows.Forms.Label
  $rootLabel.Text = 'Commandable root Unit path(s), comma-separated:'
  $rootLabel.Location = New-Object System.Drawing.Point((Px 40), (Px 216))
  $rootLabel.Size = New-Object System.Drawing.Size((Px 476), (Px 20))
  $rootBox = New-Object System.Windows.Forms.TextBox
  $rootBox.Text = (@($Instance.WriteRoots) -join ', ')
  $rootBox.Location = New-Object System.Drawing.Point((Px 40), (Px 238))
  $rootBox.Size = New-Object System.Drawing.Size((Px 476), (Px 24))

  $hint = New-Object System.Windows.Forms.Label
  $hint.Text = 'Example root Unit path: Cell (or PneumaticPress) over ADS, PLC1/MAIN/Cell over OPC UA. Unchecked = read-only viewer (native HMI unaffected; the PLC still checks releases and access either way).'
  $hint.Font = $fSmall
  $hint.ForeColor = $cMuted
  $hint.AutoSize = $false
  $hint.Location = New-Object System.Drawing.Point((Px 20), (Px 270))
  $hint.Size = New-Object System.Drawing.Size((Px 496), (Px 52))

  # s7web:// only: the CPU web login, sealed for this Windows user before the
  # installer runs. Blank keeps a login stored by an earlier setup.
  $storedLogin = Test-Path -LiteralPath (Get-FraktalPlcLoginPath $Instance.Name)
  $webUserLabel = New-Object System.Windows.Forms.Label
  $webUserLabel.Text = 'CPU web user (s7web):'
  $webUserLabel.Location = New-Object System.Drawing.Point((Px 20), (Px 332))
  $webUserLabel.Size = New-Object System.Drawing.Size((Px 236), (Px 20))
  $webUserBox = New-Object System.Windows.Forms.TextBox
  if ($Instance.PlcLogin) { $webUserBox.Text = $Instance.PlcLogin.User }
  $webUserBox.Location = New-Object System.Drawing.Point((Px 20), (Px 354))
  $webUserBox.Size = New-Object System.Drawing.Size((Px 236), (Px 24))
  $webPasswordLabel = New-Object System.Windows.Forms.Label
  $webPasswordLabel.Text = if ($storedLogin) {
    'CPU web password (blank keeps):'
  } else {
    'CPU web password:'
  }
  $webPasswordLabel.Location = New-Object System.Drawing.Point((Px 276), (Px 332))
  $webPasswordLabel.Size = New-Object System.Drawing.Size((Px 240), (Px 20))
  $webPasswordBox = New-Object System.Windows.Forms.TextBox
  $webPasswordBox.UseSystemPasswordChar = $true
  $webPasswordBox.Location = New-Object System.Drawing.Point((Px 276), (Px 354))
  $webPasswordBox.Size = New-Object System.Drawing.Size((Px 240), (Px 24))

  $dlgFooter = New-Object System.Windows.Forms.Panel
  $dlgFooter.Dock = 'Bottom'
  $dlgFooter.Height = Px 54
  $dlgFooter.BackColor = $cSurface
  $dlgFooter.Add_Paint({
    param($sender, $e)
    $pen = New-Object System.Drawing.Pen($cDivider, 1)
    $e.Graphics.DrawLine($pen, 0, 0, $sender.ClientSize.Width, 0)
    $pen.Dispose()
  })

  $okBtn = New-Object System.Windows.Forms.Button
  $okBtn.Text = 'OK'
  $okBtn.FlatStyle = 'Flat'
  $okBtn.BackColor = $cTeal
  $okBtn.ForeColor = [System.Drawing.Color]::White
  $okBtn.Font = $fBodyBold
  $okBtn.FlatAppearance.BorderSize = 0
  $okBtn.Size = New-Object System.Drawing.Size((Px 96), (Px 32))
  $okBtn.Location = New-Object System.Drawing.Point((Px 314), (Px 11))
  $cancelDialogBtn = New-Object System.Windows.Forms.Button
  $cancelDialogBtn.Text = 'Cancel'
  $cancelDialogBtn.FlatStyle = 'Flat'
  $cancelDialogBtn.BackColor = [System.Drawing.Color]::White
  $cancelDialogBtn.ForeColor = $cNavy
  $cancelDialogBtn.FlatAppearance.BorderColor = $cBorder
  $cancelDialogBtn.FlatAppearance.BorderSize = 1
  $cancelDialogBtn.Size = New-Object System.Drawing.Size((Px 96), (Px 32))
  $cancelDialogBtn.Location = New-Object System.Drawing.Point((Px 420), (Px 11))
  $cancelDialogBtn.DialogResult = [System.Windows.Forms.DialogResult]::Cancel
  $dlgFooter.Controls.AddRange(@($okBtn, $cancelDialogBtn))

  $syncCommandFields = {
    $rootLabel.Enabled = $commandCheck.Checked
    $rootBox.Enabled = $commandCheck.Checked
  }
  $commandCheck.Add_CheckedChanged($syncCommandFields)
  & $syncCommandFields
  $syncLoginFields = {
    $s7web = Test-FraktalS7WebEndpoint $endpointBox.Text
    foreach ($control in @($webUserLabel, $webUserBox, $webPasswordLabel, $webPasswordBox)) {
      $control.Enabled = $s7web
    }
  }
  $endpointBox.Add_TextChanged($syncLoginFields)
  & $syncLoginFields

  $okBtn.Add_Click({
    if (-not (Test-FraktalInstanceName $nameBox.Text)) {
      [System.Windows.Forms.MessageBox]::Show($dialog,
        'The instance name must be 1-32 letters, digits, dots, underscores, or hyphens.',
        'Invalid instance name', 0, 48)
      return
    }
    if (-not (Test-FraktalEndpoint $endpointBox.Text)) {
      [System.Windows.Forms.MessageBox]::Show($dialog,
        'Enter a valid PLC endpoint, e.g. ads://5.1.2.3.1.1:851 (six dot-separated parts), opc.tcp://192.168.1.20:4840, s7web://192.168.0.1?pin=<SHA-256 fingerprint>, or cip://192.168.1.20?slot=0&serial=601FC87B.',
        'Invalid PLC endpoint', 0, 48)
      return
    }
    if (Test-FraktalS7WebEndpoint $endpointBox.Text) {
      $hasUser = -not [string]::IsNullOrWhiteSpace($webUserBox.Text)
      $hasPassword = $webPasswordBox.Text.Length -gt 0
      $storedUnderName = Test-Path -LiteralPath (Get-FraktalPlcLoginPath $nameBox.Text.Trim())
      $sameInstance = $nameBox.Text.Trim() -eq $Instance.Name -and
        $endpointBox.Text.Trim() -eq $Instance.Endpoint
      $existingLogin = $storedUnderName -or $Instance.PlcLogin
      $unchangedUser = -not $hasUser -or ($Instance.PlcLogin -and $webUserBox.Text.Trim() -ceq $Instance.PlcLogin.User)
      $keeps = $sameInstance -and $existingLogin -and $unchangedUser -and -not $hasPassword
      if (-not $keeps -and -not ($hasUser -and $hasPassword)) {
        [System.Windows.Forms.MessageBox]::Show($dialog,
          'Enter the CPU web user and its password (TIA Portal: CPU properties, Web server, User management). The gateway logs in to the CPU web server with it.',
          'CPU web login required', 0, 48)
        return
      }
    }
    $parsedPort = 0
    if (-not [int]::TryParse($portBox.Text.Trim(), [ref]$parsedPort) -or
        $parsedPort -lt 1 -or $parsedPort -gt 65535) {
      [System.Windows.Forms.MessageBox]::Show($dialog,
        'Enter a loopback port between 1 and 65535, e.g. 8080.',
        'Invalid port', 0, 48)
      return
    }
    if ($originBox.Text.Trim() -and -not (Test-HttpsOrigin $originBox.Text)) {
      [System.Windows.Forms.MessageBox]::Show($dialog,
        'Enter only an HTTPS origin, e.g. https://192.168.100.126 or https://hmi-cell-01.example:8443 — or leave it blank for a local-only instance.',
        'Invalid public Web HMI origin', 0, 48)
      return
    }
    if ($commandCheck.Checked) {
      $roots = ConvertTo-FraktalBrowseRoots $rootBox.Text
      if ($roots.Count -eq 0) {
        [System.Windows.Forms.MessageBox]::Show($dialog,
          'Enter the published root Unit path this instance may command, e.g. Cell over ADS or PLC1/MAIN/Cell over OPC UA — or clear the checkbox to install a read-only viewer.',
          'Command scope required', 0, 48)
        return
      }
      foreach ($root in $roots) {
        if (Test-FraktalBrowseRoot $root) { continue }
        [System.Windows.Forms.MessageBox]::Show($dialog,
          "'$root' is not a valid browse path. Use the published root Unit path, with '/' between segments and no empty, '.' or '..' segment.",
          'Invalid command scope', 0, 48)
        return
      }
    }
    $dialog.DialogResult = [System.Windows.Forms.DialogResult]::OK
    $dialog.Close()
  })

  $dialog.Controls.AddRange(@(
    $nameLabel, $nameBox, $portLabel, $portBox,
    $endpointLabel, $endpointBox, $originLabel, $originBox,
    $commandCheck, $rootLabel, $rootBox, $hint,
    $webUserLabel, $webUserBox, $webPasswordLabel, $webPasswordBox,
    $dlgFooter
  ))
  $dialog.AcceptButton = $okBtn
  $dialog.CancelButton = $cancelDialogBtn
  $result = $dialog.ShowDialog($form)
  if ($result -ne [System.Windows.Forms.DialogResult]::OK) {
    $dialog.Dispose()
    return $null
  }
  $port = 0
  [void][int]::TryParse($portBox.Text.Trim(), [ref]$port)
  $roots = if ($commandCheck.Checked) {
    ConvertTo-FraktalBrowseRoots $rootBox.Text
  } else {
    @()
  }
  $edited = New-FraktalInstance `
    $nameBox.Text.Trim() $endpointBox.Text.Trim() $port $originBox.Text.Trim() $roots
  if (Test-FraktalS7WebEndpoint $edited.Endpoint) {
    if ($webPasswordBox.Text.Length -gt 0) {
      $secure = New-Object System.Security.SecureString
      foreach ($character in $webPasswordBox.Text.ToCharArray()) { $secure.AppendChar($character) }
      $secure.MakeReadOnly()
      $edited.PlcLogin = @{ User = $webUserBox.Text.Trim(); Password = $secure }
    } else {
      $edited.PlcLogin = $Instance.PlcLogin
    }
  }
  $webPasswordBox.Text = ''
  $dialog.Dispose()
  return $edited
}

function Update-InstanceList {
  $selected = if ($instancesList.SelectedIndices.Count -gt 0) {
    $instancesList.SelectedIndices[0]
  } else {
    -1
  }
  $instancesList.BeginUpdate()
  $instancesList.Items.Clear()
  foreach ($instance in $script:instances) {
    $item = New-Object System.Windows.Forms.ListViewItem($instance.Name)
    $item.SubItems.Add($instance.Endpoint) | Out-Null
    $item.SubItems.Add("$($instance.Port)") | Out-Null
    $item.SubItems.Add($(if ($instance.PublicOrigin) { $instance.PublicOrigin } else { '(local only)' })) | Out-Null
    $roots = @($instance.WriteRoots | Where-Object { $_ })
    $item.SubItems.Add($(if ($roots.Count -gt 0) { $roots -join ', ' } else { 'READ-ONLY' })) | Out-Null
    if ($roots.Count -eq 0) {
      # Visible at a glance: a viewer is a legitimate choice, but it must never
      # be a surprise discovered when the first operator command is refused.
      $item.UseItemStyleForSubItems = $false
      $item.SubItems[4].ForeColor = [System.Drawing.Color]::FromArgb(180, 83, 9)
    }
    $instancesList.Items.Add($item) | Out-Null
  }
  $instancesList.EndUpdate()
  if ($instancesList.Items.Count -gt 0) {
    $index = [Math]::Min([Math]::Max($selected, 0), $instancesList.Items.Count - 1)
    $instancesList.Items[$index].Selected = $true
  }
  $removeButton.Enabled = $instancesList.Items.Count -gt 1
  $addButton.Enabled = $instancesList.Items.Count -lt $FraktalMaxInstances
}

function Update-ComponentCards {
  $hmiCard.BackColor = if ($hmiCheck.Checked) { $cMintSoft } else { $cSurface }
  $gwCard.BackColor = if ($gwCheck.Checked) { $cMintSoft } else { $cSurface }
  $hmiCard.Invalidate()
  $gwCard.Invalidate()
}

function Update-RemoteControls {
  $showRemote = $gwCheck.Checked
  $remoteCard.Visible = $showRemote
  $remoteFields = @(
    $userLabel, $userBox,
    $passwordLabel, $passwordBox, $confirmLabel, $confirmBox,
    $firewallCheck, $trustCurrentUserCheck, $trustNotice
  )
  foreach ($control in $remoteFields) {
    $control.Enabled = $showRemote -and $remoteCheck.Checked
  }
}

function Update-EndpointControls {
  $shareEndpoint = $gwCheck.Checked -and $sameEndpointCheck.Checked
  # The shared value is authored once in the HMI/local field, so the first
  # instance follows it and the two persisted endpoints cannot drift.
  if ($shareEndpoint -and $script:instances.Count -gt 0) {
    $script:instances[0].Endpoint = $hmiEpBox.Text.Trim()
    Update-InstanceList
  }

  $showHmiEndpoint = $hmiCheck.Checked -or $shareEndpoint
  $hmiEpCard.Visible = $showHmiEndpoint
  $gwEpCard.Visible = $gwCheck.Checked
  if ($gwEpCard.Visible) {
    $gwTop = if ($hmiEpCard.Visible) { Px 116 } else { Px 2 }
    $gwEpCard.Location = New-Object System.Drawing.Point(0, $gwTop)
    $remoteCard.Location = New-Object System.Drawing.Point(0, ($gwTop + (Px 202)))
  }
}

function Show-Page([int]$Index) {
  for ($i = 0; $i -lt $pages.Count; $i++) { $pages[$i].Visible = ($i -eq $Index) }
  $script:pageIndex = $Index
  $step1Lbl.ForeColor = if ($Index -eq 0) { $cMint } else { $cHeaderSub }
  $step2Lbl.ForeColor = if ($Index -eq 1) { $cMint } elseif ($Index -gt 1) { $cHeaderSub } else { $cHeaderDim }
  $step3Lbl.ForeColor = if ($Index -eq 2) { $cMint } else { $cHeaderDim }
  $backBtn.Visible = ($Index -eq 1)
  $cancelBtn.Visible = ($Index -lt 2)
  if ($Index -eq 0) {
    $headerSubtitle.Text = "Choose components to install for $env:USERNAME"
    $nextBtn.Text = 'Next'
    $nextBtn.Enabled = ($hmiCheck.Checked -or $gwCheck.Checked)
  } elseif ($Index -eq 1) {
    $headerSubtitle.Text = 'Configure PLC endpoints and browser access'
    Update-InstanceList
    Update-EndpointControls
    Update-RemoteControls
    $nextBtn.Text = 'Install'
    $nextBtn.Enabled = $true
  } else {
    $headerSubtitle.Text = "Installing for $env:USERNAME"
    $nextBtn.Text = 'Finish'
    $nextBtn.Enabled = $false
  }
}

function Update-ComponentsNext {
  Update-ComponentCards
  if ($script:pageIndex -eq 0) {
    $nextBtn.Enabled = ($hmiCheck.Checked -or $gwCheck.Checked)
  }
}

$hmiCheck.Add_CheckedChanged({
  Update-ComponentsNext
  Update-EndpointControls
})
$gwCheck.Add_CheckedChanged({
  Update-ComponentsNext
  Update-EndpointControls
  Update-RemoteControls
})
$sameEndpointCheck.Add_CheckedChanged({ Update-EndpointControls })
$hmiEpBox.Add_TextChanged({
  if ($sameEndpointCheck.Checked -and $script:instances.Count -gt 0) {
    $script:instances[0].Endpoint = $hmiEpBox.Text.Trim()
    Update-InstanceList
  }
})
$remoteCheck.Add_CheckedChanged({ Update-RemoteControls })

$addButton.Add_Click({
  $usedPorts = @($script:instances)
  $suggestedPort = Get-FraktalNextFreePort $usedPorts
  $suggestedName = "instance$($script:instances.Count + 1)"
  $candidate = New-FraktalInstance $suggestedName '' $suggestedPort `
    (Get-SuggestedPublicOrigin (8442 + $script:instances.Count))
  $added = Show-InstanceDialog 'Add a PLC' $candidate $false
  if ($null -eq $added) { return }
  $script:instances.Add($added) | Out-Null
  Update-InstanceList
})

$editButton.Add_Click({
  if ($instancesList.SelectedIndices.Count -eq 0) { return }
  $index = $instancesList.SelectedIndices[0]
  $lockEndpoint = ($index -eq 0) -and $sameEndpointCheck.Checked
  $edited = Show-InstanceDialog 'Edit a PLC' $script:instances[$index] $lockEndpoint
  if ($null -eq $edited) { return }
  $script:instances[$index] = $edited
  if ($lockEndpoint) { $hmiEpBox.Text = $edited.Endpoint }
  Update-InstanceList
})

$removeButton.Add_Click({
  if ($instancesList.SelectedIndices.Count -eq 0) { return }
  if ($script:instances.Count -le 1) { return }
  $index = $instancesList.SelectedIndices[0]
  $name = $script:instances[$index].Name
  $answer = [System.Windows.Forms.MessageBox]::Show($form,
    "Remove the gateway instance '$name'? Its arguments file is kept as gateway.args.removed, so nothing is lost, but the tray stops serving that PLC.",
    'Remove instance', 4, 32)
  if ($answer -ne [System.Windows.Forms.DialogResult]::Yes) { return }
  $script:instances.RemoveAt($index)
  Update-InstanceList
})

$instancesList.Add_DoubleClick({ $editButton.PerformClick() })

$openWebBtn.Add_Click({
  if ($script:firstWebUrl) {
    Start-Process $script:firstWebUrl | Out-Null
  }
})

$backBtn.Add_Click({
  if ($script:pageIndex -eq 1) { Show-Page 0 }
})

$nextBtn.Add_Click({
  if ($script:pageIndex -eq 0) {
    Show-Page 1
    return
  }
  if ($script:pageIndex -eq 1) {
    # Validate the visible fields before installing.
    $sharedGatewayEndpoint = $gwCheck.Checked -and $sameEndpointCheck.Checked
    if (($hmiCheck.Checked -or $sharedGatewayEndpoint) -and
        -not (Test-FraktalEndpoint $hmiEpBox.Text)) {
      [System.Windows.Forms.MessageBox]::Show($form,
        'Enter a valid local PLC endpoint, e.g. ads://5.1.2.3.1.1:851 (six dot-separated parts).',
        'Invalid local PLC endpoint', 0, 48)
      return
    }
    if ($sharedGatewayEndpoint -and $script:instances.Count -gt 0) {
      $script:instances[0].Endpoint = $hmiEpBox.Text.Trim()
    }
    if ($gwCheck.Checked) {
      $problem = Get-FraktalInstanceSetError $script:instances
      if (-not $problem) {
        foreach ($instance in $script:instances) {
          if ((Test-FraktalS7WebEndpoint $instance.Endpoint) -and -not $instance.PlcLogin -and
              -not (Test-Path -LiteralPath (Get-FraktalPlcLoginPath $instance.Name) -PathType Leaf)) {
            $problem = "Set the CPU web login for '$($instance.Name)' using Edit Instance."
            break
          }
        }
      }
      if ($problem) {
        [System.Windows.Forms.MessageBox]::Show($form, $problem,
          'Gateway instances', 0, 48)
        return
      }
    }
    if ($gwCheck.Checked -and $remoteCheck.Checked) {
      $published = @($script:instances | Where-Object { $_.PublicOrigin })
      if ($published.Count -eq 0) {
        [System.Windows.Forms.MessageBox]::Show($form,
          'Secure remote access is enabled but no instance has a public HTTPS origin. Give at least one instance an origin, or clear the remote-access option.',
          'No published instance', 0, 48)
        return
      }
      if ($userBox.Text -notmatch '^[A-Za-z0-9._-]{1,64}$') {
        [System.Windows.Forms.MessageBox]::Show($form,
          'The remote-access username must contain 1-64 letters, digits, dots, underscores, or hyphens.',
          'Invalid username', 0, 48)
        return
      }
      # Only the stored account can be kept with blank password fields. That
      # account is what configure_reverse_proxy.ps1 keeps: basic-auth.txt,
      # or a legacy Caddyfile line. Gating on the Caddyfile alone refused a
      # blank password after remote access was turned off and on again.
      $preserveExistingPassword = $null -ne $storedProxyUser -and
        $userBox.Text -ceq $storedProxyUser -and
        [string]::IsNullOrEmpty($passwordBox.Text) -and
        [string]::IsNullOrEmpty($confirmBox.Text)
      if (-not $preserveExistingPassword -and $passwordBox.Text.Length -lt 12) {
        [System.Windows.Forms.MessageBox]::Show($form,
          'Use a remote-access password with at least 12 characters.',
          'Password too short', 0, 48)
        return
      }
      if (-not $preserveExistingPassword -and
          $passwordBox.Text -cne $confirmBox.Text) {
        [System.Windows.Forms.MessageBox]::Show($form,
          'The remote-access passwords do not match.',
          'Password mismatch', 0, 48)
        return
      }
    }
    if ($gwCheck.Checked) {
      # A read-only instance is a supported choice, not an error — but it is
      # confirmed, because the alternative is finding out at commissioning when
      # every operator command is refused with no obvious cause.
      $viewers = @($script:instances |
        Where-Object { @($_.WriteRoots | Where-Object { $_ }).Count -eq 0 })
      if ($viewers.Count -gt 0) {
        $names = ($viewers | ForEach-Object { $_.Name }) -join ', '
        $answer = [System.Windows.Forms.MessageBox]::Show($form,
          "These gateway instances will be READ-ONLY: $names`r`n`r`nThe browser will display everything the PLC publishes, but every operator command - mode changes, start/stop, manual commands - will be refused by the gateway before it reaches the PLC. The native HMI is unaffected.`r`n`r`nInstall them as read-only viewers?",
          'Read-only instances', 4, 32)
        if ($answer -ne [System.Windows.Forms.DialogResult]::Yes) { return }
      }
    }
    $selected = @()
    if ($hmiCheck.Checked) { $selected += 'HMI' }
    if ($gwCheck.Checked) { $selected += 'Gateway' }
    $script:installedComponents = $selected
    $script:firstWebUrl = if ($gwCheck.Checked -and $script:instances.Count -gt 0) {
      "http://127.0.0.1:$($script:instances[0].Port)/"
    } else {
      ''
    }
    $finishActionsPanel.Visible = $false
    $progressBar.Style = [System.Windows.Forms.ProgressBarStyle]::Marquee
    $progressStatusLabel.Text = 'Installing selected components...'
    $progressStatusLabel.ForeColor = $cNavy
    $progressDetailLabel.Text = 'Copying binaries and registering shortcuts for the current Windows user.'
    Show-Page 2
    $form.Refresh()
    if ($gwCheck.Checked -and
        $remoteCheck.Checked -and
        -not [string]::IsNullOrEmpty($passwordBox.Text)) {
      [Environment]::SetEnvironmentVariable(
        'FRAKTAL_PROXY_PASSWORD',
        $passwordBox.Text,
        [EnvironmentVariableTarget]::Process
      )
    }
    try {
      $script:installOk = Run-SelectedInstalls `
        $selected `
        $hmiEpBox.Text `
        $script:instances.ToArray() `
        ($gwCheck.Checked -and $remoteCheck.Checked) `
        $userBox.Text `
        $firewallCheck.Checked `
        $trustCurrentUserCheck.Checked
    } finally {
      [Environment]::SetEnvironmentVariable(
        'FRAKTAL_PROXY_PASSWORD',
        $null,
        [EnvironmentVariableTarget]::Process
      )
      $passwordBox.Clear()
      $confirmBox.Clear()
    }
    $progressBar.Style = [System.Windows.Forms.ProgressBarStyle]::Continuous
    $progressBar.Minimum = 0
    $progressBar.Maximum = 100
    $progressBar.Value = if ($script:installOk) { 100 } else { 0 }
    if ($script:installOk) {
      $headerSubtitle.Text = 'Installation complete'
      $progressStatusLabel.Text = 'Installation complete'
      $progressStatusLabel.ForeColor = $cTeal
      $progressDetailLabel.Text = 'Selected components were installed cleanly for the current Windows user.'
      $showLaunchHmi = ($selected -contains 'HMI')
      $showOpenWeb = ($selected -contains 'Gateway') -and [bool]$script:firstWebUrl
      $finishActionsPanel.Visible = $showLaunchHmi -or $showOpenWeb
      $launchHmiCheck.Visible = $showLaunchHmi
      $launchHmiCheck.Checked = $showLaunchHmi
      $openWebBtn.Visible = $showOpenWeb
    } else {
      $headerSubtitle.Text = 'Installation finished with errors'
      $progressStatusLabel.Text = 'Installation finished with errors'
      $progressStatusLabel.ForeColor = $cDanger
      $progressDetailLabel.Text = 'Inspect the setup log below for the step that failed.'
    }
    $nextBtn.Enabled = $true
    return
  }
  if ($script:pageIndex -eq 2) {
    if ($script:installOk -and $launchHmiCheck.Visible -and $launchHmiCheck.Checked) {
      $hmiDir = Join-Path $env:LOCALAPPDATA 'Programs\Fraktal HMI'
      $hmiExe = Join-Path $hmiDir 'fraktal_hmi.exe'
      if (Test-Path -LiteralPath $hmiExe) {
        Start-Process -FilePath $hmiExe -WorkingDirectory $hmiDir | Out-Null
      }
    }
    $form.DialogResult = [System.Windows.Forms.DialogResult]::OK
    $form.Close()
  }
})

$cancelBtn.Add_Click({ $form.Close() })

$form.Add_Load({ Show-Page 0 })
[void]$form.ShowDialog()
