$ErrorActionPreference = 'SilentlyContinue'

$installRoot = Join-Path $env:LOCALAPPDATA 'Programs\Fraktal Gateway'
$programsRoot = Join-Path ([Environment]::GetFolderPath('Programs')) 'Fraktal Gateway'
$startupShortcut = Join-Path ([Environment]::GetFolderPath('Startup')) 'Fraktal Gateway.lnk'

$trayExe = Join-Path $installRoot 'fraktal_gateway_tray.exe'
if (Test-Path -LiteralPath $trayExe) {
  Start-Process -FilePath $trayExe -ArgumentList '--stop' -Wait -WindowStyle Hidden
  Start-Sleep -Milliseconds 500
}
Get-Process -Name 'fraktal_gateway_tray' | Stop-Process -Force
Get-Process -Name 'fraktal_gateway' |
  Where-Object { $_.Path -like "$installRoot*" } |
  Stop-Process -Force
Get-Process -Name 'caddy' |
  Where-Object { $_.Path -like "$installRoot*" } |
  Stop-Process -Force
# The host adapter holds its executable open too (M46).
Get-Process -Name 'fraktal_host_adapter' |
  Where-Object { $_.Path -like "$installRoot*" } |
  Stop-Process -Force
Remove-Item -LiteralPath $startupShortcut -Force
Remove-Item -LiteralPath $programsRoot -Recurse -Force
Remove-Item -LiteralPath 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\FraktalGateway' -Recurse -Force

# Preserve %LOCALAPPDATA%\Fraktal\Gateway: it contains the site configuration,
# PKI material, and logs. A technician may remove that data separately.
# The folder is handed over in the environment, never spliced into the
# command text: a quote in a user name must not become PowerShell (H47).
$env:FRAKTAL_UNINSTALL_ROOT = $installRoot
Start-Process -FilePath 'powershell.exe' -WindowStyle Hidden -ArgumentList @(
  '-NoProfile',
  '-Command',
  'Start-Sleep -Milliseconds 500; Remove-Item -LiteralPath $env:FRAKTAL_UNINSTALL_ROOT -Recurse -Force'
)
