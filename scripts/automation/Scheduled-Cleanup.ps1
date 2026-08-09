<#
.SYNOPSIS
Safely configures a Windows scheduled cleanup task.

.DESCRIPTION
Creates a scheduled task to run a specified PowerShell cleanup script.
Supports different triggers and execution contexts (e.g., SYSTEM).

.PARAMETER TaskName
Required scheduled task name.

.PARAMETER ScriptPath
Required path to the PowerShell cleanup script that should be scheduled.

.PARAMETER Schedule
Supported values: Daily, Weekly, AtStartup, AtLogOn. Default is Daily.

.PARAMETER Time
Optional execution time for Daily and Weekly schedules. Default is "02:00".

.PARAMETER DayOfWeek
Optional weekly day for Weekly schedules. Default is "Sunday".

.PARAMETER RunAsSystem
Switch to run the scheduled task as NT AUTHORITY\SYSTEM with highest privileges.

.PARAMETER Force
Switch allowing an existing task with the exact same name to be replaced.

.PARAMETER ExportPath
Optional report export path.

.PARAMETER Format
Supported values: JSON, CSV. Default is JSON.

.EXAMPLE
.\Scheduled-Cleanup.ps1 -TaskName "Weekly Cleanup" -ScriptPath "C:\scripts\Cleanup.ps1" -Schedule Weekly -DayOfWeek Saturday -Time "03:00" -RunAsSystem
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)]
    [ValidateNotNullOrEmpty()]
    [string]$TaskName,

    [Parameter(Mandatory=$true)]
    [ValidateNotNullOrEmpty()]
    [string]$ScriptPath,

    [Parameter()]
    [ValidateSet('Daily', 'Weekly', 'AtStartup', 'AtLogOn')]
    [string]$Schedule = 'Daily',

    [Parameter()]
    [string]$Time = '02:00',

    [Parameter()]
    [ValidateSet('Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday')]
    [string]$DayOfWeek = 'Sunday',

    [Parameter()]
    [switch]$RunAsSystem,

    [Parameter()]
    [switch]$Force,

    [Parameter()]
    [string]$ExportPath,

    [Parameter()]
    [ValidateSet('JSON', 'CSV')]
    [string]$Format = 'JSON'
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# Import common module
$CommonModule = Join-Path $PSScriptRoot "..\common\Common.psm1"
Import-Module $CommonModule -Force

