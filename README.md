# G-Helper Automation

A simple PowerShell script to automate G-Helper modes and refresh rates on ASUS laptops. 

It does three main things:
1. **Auto-switch mode when specified apps are running**: Detects when configured applications or games are opened, automatically toggles G-Helper to a target performance mode, and restores your previous mode once the applications are closed.
2. **Auto-adjust screen refresh rate (Hz)**: Changes your laptop's screen refresh rate depending on the active G-Helper mode (e.g., dropping refresh rate in Silent mode to save battery, or boosting it in Balanced/Turbo).
3. **Global Hotkey**: Cycles between G-Helper modes instantly (Silent -> Balanced -> Turbo) from any keyboard (handy for keyboards without dedicated Fn keys).

It runs silently in the background via Windows Scheduled Tasks using a hidden VBS wrapper (no command prompt windows flash on startup).

---

## Setup

1. **Configure your settings**:
   Open `ghelper-automation.ps1` and tweak the variables at the top of the file:
   
   * **Refresh Rates**:
     ```powershell
     $EnableHzScaling = $true # Set to $true to auto-adjust Hz
     $ModeHzMap = @{
         "2" = 60    # Silent mode -> 60Hz
         "0" = 120   # Balanced mode -> 120Hz
         "1" = 120   # Turbo mode -> 120Hz (adjust to your laptop's supported rates)
     }
     ```
     
   * **Apps/Games to Monitor**:
     Map process names to target performance modes:
     ```powershell
     $GameModeMap = @{
         # "League of Legends" = 1
         # "minecraft"          = 0
     }
     ```
     
   * **Global Hotkey**:
     ```powershell
     $EnableHotkey = $true
     $HotkeyModifiers = 3  # Modifiers: Alt=1, Ctrl=2, Shift=4, Win=8 (e.g. Ctrl + Alt = 3)
     $HotkeyVK = 86        # Virtual Key code (e.g. 86 is 'V')
     ```

2. **Install**:
   Open PowerShell as **Administrator** and run:
   ```powershell
   powershell.exe -ExecutionPolicy Bypass -File .\install-automation.ps1
   ```
   This registers the script to run in the background on startup and starts it immediately.

---

## Managing the script

You can start, stop, or uninstall the background task at any time using the installer script with these flags:

* **Start/Stop**:
  ```powershell
  powershell.exe -ExecutionPolicy Bypass -File .\install-automation.ps1 -Start
  powershell.exe -ExecutionPolicy Bypass -File .\install-automation.ps1 -Stop
  ```
* **Uninstall**:
  ```powershell
  powershell.exe -ExecutionPolicy Bypass -File .\install-automation.ps1 -Uninstall
  ```

---

## Logs

Logs are written to `ghelper-automation.log` in the script's folder. You can view live log output with:
```powershell
Get-Content -Path .\ghelper-automation.log -Wait -Tail 10
```
