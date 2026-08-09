<#
.SYNOPSIS
Generates a structured report showing disk capacity and free-space health.

.DESCRIPTION
Collects storage utilization data for all local fixed logical disks using CIM.
Calculates total size, used space, free space, and free space percentage.
Assigns a health status (Healthy, Warning, Critical) based on free space thresholds.

.PARAMETER ExportPath
Optional path used to export the generated report.

.EXAMPLE
.\Get-DiskSpaceReport.ps1

.EXAMPLE
.\Get-DiskSpaceReport.ps1 -ExportPath ".\output\diskreport.json"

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

    Write-Info "Collecting disk space metrics for local fixed drives..."

    # ---------------------------------------------------------
    # Action Execution & Data Collection
    # ---------------------------------------------------------
    #region Data Collection
    $CollectedAt = Get-ToolkitTimestamp
    $results = @()
    
    # DriveType 3 = Local Fixed Disk
    $disks = Get-CimInstance -ClassName Win32_LogicalDisk -Filter "DriveType=3" -ErrorAction Stop

    if (-not $disks) {
        throw "No local fixed disks found."
    }

    foreach ($disk in $disks) {
        $totalGB = 0
        $freeGB = 0
        $usedGB = 0
        $freePercent = 0
        $status = "Unknown"

        # Safely calculate values avoiding divide by zero for unformatted/empty drives
        if ($disk.Size -gt 0) {
            $totalGB = [math]::Round($disk.Size / 1GB, 2)
            $freeGB = [math]::Round($disk.FreeSpace / 1GB, 2)
            $usedGB = [math]::Round(($disk.Size - $disk.FreeSpace) / 1GB, 2)
            $freePercent = [math]::Round(($disk.FreeSpace / $disk.Size) * 100, 2)

            if ($freePercent -ge 20) {
                $status = "Healthy"
            } elseif ($freePercent -ge 10) {
                $status = "Warning"
            } else {
                $status = "Critical"
            }
        } else {
            $status = "Unusable/Zero Size"
        }

        # ---------------------------------------------------------
        # Build Result Object
        # ---------------------------------------------------------
        #region Build Result Object
        $diskInfo = [PSCustomObject]@{
            Drive            = $disk.DeviceID
            VolumeName       = if ($disk.VolumeName) { $disk.VolumeName } else { "None" }
            FileSystem       = if ($disk.FileSystem) { $disk.FileSystem } else { "Unknown" }
            TotalSizeGB      = $totalGB
            UsedSpaceGB      = $usedGB
            FreeSpaceGB      = $freeGB
            FreeSpacePercent = $freePercent
            Status           = $status
            CollectedAt      = $CollectedAt
        }
        $results += $diskInfo
        #endregion
    }
    #endregion

    Write-Success "Disk space collection completed."

    # ---------------------------------------------------------
    # Display Summary
    # ---------------------------------------------------------
    Write-Host ""
    $hCount = 0; $wCount = 0; $cCount = 0
    foreach ($r in $results) {
        if ($r.Status -eq 'Healthy') { $hCount++ }
        elseif ($r.Status -eq 'Warning') { $wCount++ }
        elseif ($r.Status -eq 'Critical') { $cCount++ }
    }

    Write-KeyValue -Key "Drives Checked" -Value $results.Count -PadLength 16
    Write-KeyValue -Key "Healthy" -Value $hCount -PadLength 16
    Write-KeyValue -Key "Warning" -Value $wCount -PadLength 16
    Write-KeyValue -Key "Critical" -Value $cCount -PadLength 16
    Write-Host ""

    # ---------------------------------------------------------
    # Export Report
    # ---------------------------------------------------------
    if ([string]::IsNullOrWhiteSpace($ExportPath)) {
        $ExportPath = Get-ToolkitReportPath -ReportName "DiskUsage"
    }

    Export-ToolkitReport `
        -InputObject $results `
        -OutputPath $ExportPath `
        -Format JSON | Out-Null
        
    Write-Info "Report:"
    Write-Host $ExportPath -ForegroundColor DarkGray
}
catch {
    Write-ErrorMessage ("[{0}] {1}" -f $_.Exception.GetType().Name, $_.Exception.Message)
    exit 1
}
