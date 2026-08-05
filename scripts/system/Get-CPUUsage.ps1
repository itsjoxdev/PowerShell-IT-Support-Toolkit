<#
.SYNOPSIS
Retrieves current CPU usage and processor details.

.DESCRIPTION
Collects hardware details about the processor and captures the current 
CPU utilization using performance counters.

.PARAMETER ExportPath
Optional path used to export the generated report.

.EXAMPLE
.\Get-CPUUsage.ps1

.EXAMPLE
.\Get-CPUUsage.ps1 -ExportPath ".\output\CPUUsage.json"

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

    Write-Info "Collecting CPU information..."
    Write-Section "Processor Information"

    # ---------------------------------------------------------
    # Processor Information
    # ---------------------------------------------------------
    #region Processor Information
    $cpu = Get-CimInstance -ClassName Win32_Processor | Select-Object -First 1
    
    $CPUName           = ($cpu.Name -replace '\s+', ' ').Trim()
    $Manufacturer      = $cpu.Manufacturer
    $PhysicalCores     = $cpu.NumberOfCores
    $LogicalProcessors = $cpu.NumberOfLogicalProcessors
    $CurrentClockMHz   = $cpu.CurrentClockSpeed
    $MaxClockMHz       = $cpu.MaxClockSpeed
    
    if ($cpu.AddressWidth -eq 64) {
        $Architecture = "x64"
    } elseif ($cpu.AddressWidth -eq 32) {
        $Architecture = "x86"
    } else {
        $Architecture = "Unknown"
    }
    #endregion

    # ---------------------------------------------------------
    # CPU Utilization
    # ---------------------------------------------------------
    #region CPU Utilization
    $counter = Get-Counter '\Processor(_Total)\% Processor Time' -SampleInterval 1 -MaxSamples 2
    $CPUUsagePercent = [math]::Round(
        ($counter.CounterSamples | Select-Object -Last 1).CookedValue,
        2
    )
    #endregion

    # ---------------------------------------------------------
    # Build Result Object
    # ---------------------------------------------------------
    #region Build Result Object
    $CPUInfo = [PSCustomObject]@{
        CPU               = $CPUName
        Manufacturer      = $Manufacturer
        Architecture      = $Architecture
        PhysicalCores     = $PhysicalCores
        LogicalProcessors = $LogicalProcessors
        CurrentClockMHz   = $CurrentClockMHz
        MaxClockMHz       = $MaxClockMHz
        CPUUsagePercent   = $CPUUsagePercent
        CollectedAt       = Get-ToolkitTimestamp
    }
    #endregion

    Write-Success "CPU information collected successfully."

    # ---------------------------------------------------------
    # Display System Report
    # ---------------------------------------------------------
    Show-SystemReport `
        -Title "CPU INFORMATION" `
        -InputObject $CPUInfo

    if (-not [string]::IsNullOrWhiteSpace($ExportPath)) {
        Export-ToolkitReport `
            -InputObject $CPUInfo `
            -OutputPath $ExportPath `
            -Format JSON | Out-Null
        Write-Info "Report exported successfully: $ExportPath"
    }

}
catch {
    Write-ErrorMessage ("[{0}] {1}" -f $_.Exception.GetType().Name, $_.Exception.Message)
    exit 1
}