try {
    Show-Banner -ScriptName $MyInvocation.MyCommand.Name

    Write-Info "Starting Scheduled Task creation..."

    if ($RunAsSystem -and -not (Test-Administrator)) {
        throw "Administrator privileges are required to configure tasks as SYSTEM."
    }

    Write-Section "Validation"

    if (-not (Test-Path -Path $ScriptPath -PathType Leaf)) {
        throw "ScriptPath does not exist or is not a file: $ScriptPath"
    }
    
    if ($ScriptPath -notmatch '\.ps1$') {
        throw "ScriptPath must point to a .ps1 file."
    }

    $scriptItem = Get-Item -Path $ScriptPath
    if ($scriptItem.Attributes -match 'ReparsePoint') {
        throw "Safety Violation: ScriptPath is a reparse point (symbolic link or junction). Aborting to prevent execution of unintended scripts."
    }
    $resolvedScriptPath = $scriptItem.FullName

    # Validate Time
    $parsedTime = $null
    if ($Schedule -eq 'Daily' -or $Schedule -eq 'Weekly') {
        try {
            $formats = [string[]]@('HH:mm', 'H:mm', 'hh:mm tt', 'h:mm tt', 'HH:mm:ss', 'H:mm:ss', 'hh:mm:ss tt', 'h:mm:ss tt')
            $parsedTime = [datetime]::ParseExact($Time, $formats, [System.Globalization.CultureInfo]::InvariantCulture, [System.Globalization.DateTimeStyles]::AllowWhiteSpaces)
        } catch {
            throw "Invalid Time format. Please use a recognizable format like '02:00'."
        }
    }

    $existingTask = $null
    try {
        $existingTask = Get-ScheduledTask -TaskName $TaskName -ErrorAction Stop
    } catch [Microsoft.PowerShell.Cmdletization.Cim.CimJobException] {
        if ($_.FullyQualifiedErrorId -match 'NotFound') {
            # Task does not exist
        } else {
            throw
        }
    } catch {
        throw
    }

    if ($null -ne $existingTask) {
        if (-not $Force) {
            Write-WarningMessage "Task '$TaskName' already exists. Supply -Force to replace it."
            
            $resultInfo = [PSCustomObject]@{
                CollectedAt      = Get-ToolkitTimestamp
                Status           = "AlreadyExists"
                TaskName         = $TaskName
                ScriptPath       = $resolvedScriptPath
                Schedule         = $Schedule
                Time             = $Time
                DayOfWeek        = $DayOfWeek
                RunAsSystem      = $RunAsSystem
                Created          = $false
                ReplacedExisting = $false
            }

            Show-SystemReport -InputObject $resultInfo
            exit 0
        } else {
            Write-Info "Task '$TaskName' exists and will be replaced (-Force)."
        }
    }

    Write-Success "Validation passed."

    Write-Section "Task Configuration"

    # Action
    $actionArgs = "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File ""$resolvedScriptPath"""
    $action = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument $actionArgs

    # Trigger
    $trigger = $null
    switch ($Schedule) {
        'Daily' {
            $trigger = New-ScheduledTaskTrigger -Daily -At $parsedTime
        }
        'Weekly' {
            $trigger = New-ScheduledTaskTrigger -Weekly -DaysOfWeek $DayOfWeek -At $parsedTime
        }
        'AtStartup' {
            $trigger = New-ScheduledTaskTrigger -AtStartup
        }
        'AtLogOn' {
            $trigger = New-ScheduledTaskTrigger -AtLogOn
        }
    }

    # Principal
    $principal = $null
    if ($RunAsSystem) {
        $principal = New-ScheduledTaskPrincipal -UserId "NT AUTHORITY\SYSTEM" -LogonType ServiceAccount -RunLevel Highest
    } else {
        $currentUser = [Environment]::UserDomainName + "\" + [Environment]::UserName
        $principal = New-ScheduledTaskPrincipal -UserId $currentUser -LogonType Interactive
    }

    # Settings
    $settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable -ExecutionTimeLimit (New-TimeSpan -Hours 2)

    Write-Section "Task Creation"
    
    $status = "Failed"
    $created = $false
    $replaced = $false

    try {
        $taskObj = New-ScheduledTask -Action $action -Trigger $trigger -Principal $principal -Settings $settings
        if ($Force) {
            $null = Register-ScheduledTask -TaskName $TaskName -InputObject $taskObj -Force -ErrorAction Stop
        } else {
            $null = Register-ScheduledTask -TaskName $TaskName -InputObject $taskObj -ErrorAction Stop
        }
        
        $created = $true
        $status = "Success"
        $replaced = ($null -ne $existingTask -and $Force)
        Write-Success "Scheduled task '$TaskName' registered successfully."
    } catch {
        throw "Failed to register scheduled task '$TaskName': $($_.Exception.Message)"
    }

    Write-Section "Task Summary"

    $resultInfo = [PSCustomObject]@{
        CollectedAt      = Get-ToolkitTimestamp
        Status           = $status
        TaskName         = $TaskName
        ScriptPath       = $resolvedScriptPath
        Schedule         = $Schedule
        Time             = if ($Schedule -eq 'Daily' -or $Schedule -eq 'Weekly') { $Time } else { "N/A" }
        DayOfWeek        = if ($Schedule -eq 'Weekly') { $DayOfWeek } else { "N/A" }
        RunAsSystem      = $RunAsSystem
        Created          = $created
        ReplacedExisting = $replaced
    }

    Show-SystemReport -InputObject $resultInfo

    if (-not [string]::IsNullOrWhiteSpace($ExportPath)) {
        Write-Section "Export Report"
        Export-ToolkitReport -InputObject $resultInfo -OutputPath $ExportPath -Format $Format | Out-Null
        Write-Info "Report exported successfully: $ExportPath"
    }

} catch {
    Write-ErrorMessage ("[{0}] {1}" -f $_.Exception.GetType().Name, $_.Exception.Message)
    exit 1
}
