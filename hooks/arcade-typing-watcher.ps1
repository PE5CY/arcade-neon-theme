$ErrorActionPreference = 'SilentlyContinue'

$pluginDir = Split-Path -Parent $PSScriptRoot
$libPath   = Join-Path $PSScriptRoot 'arcade-mascot-lib.ps1'
$modePath  = Join-Path $pluginDir 'data\mascot-mode.json'

if (-not (Test-Path -LiteralPath $libPath)) {
  exit 0
}

$createdNew = $false
$mutex = New-Object System.Threading.Mutex($true, 'Local\ArcadeNeonMascotWatcherV1', [ref]$createdNew)
if (-not $createdNew) {
  try { $mutex.Dispose() } catch {}
  exit 0
}

try {
  . $libPath

  $win32Code = @'
using System;
using System.Runtime.InteropServices;
using System.Text;

public static class MascotWatcherWin32 {
    [StructLayout(LayoutKind.Sequential)]
    public struct LASTINPUTINFO {
        public uint cbSize;
        public uint dwTime;
    }

    [StructLayout(LayoutKind.Sequential)]
    public struct POINT {
        public int X;
        public int Y;
    }

    [DllImport("user32.dll")]
    public static extern bool GetLastInputInfo(ref LASTINPUTINFO plii);

    [DllImport("user32.dll")]
    public static extern bool GetCursorPos(out POINT lpPoint);

    [DllImport("user32.dll")]
    public static extern short GetAsyncKeyState(int vKey);

    [DllImport("user32.dll")]
    public static extern IntPtr GetForegroundWindow();

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    public static extern int GetWindowText(IntPtr hWnd, StringBuilder lpString, int nMaxCount);

    [DllImport("user32.dll")]
    public static extern uint GetWindowThreadProcessId(IntPtr hWnd, out uint lpdwProcessId);
}
'@
  Add-Type -TypeDefinition $win32Code -Language CSharp -ErrorAction Stop

  $selfMtime = (Get-Item -LiteralPath $PSCommandPath).LastWriteTimeUtc
  $libMtime  = (Get-Item -LiteralPath $libPath).LastWriteTimeUtc

  $lii = New-Object MascotWatcherWin32+LASTINPUTINFO
  $lii.cbSize = [uint32][System.Runtime.InteropServices.Marshal]::SizeOf($lii)
  [void][MascotWatcherWin32]::GetLastInputInfo([ref]$lii)
  $prevDwTime = $lii.dwTime

  $pt = New-Object MascotWatcherWin32+POINT
  [void][MascotWatcherWin32]::GetCursorPos([ref]$pt)
  $prevX = $pt.X
  $prevY = $pt.Y

  $state = Read-MascotModeState -ModePath $modePath
  $currentMode = $state.mode
  $aiBusy      = $state.aiBusy
  $stateTicks  = $state.updatedAtTicks
  $lastModeMtime = if (Test-Path -LiteralPath $modePath) { (Get-Item -LiteralPath $modePath).LastWriteTimeUtc } else { [DateTime]::MinValue }

  $stationaryPolls    = 0
  $lastTypingUtc      = [DateTime]::UtcNow
  $pidNameCache       = @{}
  $titleSb            = New-Object System.Text.StringBuilder 256
  $iter               = 0
  $missingHostChecks  = 0

  while ($true) {
    Start-Sleep -Milliseconds 160
    $iter++

    # Periodic health check (~every 5s): reload on script update or exit when Antigravity closes
    if (($iter % 32) -eq 0) {
      if ((-not (Test-Path -LiteralPath $PSCommandPath)) -or (-not (Test-Path -LiteralPath $libPath))) {
        break
      }
      $curSelfMtime = (Get-Item -LiteralPath $PSCommandPath).LastWriteTimeUtc
      $curLibMtime  = (Get-Item -LiteralPath $libPath).LastWriteTimeUtc
      if (($curSelfMtime -ne $selfMtime) -or ($curLibMtime -ne $libMtime)) {
        break
      }

      $agProcs = @(Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.ProcessName -match 'antigravity|language_server' })
      if ($agProcs.Count -eq 0) {
        $missingHostChecks++
        if ($missingHostChecks -ge 2) {
          break
        }
      } else {
        $missingHostChecks = 0
      }

      if ($pidNameCache.Count -gt 120) {
        $pidNameCache.Clear()
      }
    }

    # Sync external state changes written by lifecycle hooks (PreInvocation / Stop / SessionStart)
    if (Test-Path -LiteralPath $modePath) {
      $curModeMtime = (Get-Item -LiteralPath $modePath).LastWriteTimeUtc
      if ($curModeMtime -ne $lastModeMtime) {
        $lastModeMtime = $curModeMtime
        $state       = Read-MascotModeState -ModePath $modePath
        $currentMode = $state.mode
        $aiBusy      = $state.aiBusy
        $stateTicks  = $state.updatedAtTicks
      }
    }

    # Do not override "pensando..." while the AI is actively executing a turn
    if ($aiBusy) {
      $ageMinutes = ([DateTime]::UtcNow.Ticks - $stateTicks) / [double][TimeSpan]::TicksPerMinute
      if ($ageMinutes -lt 20.0) {
        $stationaryPolls = 0
        [void][MascotWatcherWin32]::GetLastInputInfo([ref]$lii)
        $prevDwTime = $lii.dwTime
        [void][MascotWatcherWin32]::GetCursorPos([ref]$pt)
        $prevX = $pt.X
        $prevY = $pt.Y
        continue
      } else {
        # Recover if a turn crashed without firing Stop
        $aiBusy = $false
        Set-MascotStateAndRender -PluginDir $pluginDir -Mode 'idle' -AiBusy $false
        $currentMode = 'idle'
        if (Test-Path -LiteralPath $modePath) {
          $lastModeMtime = (Get-Item -LiteralPath $modePath).LastWriteTimeUtc
        }
      }
    }

    # Check if Antigravity is the active foreground window
    $isAgForeground = $false
    $hwnd = [MascotWatcherWin32]::GetForegroundWindow()
    if ($hwnd -ne [IntPtr]::Zero) {
      $fgPid = [uint32]0
      [void][MascotWatcherWin32]::GetWindowThreadProcessId($hwnd, [ref]$fgPid)
      $null = $titleSb.Clear()
      [void][MascotWatcherWin32]::GetWindowText($hwnd, $titleSb, 256)
      $winTitle = $titleSb.ToString()

      $pName = ''
      if ($fgPid -gt 0) {
        if ($pidNameCache.ContainsKey($fgPid)) {
          $pName = $pidNameCache[$fgPid]
        } else {
          $procObj = Get-Process -Id $fgPid -ErrorAction SilentlyContinue
          if ($procObj) {
            $pName = [string]$procObj.ProcessName
            $pidNameCache[$fgPid] = $pName
          }
        }
      }

      if (($pName -match 'antigravity') -or ($winTitle -match 'Antigravity')) {
        $isAgForeground = $true
      }
    }

    # Sample generic idle tick + cursor coordinates + mouse buttons only (never reads keyboard keys)
    [void][MascotWatcherWin32]::GetLastInputInfo([ref]$lii)
    $dwTime = $lii.dwTime
    [void][MascotWatcherWin32]::GetCursorPos([ref]$pt)
    $cx = $pt.X
    $cy = $pt.Y

    $lmb = [MascotWatcherWin32]::GetAsyncKeyState(0x01)
    $rmb = [MascotWatcherWin32]::GetAsyncKeyState(0x02)
    $mmb = [MascotWatcherWin32]::GetAsyncKeyState(0x04)
    $mouseBtnDown = (($lmb -band 0x8000) -ne 0) -or (($rmb -band 0x8000) -ne 0) -or (($mmb -band 0x8000) -ne 0)

    $mouseMoved   = ($cx -ne $prevX) -or ($cy -ne $prevY)
    $inputChanged = ($dwTime -ne $prevDwTime)

    $prevX      = $cx
    $prevY      = $cy
    $prevDwTime = $dwTime

    if ((-not $isAgForeground) -or $mouseMoved -or $mouseBtnDown) {
      $stationaryPolls = 0
    } else {
      if ($inputChanged) {
        if ($stationaryPolls -ge 1) {
          $lastTypingUtc = [DateTime]::UtcNow
          if ($currentMode -ne 'typing') {
            Set-MascotStateAndRender -PluginDir $pluginDir -Mode 'typing' -AiBusy $false
            $currentMode = 'typing'
            if (Test-Path -LiteralPath $modePath) {
              $lastModeMtime = (Get-Item -LiteralPath $modePath).LastWriteTimeUtc
            }
          }
        }
        $stationaryPolls = [Math]::Min(1000, $stationaryPolls + 1)
      } else {
        $stationaryPolls = [Math]::Min(1000, $stationaryPolls + 1)
      }
    }

    # Return from "matutando..." to idle state (philosophical quotes on Home / 20s dance timer in Chat) after ~6s without typing
    if (($currentMode -eq 'typing') -and (([DateTime]::UtcNow - $lastTypingUtc).TotalSeconds -ge 6.0)) {
      Set-MascotStateAndRender -PluginDir $pluginDir -Mode 'idle' -AiBusy $false
      $currentMode = 'idle'
      if (Test-Path -LiteralPath $modePath) {
        $lastModeMtime = (Get-Item -LiteralPath $modePath).LastWriteTimeUtc
      }
    }
  }
} catch {
  # Exit quietly on unexpected error
} finally {
  if ($createdNew) {
    try { $mutex.ReleaseMutex() } catch {}
  }
  try { $mutex.Dispose() } catch {}
}
