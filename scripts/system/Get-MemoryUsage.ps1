<#
.SYNOPSIS
Retrieves current memory usage and system memory details.

.DESCRIPTION
Collects hardware details about the physical memory and captures the current 
memory utilization from the operating system.

.PARAMETER ExportPath
Optional path used to export the generated report.

.EXAMPLE
.\Get-MemoryUsage.ps1

.EXAMPLE
.\Get-MemoryUsage.ps1 -ExportPath ".\output\MemoryUsage.json"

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

    Write-Info "Collecting memory information..."
    Write-Section "Memory Information"

    # ---------------------------------------------------------
    # Memory Information
    # ---------------------------------------------------------
    #region Memory Information
    $compSystem = Get-CimInstance -ClassName Win32_ComputerSystem | Select-Object -First 1
    $os         = Get-CimInstance -ClassName Win32_OperatingSystem | Select-Object -First 1

    if ($null -eq $compSystem -or $null -eq $os) {
        throw "Unable to retrieve system memory information."
    }

    # Calculate memory statistics
    $TotalMemoryBytes = $compSystem.TotalPhysicalMemory
    $FreeMemoryBytes = $os.FreePhysicalMemory * 1KB
    $TotalMemoryGB = [math]::Round($TotalMemoryBytes / 1GB, 2)
    $FreeMemoryGB = [math]::Round(
        ($FreeMemoryBytes / 1GB),
        2
    )
    $UsedMemoryGB = [math]::Round(
        (($TotalMemoryBytes - $FreeMemoryBytes) / 1GB),
        2
    )
    
    if ($TotalMemoryBytes -gt 0) {
        $MemoryUsagePercent = [math]::Round(
            (
                (
                    ($TotalMemoryBytes - $FreeMemoryBytes)
                    / $TotalMemoryBytes
                ) * 100
            ),
            2
        )
    } else {
        $MemoryUsagePercent = 0
    }
    #endregion

    # ---------------------------------------------------------
    # Build Result Object
    # ---------------------------------------------------------
    #region Build Result Object
    $MemoryInfo = [PSCustomObject]@{
        TotalMemoryGB      = $TotalMemoryGB
        UsedMemoryGB       = $UsedMemoryGB
        FreeMemoryGB       = $FreeMemoryGB
        MemoryUsagePercent = $MemoryUsagePercent
        CollectedAt        = Get-ToolkitTimestamp
    }
    #endregion

    Write-Success "Memory information collected successfully."

    # ---------------------------------------------------------
    # Display System Report
    # ---------------------------------------------------------
    Show-SystemReport `
        -Title "MEMORY INFORMATION" `
        -InputObject $MemoryInfo

    if (-not [string]::IsNullOrWhiteSpace($ExportPath)) {
        Export-ToolkitReport `
            -InputObject $MemoryInfo `
            -OutputPath $ExportPath `
            -Format JSON | Out-Null
        Write-Info "Report exported successfully: $ExportPath"
    }

}
catch {
    Write-ErrorMessage ("[{0}] {1}" -f $_.Exception.GetType().Name, $_.Exception.Message)
    exit 1
}
