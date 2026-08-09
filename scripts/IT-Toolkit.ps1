<#
.SYNOPSIS
Main interactive orchestrator for the PowerShell IT Support Toolkit.

.DESCRIPTION
Provides a console-based menu to execute various toolkit scripts.
This script is an entry point and delegates actual functionality
to the specialized scripts in the project architecture.

.NOTES
Project : PowerShell IT Support Toolkit
#>

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$ScriptsRoot = $PSScriptRoot
$CommonModule = Join-Path $ScriptsRoot "common\Common.psm1"
$LoggerModule = Join-Path $ScriptsRoot "common\Logger.psm1"

if (Test-Path -LiteralPath $CommonModule) { Import-Module $CommonModule -Force }
if (Test-Path -LiteralPath $LoggerModule) { Import-Module $LoggerModule -Force }

$global:HasShownBranding = $false

function Show-Menu {
    Clear-Host
    if (-not $global:HasShownBranding) {
        $logoPath = Join-Path $ScriptsRoot "..\assets\branding\itsjoxdev-logo.txt"
        if (Test-Path -LiteralPath $logoPath) {
            Get-Content -LiteralPath $logoPath -Encoding UTF8 | Write-Host -ForegroundColor Cyan
        }
        $global:HasShownBranding = $true
    }

    Write-Host "==================================" -ForegroundColor Cyan
    Write-Host "      IT Support Toolkit" -ForegroundColor Cyan
    Write-Host "==================================" -ForegroundColor Cyan
    Write-Host ""
    Write-Host "1. System Information"
    Write-Host "2. Running Processes"
    Write-Host "3. Running Services"
    Write-Host "4. Disk Usage"
    Write-Host "5. Network Diagnostics"
    Write-Host "6. Event Logs"
    Write-Host "7. Cleanup Temp Files"
    Write-Host "8. Generate Full PC Report"
    Write-Host "9. Exit"
    Write-Host ""
}

function Invoke-ToolkitScript {
    param(
        [Parameter(Mandatory)]
        [string]$RelativePath,
        
        [Parameter(Mandatory)]
        [string]$ActionName,

        [Parameter()]
        [string[]]$ScriptArguments
    )
    
    $scriptPath = Join-Path $ScriptsRoot $RelativePath
    
    if (-not (Test-Path -LiteralPath $scriptPath)) {
        if (Get-Command "Write-WarningMessage" -ErrorAction SilentlyContinue) {
            Write-WarningMessage "Script not found: $scriptPath"
        } else {
            Write-Host "WARNING: Script not found: $scriptPath" -ForegroundColor Yellow
        }
        
        if (Get-Command "Write-ToolkitLog" -ErrorAction SilentlyContinue) {
            Write-ToolkitLog -Message "Attempted to run missing script: $scriptPath" -Level WARNING
        }
        return
    }

    if (Get-Command "Write-ToolkitLog" -ErrorAction SilentlyContinue) {
        Write-ToolkitLog -Message "Started execution of: $ActionName ($RelativePath)" -Level INFO
    }

    try {
        # Using process isolation to accurately detect child script failures without
        # LASTEXITCODE bleeding from native commands, while preserving the current engine.
        $exeName = if ($PSVersionTable.PSEdition -eq 'Core') {
            if ($IsWindows) { 'pwsh.exe' } else { 'pwsh' }
        } else {
            'powershell.exe'
        }
        $psExe = Join-Path $PSHOME $exeName
        
        $global:LASTEXITCODE = 0
        if ($ScriptArguments) {
            & $psExe -NoProfile -File $scriptPath @ScriptArguments
        } else {
            & $psExe -NoProfile -File $scriptPath
        }
        
        $exitCode = $global:LASTEXITCODE
        if ($exitCode -ne 0) {
            throw "Child process failed with exit code $exitCode"
        }        
        if (Get-Command "Write-ToolkitLog" -ErrorAction SilentlyContinue) {
            Write-ToolkitLog -Message "Finished execution of: $ActionName" -Level SUCCESS
        }
    } catch {
        if (Get-Command "Write-ErrorMessage" -ErrorAction SilentlyContinue) {
            Write-ErrorMessage "Failed to execute '$RelativePath': $($_.Exception.Message)"
        } else {
            Write-Host "ERROR: Failed to execute '$RelativePath': $($_.Exception.Message)" -ForegroundColor Red
        }
        
        if (Get-Command "Write-ToolkitLog" -ErrorAction SilentlyContinue) {
            Write-ToolkitLog -Message "Execution failed for $ActionName ($RelativePath): $($_.Exception.Message)" -Level ERROR
        }
    }
}

