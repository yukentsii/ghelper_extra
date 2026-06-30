# G-Helper Automation Script
# This script monitors G-Helper's performance mode changes and adjusts display refresh rate accordingly.
# It also detects when target apps/games are opened and automatically switches G-Helper mode.

# ==========================================
# USER CONFIGURATION MAPPING
# ==========================================
# G-Helper Performance Modes:
# 2 = Silent (Whisper)
# 0 = Balanced
# 1 = Turbo
# 3+ = Custom Modes
#
# Map these mode IDs to your desired screen refresh rates (Hz)
# Set $EnableHzScaling to $true if you want the script to automatically manage refresh rates.
$EnableHzScaling = $true

$ModeHzMap = @{
    "2" = 60    # Silent -> 60Hz
    "0" = 120   # Balanced -> 120Hz
    "1" = 120   # Turbo -> 120Hz
}

# ==========================================
# GLOBAL HOTKEY CONFIGURATION
# ==========================================
# Set to $true to register a global keyboard shortcut to cycle G-Helper modes.
# This allows cycling modes on external keyboards that don't have Fn key functions.
$EnableHotkey = $true

# Modifiers: Alt = 1, Ctrl = 2, Shift = 4, Win = 8 (Combine with addition, e.g. Ctrl + Alt = 3)
$HotkeyModifiers = 3  # Ctrl + Alt (default)

# Virtual Key code (VK). E.g., 86 is 'V'.
$HotkeyVK = 86        # 'V' Key (default)

# ==========================================
# PROCESS AUTOMATION CONFIGURATION
# ==========================================
# Map process names (without .exe) to target G-Helper performance mode IDs
# (0 = Balanced, 1 = Turbo, 2 = Silent)
$GameModeMap = @{
    # "League of Legends" = 1
    # "minecraft"          = 0
}
$ProcessCheckIntervalSeconds = 3

# Logger setup
$LogFile = Join-Path $PSScriptRoot "ghelper-automation.log"

function Log-Message {
    param([string]$Message)
    $Timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    $LogLine = "[$Timestamp] $Message"
    Write-Output $LogLine
    try {
        Add-Content -Path $LogFile -Value $LogLine -ErrorAction SilentlyContinue
    } catch {}
}

Log-Message "Starting G-Helper Automation Daemon..."

# Locate G-Helper Configuration
$ConfigFolder = Join-Path $env:APPDATA "GHelper"
$ConfigPath = Join-Path $ConfigFolder "config.json"

if (-not (Test-Path $ConfigPath)) {
    Log-Message "Error: G-Helper configuration not found at $ConfigPath"
    Log-Message "Make sure G-Helper is installed and has run at least once."
    Exit 1
}

Log-Message "Monitoring G-Helper config at: $ConfigPath"

# Register Display and Hotkey APIs in PowerShell via C# Inline
$HelperCode = @"
using System;
using System.Runtime.InteropServices;
using System.Collections.Generic;

public class GHelperAutomationHelper {
    [DllImport("user32.dll", CharSet = CharSet.Ansi)]
    public static extern int EnumDisplaySettings(string lpszDeviceName, int iModeNum, ref DEVMODE lpDevMode);

    [DllImport("user32.dll", CharSet = CharSet.Ansi)]
    public static extern int ChangeDisplaySettingsEx(string lpszDeviceName, ref DEVMODE lpDevMode, IntPtr hwnd, uint dwflags, IntPtr lParam);

    [DllImport("user32.dll")]
    public static extern void keybd_event(byte bVk, byte bScan, uint dwFlags, UIntPtr dwExtraInfo);

