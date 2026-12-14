param(
  # Every port an instance's public origin listens on, comma-separated. One
  # rule covers them all because they are the same program, profile, and
  # scope. A string, not [int[]]: through powershell.exe -File, "443,8443"
  # binds as the single number 4438443 (H50).
  [Parameter(Mandatory = $true)]
  [string]$Port,
  [Parameter(Mandatory = $true)]
  [string]$ProgramPath
)

$ErrorActionPreference = 'Stop'
$ports = @()
foreach ($item in ($Port -split ',')) {
  $text = $item.Trim()
  $value = 0
  if ($text -notmatch '^[0-9]{1,5}$' -or
      -not [int]::TryParse($text, [ref]$value) -or
      $value -lt 1 -or $value -gt 65535) {
    throw "Not a TCP port between 1 and 65535: '$text'"
  }
  $ports += $value
}
if ($ports.Count -eq 0) { throw 'No firewall port was given.' }
$ruleName = 'FraktalHmiHttpsProxy'
$displayName = 'Fraktal HMI HTTPS/WSS proxy (local subnet)'

if (-not (Test-Path -LiteralPath $ProgramPath)) {
  throw "The reverse-proxy executable is missing: $ProgramPath"
}

Get-NetFirewallRule -Name $ruleName -ErrorAction SilentlyContinue |
  Remove-NetFirewallRule
New-NetFirewallRule `
  -Name $ruleName `
  -DisplayName $displayName `
  -Description 'Allows authenticated Fraktal Web HMI HTTPS/WSS access from the local subnet only.' `
  -Direction Inbound `
  -Action Allow `
  -Enabled True `
  -Profile Domain,Private `
  -Program $ProgramPath `
  -Protocol TCP `
  -LocalPort $ports `
  -RemoteAddress LocalSubnet | Out-Null
