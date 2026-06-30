param(
    [parameter(Mandatory=$false)]
    [switch]$Uninstall,
    
    [parameter(Mandatory=$false)]
    [switch]$Stop,
    
    [parameter(Mandatory=$false)]
    [switch]$Start
)

$TaskName = "GHelperAutomation"

if ($Uninstall) {
    Write-Host "Uninstalling GHelperAutomation Task..." -ForegroundColor Yellow
    if (Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue) {
        Unregister-ScheduledTask -TaskName $TaskName -Confirm:$false
        Write-Host "Successfully unregistered GHelperAutomation task." -ForegroundColor Green
    } else {
        Write-Host "Task '$TaskName' is not registered." -ForegroundColor Gray
    }
    
    # Try to stop the process if running
    $Process = Get-CimInstance Win32_Process | Where-Object { $_.CommandLine -like "*ghelper-automation.ps1*" }
    if ($Process) {
        Stop-Process -Id $Process.ProcessId -Force
        Write-Host "Stopped active background script process." -ForegroundColor Green
    }

    # Clean up launcher script if it exists
    $LauncherPath = Join-Path $PSScriptRoot "ghelper-automation-launcher.vbs"
    if (Test-Path $LauncherPath) {
        Remove-Item $LauncherPath -Force
        Write-Host "Removed VBS launcher script." -ForegroundColor Green
    }
    Exit 0
}

if ($Stop) {
    Write-Host "Stopping GHelperAutomation Task..." -ForegroundColor Yellow
    if (Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue) {
        Stop-ScheduledTask -TaskName $TaskName
        Write-Host "Stopped task." -ForegroundColor Green
    }
    $Process = Get-CimInstance Win32_Process | Where-Object { $_.CommandLine -like "*ghelper-automation.ps1*" }
    if ($Process) {
        Stop-Process -Id $Process.ProcessId -Force
        Write-Host "Stopped active background processes." -ForegroundColor Green
    }
    Exit 0
}

if ($Start) {
    Write-Host "Starting GHelperAutomation Task..." -ForegroundColor Yellow
    if (Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue) {
        Start-ScheduledTask -TaskName $TaskName
        Write-Host "Started GHelperAutomation task in the background." -ForegroundColor Green
    } else {
        Write-Host "Task '$TaskName' is not installed. Please run without switches to install first." -ForegroundColor Red
    }
    Exit 0
}

# INSTALLATION FLOW
Write-Host "Installing GHelperAutomation scheduled task..." -ForegroundColor Cyan

$ScriptPath = Join-Path $PSScriptRoot "ghelper-automation.ps1"
if (-not (Test-Path $ScriptPath)) {
    Write-Host "Error: Cannot find '$ScriptPath'" -ForegroundColor Red
    Exit 1
}

# Create a VBScript launcher to run the PowerShell daemon 100% silently with no command prompt window flashing or staying open.
$LauncherPath = Join-Path $PSScriptRoot "ghelper-automation-launcher.vbs"
$VbsContent = "Set WshShell = CreateObject(`"WScript.Shell`")`r`nWshShell.Run `"powershell.exe -NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"`"$ScriptPath`"`"`", 0, false"
try {
    [System.IO.File]::WriteAllText($LauncherPath, $VbsContent)
    Write-Host "Created silent background VBS launcher at: $LauncherPath" -ForegroundColor Green
} catch {
    Write-Host "Error creating launcher file: $_" -ForegroundColor Red
    Exit 1
}

# Define Actions and Principal using wscript.exe
$Action = New-ScheduledTaskAction -Execute "wscript.exe" -Argument "`"$LauncherPath`""
$Trigger = New-ScheduledTaskTrigger -AtLogon
$Principal = New-ScheduledTaskPrincipal -UserId "$env:USERDOMAIN\$env:USERNAME" -LogonType Interactive -RunLevel Highest
$Settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries

try {
    Register-ScheduledTask -TaskName $TaskName -Action $Action -Trigger $Trigger -Principal $Principal -Settings $Settings -Force -ErrorAction Stop
    Write-Host "Successfully registered scheduled task '$TaskName'." -ForegroundColor Green
    Write-Host "It will run automatically on user login." -ForegroundColor Green
    
    # Start task now
    Start-ScheduledTask -TaskName $TaskName
    Write-Host "Started task successfully. Check 'ghelper-automation.log' in the script folder to monitor logs." -ForegroundColor Green
} catch {
    Write-Host "Error registering task: $_" -ForegroundColor Red
    Write-Host "Note: You may need to run this command in an Administrator PowerShell session." -ForegroundColor Yellow
}
