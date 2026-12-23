# Pure ASCII installer for Arcade Neon (Theme + Mascot Mod) on Google Antigravity (Windows)
[CmdletBinding()]
param(
  [string]$TargetDir = (Join-Path $env:USERPROFILE '.gemini\config\plugins\arcade-neon-theme'),
  [string]$RepoOwner = 'PE5CY',
  [string]$RepoName  = 'arcade-neon-theme',
  [string]$Branch    = 'main',
  [string]$GitHubToken = ''
)

$ErrorActionPreference = 'Stop'

function Stop-RunningMascotWatcher {
  try {
    $procs = Get-CimInstance Win32_Process -Filter "Name = 'powershell.exe' OR Name = 'pwsh.exe'" -ErrorAction SilentlyContinue |
      Where-Object { $_.CommandLine -and ($_.CommandLine -like '*arcade-typing-watcher.ps1*') }
    foreach ($p in $procs) {
      Stop-Process -Id $p.ProcessId -Force -ErrorAction SilentlyContinue
    }
  } catch {}
}

$tempRoot = $null
try {
  $localManifest = if ($PSScriptRoot) { Join-Path $PSScriptRoot 'plugin.json' } else { '' }
  $localLib      = if ($PSScriptRoot) { Join-Path $PSScriptRoot 'hooks\arcade-mascot-lib.ps1' } else { '' }

  if ($localManifest -and (Test-Path -LiteralPath $localManifest) -and (Test-Path -LiteralPath $localLib)) {
    $sourceDir = $PSScriptRoot
    Write-Host "[1/4] Usando arquivos locais em: $sourceDir" -ForegroundColor Cyan
  } else {
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    $tempRoot = Join-Path ([System.IO.Path]::GetTempPath()) ('arcade-neon-mod-' + [Guid]::NewGuid().ToString('N').Substring(0, 8))
    [void](New-Item -ItemType Directory -Path $tempRoot -Force)
    $zipPath = Join-Path $tempRoot 'repo.zip'
    $zipUrl  = "https://github.com/$RepoOwner/$RepoName/archive/refs/heads/$Branch.zip"

    Write-Host "[1/4] Baixando mod de $zipUrl ..." -ForegroundColor Cyan
    $headers = @{}
    if ($GitHubToken) {
      $headers['Authorization'] = "Bearer $GitHubToken"
    }
    Invoke-WebRequest -Uri $zipUrl -OutFile $zipPath -Headers $headers -UseBasicParsing

    Expand-Archive -LiteralPath $zipPath -DestinationPath $tempRoot -Force
    $extracted = Get-ChildItem -LiteralPath $tempRoot -Directory | Select-Object -First 1
    if (-not $extracted) {
      throw 'Nao foi possivel localizar a pasta extraida do pacote ZIP.'
    }
    $sourceDir = $extracted.FullName
  }

  Write-Host "[2/4] Encerrando observador anterior (se estiver ativo)..." -ForegroundColor Cyan
  Stop-RunningMascotWatcher

  Write-Host "[3/4] Instalando plugin em: $TargetDir" -ForegroundColor Cyan
  if (-not (Test-Path -LiteralPath $TargetDir)) {
    [void](New-Item -ItemType Directory -Path $TargetDir -Force)
  }

  $srcNormalized = [System.IO.Path]::GetFullPath($sourceDir).TrimEnd('\')
  $dstNormalized = [System.IO.Path]::GetFullPath($TargetDir).TrimEnd('\')

  if ($srcNormalized -ne $dstNormalized) {
    foreach ($file in @('plugin.json', 'hooks.json')) {
      Copy-Item -LiteralPath (Join-Path $sourceDir $file) -Destination (Join-Path $TargetDir $file) -Force
    }
    foreach ($folder in @('assets', 'hooks', 'themes')) {
      $dstFolder = Join-Path $TargetDir $folder
      if (Test-Path -LiteralPath $dstFolder) {
        Remove-Item -LiteralPath $dstFolder -Recurse -Force
      }
      Copy-Item -LiteralPath (Join-Path $sourceDir $folder) -Destination $dstFolder -Recurse -Force
    }
    $dstData = Join-Path $TargetDir 'data'
    if (-not (Test-Path -LiteralPath $dstData)) {
      [void](New-Item -ItemType Directory -Path $dstData -Force)
    }
    Copy-Item -LiteralPath (Join-Path $sourceDir 'data\quotes.json') -Destination (Join-Path $dstData 'quotes.json') -Force
  }

  Get-ChildItem -LiteralPath $TargetDir -Recurse -File -ErrorAction SilentlyContinue |
    Unblock-File -ErrorAction SilentlyContinue

  Write-Host "[4/4] Renderizando SVGs iniciais do mascote..." -ForegroundColor Cyan
  . (Join-Path $TargetDir 'hooks\arcade-mascot-lib.ps1')
  Set-MascotStateAndRender -PluginDir $TargetDir -Mode 'idle' -AiBusy $false

  Write-Host ""
  Write-Host "Mod Arcade Neon (Tema + Mascote) instalado com sucesso!" -ForegroundColor Green
  Write-Host "Como ativar no Antigravity:" -ForegroundColor Yellow
  Write-Host "  1. Abra (ou reinicie) o Antigravity."
  Write-Host "  2. Va em Settings > Appearance > Preset e selecione 'Arcade Neon'"
  Write-Host "     (ou em Plugins > Installed > Arcade Neon (Tema + Mascote) > Apply)."
} finally {
  if ($tempRoot -and (Test-Path -LiteralPath $tempRoot)) {
    Remove-Item -LiteralPath $tempRoot -Recurse -Force -ErrorAction SilentlyContinue
  }
}
