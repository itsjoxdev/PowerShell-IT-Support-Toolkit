<#
.SYNOPSIS
Retrieves current system uptime.

.DESCRIPTION
Collects the last boot-up time from the operating system and calculates
the total duration the system has been running.

.PARAMETER ExportPath
Optional path used to export the generated report.

.EXAMPLE
.\Get-Uptime.ps1

.EXAMPLE
.\Get-Uptime.ps1 -ExportPath ".\output\Uptime.json"

.NOTES
Project : PowerShell IT Support Toolkit
Author  : Youssef S.Elhussainy - itsjoxdev
Version : 1.0.0
#>

[CmdletBinding()]
param(
    [Parameter()]
    [string]$ExportPath
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# Import common module
$CommonModule = Join-Path $PSScriptRoot "..\common\Common.psm1"
Import-Module $CommonModule -Force

try {

    Show-Banner -ScriptName $MyInvocation.MyCommand.Name

    Write-Info "Collecting uptime information..."
    Write-Section "Data Collection"

    # ---------------------------------------------------------
    # Data Collection
    # ---------------------------------------------------------
    #region Data Collection
    $os = Get-CimInstance -ClassName Win32_OperatingSystem | Select-Object -First 1

    if ($null -eq $os) {
        throw "Unable to retrieve operating system information."
    }

    $lastBoot = $os.LastBootUpTime
    
    if ($null -eq $lastBoot) {
        throw "Unable to determine the system last boot time."
    }

    $currentDate = Get-Date
    $uptimeSpan = New-TimeSpan -Start $lastBoot -End $currentDate
    
    $FormattedUptime = "$($uptimeSpan.Days) Days, $($uptimeSpan.Hours) Hours, $($uptimeSpan.Minutes) Minutes"
    #endregion

    # ---------------------------------------------------------
    # Build Result Object
    # ---------------------------------------------------------
    #region Build Result Object
    $UptimeInfo = [PSCustomObject]@{
        LastBootTime = $lastBoot.ToString('yyyy-MM-dd HH:mm:ss')
        Uptime       = $FormattedUptime
        Days         = $uptimeSpan.Days
        Hours        = $uptimeSpan.Hours
        Minutes      = $uptimeSpan.Minutes
        TotalHours   = [math]::Round($uptimeSpan.TotalHours, 2)
        TotalMinutes = [math]::Round($uptimeSpan.TotalMinutes, 2)
        CollectedAt  = Get-ToolkitTimestamp
    }
    #endregion

    Write-Success "Uptime information collected successfully."

    # ---------------------------------------------------------
    # Display System Report
    # ---------------------------------------------------------
    #region Display System Report
    Show-SystemReport `
        -Title "SYSTEM UPTIME" `
        -InputObject $UptimeInfo
    #endregion

    # ---------------------------------------------------------
    # Export Report
    # ---------------------------------------------------------
    #region Export Report
    if (-not [string]::IsNullOrWhiteSpace($ExportPath)) {
        Export-ToolkitReport `
            -InputObject $UptimeInfo `
            -OutputPath $ExportPath `
            -Format JSON | Out-Null
        Write-Info "Report exported successfully: $ExportPath"
    }
    #endregion

}
catch {
    Write-ErrorMessage ("[{0}] {1}" -f $_.Exception.GetType().Name, $_.Exception.Message)
    exit 1
}