if (Get-Command "Write-ToolkitLog" -ErrorAction SilentlyContinue) {
    Write-ToolkitLog -Message "IT Support Toolkit Interactive Menu Started" -Level INFO
}

while ($true) {
    Show-Menu
    $selection = Read-Host "Select an option (1-9)"

    switch ($selection) {
        '1' { Invoke-ToolkitScript -RelativePath "system\Get-SystemInfo.ps1" -ActionName "System Information" }
        '2' { Invoke-ToolkitScript -RelativePath "system\Get-Processes.ps1" -ActionName "Running Processes" }
        '3' { Invoke-ToolkitScript -RelativePath "services\Get-AllServices.ps1" -ActionName "Running Services" }
        '4' { Invoke-ToolkitScript -RelativePath "storage\Get-DiskSpaceReport.ps1" -ActionName "Disk Usage" }
        '5' { Invoke-ToolkitScript -RelativePath "networking\Invoke-NetworkDiagnostics.ps1" -ActionName "Network Diagnostics" }
        '6' { 
            Write-Host "`n--- Event Logs ---" -ForegroundColor Cyan
            Write-Host "1. Get System Errors"
            Write-Host "2. Get Boot Events"
            Write-Host "3. Export Event Logs"
            Write-Host "4. Back to Main Menu"
            $sub = Read-Host "Select an option (1-4)"
            switch ($sub) {
                '1' { Invoke-ToolkitScript -RelativePath "eventlogs\Get-SystemErrors.ps1" -ActionName "Event Logs: System Errors" }
                '2' { Invoke-ToolkitScript -RelativePath "eventlogs\Get-BootEvents.ps1" -ActionName "Event Logs: Boot Events" }
                '3' { 
                    $logName = Read-Host "Enter Log Name to export (e.g., System, Application) [Default: System]"
                    if ([string]::IsNullOrWhiteSpace($logName)) {
                        $logName = "System"
                    }
                    Invoke-ToolkitScript -RelativePath "eventlogs\Export-EventLogs.ps1" -ActionName "Event Logs: Export Logs" -ScriptArguments @("-LogName", $logName)
                }
                '4' { }
                default {
                    if (Get-Command "Write-WarningMessage" -ErrorAction SilentlyContinue) {
                        Write-WarningMessage "Invalid selection. Please enter a number between 1 and 4."
                    } else {
                        Write-Host "WARNING: Invalid selection." -ForegroundColor Yellow
                    }
                }
            }
        }
        '7' { Invoke-ToolkitScript -RelativePath "storage\Clear-TempFiles.ps1" -ActionName "Cleanup Temp Files" }
        '8' { Invoke-ToolkitScript -RelativePath "reports\New-PCReport.ps1" -ActionName "Generate Full PC Report" }
        '9' { 
            if (Get-Command "Write-Success" -ErrorAction SilentlyContinue) {
                Write-Success "Exiting IT Support Toolkit."
            } else {
                Write-Host "Exiting IT Support Toolkit." -ForegroundColor Green
            }
            if (Get-Command "Write-ToolkitLog" -ErrorAction SilentlyContinue) {
                Write-ToolkitLog -Message "IT Support Toolkit Interactive Menu Exited by User" -Level SUCCESS
            }
            break 
        }
        default {
            if (Get-Command "Write-WarningMessage" -ErrorAction SilentlyContinue) {
                Write-WarningMessage "Invalid selection. Please enter a number between 1 and 9."
            } else {
                Write-Host "WARNING: Invalid selection." -ForegroundColor Yellow
            }
        }
    }

    if ($selection -ne '9') {
        Write-Host ""
        Read-Host "Press Enter to return to the main menu..."
    }
}
