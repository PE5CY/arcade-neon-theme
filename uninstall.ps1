# Pure ASCII uninstaller for Arcade Neon (Theme + Mascot Mod) on Google Antigravity (Windows)
[CmdletBinding()]
param(
  [string]$TargetDir = (Join-Path $env:USERPROFILE '.gemini\config\plugins\arcade-neon-theme')
)

$ErrorActionPreference = 'Stop'

try {
  $procs = Get-CimInstance Win32_Process -Filter "Name = 'powershell.exe' OR Name = 'pwsh.exe'" -ErrorAction SilentlyContinue |
    Where-Object { $_.CommandLine -and ($_.CommandLine -like '*arcade-typing-watcher.ps1*') }
  foreach ($p in $procs) {
    Stop-Process -Id $p.ProcessId -Force -ErrorAction SilentlyContinue
  }
} catch {}

if (Test-Path -LiteralPath $TargetDir) {
  Remove-Item -LiteralPath $TargetDir -Recurse -Force
  Write-Host "Plugin removido de: $TargetDir" -ForegroundColor Green
  Write-Host "Se o tema Arcade Neon estava ativo, volte para 'Default' em Settings > Appearance > Preset." -ForegroundColor Yellow
} else {
  Write-Host "Nenhuma instalacao encontrada em: $TargetDir" -ForegroundColor Cyan
}
