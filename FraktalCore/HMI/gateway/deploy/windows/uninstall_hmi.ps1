$ErrorActionPreference = 'SilentlyContinue'

$installRoot = Join-Path $env:LOCALAPPDATA 'Programs\Fraktal HMI'
$programsRoot = Join-Path ([Environment]::GetFolderPath('Programs')) 'Fraktal HMI'

Get-Process -Name 'fraktal_hmi' |
  Where-Object { $_.Path -like "$installRoot*" } |
  Stop-Process -Force
Remove-Item -LiteralPath $programsRoot -Recurse -Force
Remove-Item -LiteralPath 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\FraktalHMI' -Recurse -Force

# Preserve %APPDATA%\Fraktal\HMI\connection.json: by uninstall time the operator
# has completed the wizard and configured units/languages. A technician may
# remove that data separately.
# The folder is handed over in the environment, never spliced into the
# command text: a quote in a user name must not become PowerShell (H47).
$env:FRAKTAL_UNINSTALL_ROOT = $installRoot
Start-Process -FilePath 'powershell.exe' -WindowStyle Hidden -ArgumentList @(
  '-NoProfile',
  '-Command',
  'Start-Sleep -Milliseconds 500; Remove-Item -LiteralPath $env:FRAKTAL_UNINSTALL_ROOT -Recurse -Force'
)
