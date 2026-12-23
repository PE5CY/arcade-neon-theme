$ErrorActionPreference = 'Stop'
[Console]::InputEncoding  = [System.Text.UTF8Encoding]::new($false)
[Console]::OutputEncoding = [System.Text.UTF8Encoding]::new($false)

function Start-MascotTypingWatcherIfNeeded {
  param([string]$PluginDir)

  $watcherScript = Join-Path $PluginDir 'hooks\arcade-typing-watcher.ps1'
  if (-not (Test-Path -LiteralPath $watcherScript)) { return }

  $existing = $null
  $alreadyRunning = $false
  try {
    $alreadyRunning = [System.Threading.Mutex]::TryOpenExisting('Local\ArcadeNeonMascotWatcherV1', [ref]$existing)
  } catch {
    $alreadyRunning = $false
  } finally {
    if ($null -ne $existing) {
      try { $existing.Dispose() } catch {}
    }
  }

  if ($alreadyRunning) { return }

  $launcherCode = @'
using System;
using System.Runtime.InteropServices;

public static class MascotDetachedLauncher {
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    public struct STARTUPINFO {
        public int cb;
        public string lpReserved;
        public string lpDesktop;
        public string lpTitle;
        public int dwX;
        public int dwY;
        public int dwXSize;
        public int dwYSize;
        public int dwXCountChars;
        public int dwYCountChars;
        public int dwFillAttribute;
        public int dwFlags;
        public short wShowWindow;
        public short cbReserved2;
        public IntPtr lpReserved2;
        public IntPtr hStdInput;
        public IntPtr hStdOutput;
        public IntPtr hStdError;
    }

    [StructLayout(LayoutKind.Sequential)]
    public struct PROCESS_INFORMATION {
        public IntPtr hProcess;
        public IntPtr hThread;
        public int dwProcessId;
        public int dwThreadId;
    }

    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    public static extern bool CreateProcess(
        string lpApplicationName,
        string lpCommandLine,
        IntPtr lpProcessAttributes,
        IntPtr lpThreadAttributes,
        bool bInheritHandles,
        uint dwCreationFlags,
        IntPtr lpEnvironment,
        string lpCurrentDirectory,
        ref STARTUPINFO lpStartupInfo,
        out PROCESS_INFORMATION lpProcessInformation
    );

    [DllImport("kernel32.dll")]
    public static extern bool CloseHandle(IntPtr hObject);

    public static bool SpawnHidden(string cmdLine, string workDir) {
        STARTUPINFO si = new STARTUPINFO();
        si.cb = Marshal.SizeOf(si);
        PROCESS_INFORMATION pi;
        // CREATE_NO_WINDOW (0x08000000) | CREATE_BREAKAWAY_FROM_JOB (0x01000000), bInheritHandles = false
        uint flags = 0x08000000u | 0x01000000u;
        bool ok = CreateProcess(null, cmdLine, IntPtr.Zero, IntPtr.Zero, false, flags, IntPtr.Zero, workDir, ref si, out pi);
        if (!ok) {
            flags = 0x08000000u;
            ok = CreateProcess(null, cmdLine, IntPtr.Zero, IntPtr.Zero, false, flags, IntPtr.Zero, workDir, ref si, out pi);
        }
        if (!ok) return false;
        CloseHandle(pi.hProcess);
        CloseHandle(pi.hThread);
        return true;
    }
}
'@

  if (-not ('MascotDetachedLauncher' -as [type])) {
    Add-Type -TypeDefinition $launcherCode -Language CSharp -ErrorAction SilentlyContinue
  }
  if ('MascotDetachedLauncher' -as [type]) {
    $psExe = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    if (-not (Test-Path -LiteralPath $psExe)) { $psExe = 'powershell.exe' }
    $cmdLine = "`"$psExe`" -NoProfile -NonInteractive -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$watcherScript`""
    [void][MascotDetachedLauncher]::SpawnHidden($cmdLine, $PluginDir)
  }
}

$eventName = ''
try {
  $rawInput = [Console]::In.ReadToEnd()
  $payload = if ($rawInput -and $rawInput.Trim().Length -gt 0) { $rawInput | ConvertFrom-Json } else { [pscustomobject]@{} }
  if ($payload.PSObject.Properties['hookEventName']) { $eventName = [string]$payload.hookEventName }

  # On follow-up model calls inside the same turn (invocationNum > 0), keep "pensando..." without redundant disk churn
  if ($eventName -eq 'PreInvocation' -and $payload.PSObject.Properties['invocationNum'] -and ([int]$payload.invocationNum -gt 0)) {
    [Console]::Out.Write('{}')
    exit 0
  }

  $pluginDir = if ($env:PLUGIN_ROOT) { $env:PLUGIN_ROOT } else { Split-Path -Parent $PSScriptRoot }
  $libPath   = Join-Path $PSScriptRoot 'arcade-mascot-lib.ps1'

  if (Test-Path -LiteralPath $libPath) {
    . $libPath

    if ($eventName -eq 'PreInvocation') {
      Set-MascotStateAndRender -PluginDir $pluginDir -Mode 'thinking' -AiBusy $true
    } else {
      Set-MascotStateAndRender -PluginDir $pluginDir -Mode 'idle' -AiBusy $false
      Start-MascotTypingWatcherIfNeeded -PluginDir $pluginDir
    }
  }
} catch {
  # Fail open quietly
}

if ($eventName -eq 'Stop') {
  [Console]::Out.Write('{"decision":"stop"}')
} else {
  [Console]::Out.Write('{}')
}