    [DllImport("user32.dll")]
    public static extern short GetAsyncKeyState(int vKey);

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Ansi)]
    public struct DEVMODE {
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)]
        public string dmDeviceName;
        public short dmSpecVersion;
        public short dmDriverVersion;
        public short dmSize;
        public short dmDriverExtra;
        public int dmFields;
        public int dmPositionX;
        public int dmPositionY;
        public int dmDisplayOrientation;
        public int dmDisplayFixedOutput;
        public short dmColor;
        public short dmDuplex;
        public short dmYResolution;
        public short dmTTOption;
        public short dmCollate;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)]
        public string dmFormName;
        public short dmLogPixels;
        public short dmBitsPerPel;
        public int dmPelsWidth;
        public int dmPelsHeight;
        public int dmDisplayFlags;
        public int dmDisplayFrequency;
        public int dmICMMethod;
        public int dmICMIntent;
        public int dmMediaType;
        public int dmDitherType;
        public int dmReserved1;
        public int dmReserved2;
        public int dmPanningWidth;
        public int dmPanningHeight;
    }

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Ansi)]
    public struct DISPLAY_DEVICE {
        public uint cb;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string DeviceName;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string DeviceString;
        public uint StateFlags;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string DeviceID;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string DeviceKey;
    }

    [DllImport("user32.dll", CharSet = CharSet.Ansi)]
    public static extern bool EnumDisplayDevices(string lpDevice, uint iDevNum, ref DISPLAY_DEVICE lpDisplayDevice, uint dwFlags);

    public struct ActiveMonitorInfo {
        public string AdapterName;
        public string MonitorName;
        public string DeviceID;
    }

    public static List<ActiveMonitorInfo> GetActiveMonitors() {
        var list = new List<ActiveMonitorInfo>();
        DISPLAY_DEVICE adapter = new DISPLAY_DEVICE();
        adapter.cb = (uint)Marshal.SizeOf(adapter);
        uint i = 0;
        while (EnumDisplayDevices(null, i, ref adapter, 0)) {
            if ((adapter.StateFlags & 1) != 0) { // DISPLAY_DEVICE_ACTIVE
                DISPLAY_DEVICE monitor = new DISPLAY_DEVICE();
                monitor.cb = (uint)Marshal.SizeOf(monitor);
                uint j = 0;
                while (EnumDisplayDevices(adapter.DeviceName, j, ref monitor, 0)) {
                    list.Add(new ActiveMonitorInfo {
                        AdapterName = adapter.DeviceName,
                        MonitorName = monitor.DeviceName,
                        DeviceID = monitor.DeviceID
                    });
                    j++;
                }
            }
            i++;
        }
        return list;
    }

    public static int SetRefreshRate(string deviceName, int frequency) {
        DEVMODE dm = new DEVMODE();
        dm.dmDeviceName = new string(new char[32]);
        dm.dmFormName = new string(new char[32]);
        dm.dmSize = (short)Marshal.SizeOf(dm);
        if (EnumDisplaySettings(deviceName, -1, ref dm) == 0) {
            return -1; // Failed to retrieve display settings
        }
        dm.dmDisplayFrequency = frequency;
        dm.dmFields |= 0x00400000; // DM_DISPLAYFREQUENCY
        return ChangeDisplaySettingsEx(deviceName, ref dm, IntPtr.Zero, 1, IntPtr.Zero); // CDS_UPDATEREGISTRY = 1
    }

    [DllImport("user32.dll")]
    public static extern bool RegisterHotKey(IntPtr hWnd, int id, uint fsModifiers, uint vk);

    [DllImport("user32.dll")]
    public static extern bool UnregisterHotKey(IntPtr hWnd, int id);

    [DllImport("user32.dll")]
    public static extern int GetMessage(ref MSG lpMsg, IntPtr hWnd, uint wMsgFilterMin, uint wMsgFilterMax);

    private const byte VK_LCONTROL = 0xA2;
    private const byte VK_LSHIFT = 0xA0;
    private const byte VK_LMENU = 0x12; // Alt
    private const byte VK_F16 = 0x7F; // Silent
    private const byte VK_F17 = 0x80; // Balanced
    private const byte VK_F18 = 0x81; // Turbo
    private const byte VK_F19 = 0x82; // Custom 1
    private const byte VK_F20 = 0x83; // Custom 2

    private const uint KEYEVENTF_KEYUP = 0x0002;

    private static System.Threading.Thread _hotkeyThread;
    private static string _configPath;
    private static int _currentMode = -1;
    private static int _hotkeyModifiers;

    public static int CurrentMode {
        get { return _currentMode; }
        set { _currentMode = value; }
    }

    public static void TriggerGHelperMode(int mode) {
        byte key = 0;
        if (mode == 0) key = VK_F17;
        else if (mode == 1) key = VK_F18;
        else if (mode == 2) key = VK_F16;
        else if (mode == 3) key = VK_F19;
        else if (mode == 4) key = VK_F20;
        else return;

        // Smart modifier press: Only simulate pressing modifiers that the user is NOT physically holding down.
        // G-Helper keybind always expects Ctrl + Shift + Alt + [F-key].
        bool pressCtrl = (_hotkeyModifiers & 2) == 0;
        bool pressAlt = (_hotkeyModifiers & 1) == 0;
        bool pressShift = (_hotkeyModifiers & 4) == 0;

        if (pressCtrl) keybd_event(VK_LCONTROL, 0, 0, UIntPtr.Zero);
        if (pressAlt) keybd_event(VK_LMENU, 0, 0, UIntPtr.Zero);
        if (pressShift) keybd_event(VK_LSHIFT, 0, 0, UIntPtr.Zero);

        // Press and release F-key
        keybd_event(key, 0, 0, UIntPtr.Zero);
        keybd_event(key, 0, KEYEVENTF_KEYUP, UIntPtr.Zero);

        if (pressShift) keybd_event(VK_LSHIFT, 0, KEYEVENTF_KEYUP, UIntPtr.Zero);
        if (pressAlt) keybd_event(VK_LMENU, 0, KEYEVENTF_KEYUP, UIntPtr.Zero);
        if (pressCtrl) keybd_event(VK_LCONTROL, 0, KEYEVENTF_KEYUP, UIntPtr.Zero);
    }

    public struct POINT {
        public int X;
        public int Y;
    }

    [StructLayout(LayoutKind.Sequential)]
    public struct MSG {
        public IntPtr hwnd;
        public uint message;
        public IntPtr wParam;
        public IntPtr lParam;
        public uint time;
        public POINT pt;
    }

    public static void StartHotkeyListener(string configPath, uint modifiers, uint vk) {
        _configPath = configPath;
        _hotkeyModifiers = (int)modifiers;

        _hotkeyThread = new System.Threading.Thread(() => {
            if (!RegisterHotKey(IntPtr.Zero, 1, modifiers, vk)) {
                return; // Failed to register
            }

            if (_currentMode == -1) {
                try {
                    if (System.IO.File.Exists(_configPath)) {
                        string json = System.IO.File.ReadAllText(_configPath);
                        var match = System.Text.RegularExpressions.Regex.Match(json, @"""performance_mode""\s*:\s*(\d+)");
                        if (match.Success) {
                            _currentMode = int.Parse(match.Groups[1].Value);
                        }
                    }
                } catch {}
            }

            MSG msg = new MSG();
            while (GetMessage(ref msg, IntPtr.Zero, 0, 0) > 0) {
                if (msg.message == 0x0312 && (int)msg.wParam == 1) { // WM_HOTKEY
                    int modeToSet = 0;
                    if (_currentMode == 2) modeToSet = 0;      // Silent -> Balanced
                    else if (_currentMode == 0) modeToSet = 1; // Balanced -> Turbo
                    else if (_currentMode == 1) modeToSet = 2; // Turbo -> Silent
                    else modeToSet = 0;

                    _currentMode = modeToSet;
                    TriggerGHelperMode(modeToSet);
                }
            }
            UnregisterHotKey(IntPtr.Zero, 1);
        });
        _hotkeyThread.IsBackground = true;
        _hotkeyThread.Start();
    }
}
"@

try {
    if (-not ([System.Management.Automation.PSTypeName]"GHelperAutomationHelper").Type) {
        Add-Type -TypeDefinition $HelperCode -ErrorAction Stop
    }
} catch {
    Log-Message "Failed to load G-Helper DLL helper: $_"
    Exit 1
}

# Helper function to find the GDI device name of the laptop's internal display.
function Get-LaptopScreenGdiDeviceName {
    # 1. Query WMI to find all internal/embedded displays
    $InternalMonitors = Get-CimInstance -Namespace root\wmi -ClassName WmiMonitorConnectionParams -ErrorAction SilentlyContinue | 
        Where-Object { $_.VideoOutputTechnology -eq 2147483648 -or $_.VideoOutputTechnology -eq 11 }
    
    if (-not $InternalMonitors) {
        return $null
    }

    # Extract the Hardware ID part (e.g. SDC41AF) from each internal monitor InstanceName
    $InternalHardwareIds = @()
    foreach ($m in $InternalMonitors) {
        if ($m.InstanceName -match "^(?:DISPLAY|MONITOR)\\([^\\]+)") {
            $InternalHardwareIds += $Matches[1]
        }
    }

    if ($InternalHardwareIds.Count -eq 0) {
        return $null
    }

    # 2. Enumerate active screens via helper class
    try {
        $Screens = [GHelperAutomationHelper]::GetActiveMonitors()
        foreach ($s in $Screens) {
            foreach ($hwId in $InternalHardwareIds) {
                if ($s.DeviceID -like "*\$hwId\*") {
                    return $s.AdapterName
                }
            }
        }
    } catch {}

    # If the laptop screen is turned off, closed, or deactivated, do not fall back to external displays.
    return $null
}

$ScreenDevice = Get-LaptopScreenGdiDeviceName
if ($null -ne $ScreenDevice) {
    Log-Message "Laptop screen device resolved: $ScreenDevice"
} else {
    Log-Message "Warning: Could not resolve laptop screen device name. It may be closed, turned off, or disabled."
}

# Initial Config Parse
$LastMode = -1

function Read-GHelperMode {
    $Retries = 5
    $Parsed = $null
    while ($Retries -gt 0) {
        try {
            $JsonStr = Get-Content -Raw -Path $ConfigPath -ErrorAction Stop
            $Parsed = ConvertFrom-Json $JsonStr -ErrorAction Stop
            break
        } catch {
            $Retries--
            Start-Sleep -Milliseconds 150
        }
    }
    
    if ($null -ne $Parsed -and $Parsed.PSObject.Properties.Name -contains "performance_mode") {
        return $Parsed.performance_mode
    }
    return -1
}

# Load current mode on start
$LastMode = Read-GHelperMode
Log-Message "Initial G-Helper mode detected: $LastMode"

# Start global hotkey listener if enabled
if ($EnableHotkey) {
    if ($LastMode -ne -1) {
        [GHelperAutomationHelper]::CurrentMode = $LastMode
    }
    Log-Message "Registering global hotkey (Modifiers: $HotkeyModifiers, VK: $HotkeyVK)..."
    [GHelperAutomationHelper]::StartHotkeyListener($ConfigPath, $HotkeyModifiers, $HotkeyVK)
}

# Track state for process monitoring
$ActiveGameName = $null
$PreGameMode = -1

Log-Message "Daemon running successfully. Monitoring G-Helper mode and processes..."

# Apply initial refresh rate scaling on startup
if ($LastMode -ne -1 -and $EnableHzScaling) {
    $TargetHz = $ModeHzMap[$LastMode.ToString()]
    if ($null -ne $TargetHz) {
        $LaptopScreenDevice = Get-LaptopScreenGdiDeviceName
        if ($null -ne $LaptopScreenDevice) {
            Log-Message "Startup: Setting laptop screen ($LaptopScreenDevice) refresh rate to: $TargetHz Hz..."
            $Result = [GHelperAutomationHelper]::SetRefreshRate($LaptopScreenDevice, $TargetHz)
            if ($Result -eq 0) {
                Log-Message "Startup: Successfully set screen refresh rate to $TargetHz Hz."
            } else {
                Log-Message "Startup Error: Failed to set refresh rate on $LaptopScreenDevice. Win32 code: $Result (Ensure display supports $TargetHz Hz)."
            }
        } else {
            Log-Message "Startup Error: Could not resolve laptop internal display name."
        }
    }
}

while ($true) {
    # Sleep interval between checks
    Start-Sleep -Seconds $ProcessCheckIntervalSeconds

    # Check G-Helper mode changes
    $CurrentMode = Read-GHelperMode
    if ($CurrentMode -ne -1 -and $CurrentMode -ne $LastMode) {
        Log-Message "Performance mode change detected: $LastMode -> $CurrentMode"
        $LastMode = $CurrentMode
        [GHelperAutomationHelper]::CurrentMode = $CurrentMode

        # If user manually changed the mode outside of game mode, we track it as our baseline mode
        if ($null -eq $ActiveGameName) {
            $PreGameMode = $CurrentMode
        }

        # Apply mapped refresh rate
        if ($EnableHzScaling) {
            $TargetHz = $ModeHzMap[$CurrentMode.ToString()]
            if ($null -ne $TargetHz) {
                $LaptopScreenDevice = Get-LaptopScreenGdiDeviceName
                if ($null -ne $LaptopScreenDevice) {
                    Log-Message "Setting laptop screen ($LaptopScreenDevice) refresh rate to: $TargetHz Hz..."
                    $Result = [GHelperAutomationHelper]::SetRefreshRate($LaptopScreenDevice, $TargetHz)
                    if ($Result -eq 0) {
                        Log-Message "Successfully set screen refresh rate to $TargetHz Hz."
                    } else {
                        Log-Message "Error: Failed to set refresh rate on $LaptopScreenDevice. Win32 code: $Result (Ensure display supports $TargetHz Hz)."
                    }
                } else {
                    Log-Message "Error: Could not resolve laptop internal display name."
                }
            } else {
                Log-Message "No custom refresh rate rule mapped for Mode ID $CurrentMode."
            }
        } else {
            Log-Message "Refresh rate scaling is disabled (EnableHzScaling is false)."
        }
    }

    # Process Monitoring check
    if ($GameModeMap.Count -gt 0) {
        $DetectedGame = $null
        $TargetMode = -1
        
        foreach ($procName in $GameModeMap.Keys) {
            $proc = Get-Process -Name $procName -ErrorAction SilentlyContinue
            if ($proc) {
                $DetectedGame = $proc[0].Name
                $TargetMode = $GameModeMap[$procName]
                break
            }
        }

        if ($null -ne $DetectedGame) {
            if ($null -eq $ActiveGameName) {
                $PreGameMode = Read-GHelperMode
                Log-Message "Target process detected: $DetectedGame. Triggering switch to mode: $TargetMode..."
                $ActiveGameName = $DetectedGame
                
                if ($PreGameMode -ne $TargetMode) {
                    [GHelperAutomationHelper]::TriggerGHelperMode($TargetMode)
                } else {
                    Log-Message "Laptop already in target mode. Skipping switch."
                }
            }
            elseif ($ActiveGameName -ne $DetectedGame) {
                Log-Message "Game switched from $ActiveGameName to $DetectedGame. Triggering switch to mode: $TargetMode..."
                $ActiveGameName = $DetectedGame
                $CurrentRealMode = Read-GHelperMode
                if ($CurrentRealMode -ne $TargetMode) {
                    [GHelperAutomationHelper]::TriggerGHelperMode($TargetMode)
                }
            }
        } else {
            if ($null -ne $ActiveGameName) {
                Log-Message "Target processes closed. Restoring previous performance mode..."
                $ActiveGameName = $null
                $CurrentRealMode = Read-GHelperMode
                if ($PreGameMode -ne -1 -and $PreGameMode -ne $CurrentRealMode) {
                    Log-Message "Restoring mode to ID: $PreGameMode"
                    [GHelperAutomationHelper]::TriggerGHelperMode($PreGameMode)
                } else {
                    Log-Message "No restoration needed."
                }
                $PreGameMode = -1
            }
        }
    }
}
