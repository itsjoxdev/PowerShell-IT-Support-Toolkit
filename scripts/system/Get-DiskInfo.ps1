<#
.SYNOPSIS
Retrieves current system disk information.

.DESCRIPTION
Collects hardware details about all local logical disks, including size, 
free space, used space, and usage percentages.

.PARAMETER ExportPath
Optional path used to export the generated report.

.EXAMPLE
.\Get-DiskInfo.ps1

.EXAMPLE
.\Get-DiskInfo.ps1 -ExportPath ".\output\DiskInfo.json"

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

    Write-Info "Collecting disk information..."
    Write-Section "Data Collection"

    # ---------------------------------------------------------
    # Data Collection
    # ---------------------------------------------------------
    #region Data Collection
    $disks = Get-CimInstance -ClassName Win32_LogicalDisk -Filter "DriveType=3"
    
    if (-not $disks) {
        throw "Unable to retrieve system disk information."
    }

    $diskInfoList = [System.Collections.Generic.List[PSObject]]::new()
    $CollectedAt = Get-ToolkitTimestamp

    $disks = $disks | Sort-Object DeviceID

    foreach ($disk in $disks) {
        $totalBytes = $disk.Size
        $freeBytes  = $disk.FreeSpace

        if ($null -eq $totalBytes -or $totalBytes -eq 0) {
            continue
        }

        $TotalSizeGB = [math]::Round(($totalBytes / 1GB), 2)
        $FreeSpaceGB = [math]::Round(($freeBytes / 1GB), 2)
        $usedBytes = $totalBytes - $freeBytes
        $UsedSpaceGB = [math]::Round(($usedBytes / 1GB), 2)

        $UsedSpacePercent = [math]::Round((($usedBytes / $totalBytes) * 100), 2)
        $FreeSpacePercent = [math]::Round((($freeBytes / $totalBytes) * 100), 2)

        $diskObj = [PSCustomObject]@{
            DriveLetter       = $disk.DeviceID
            VolumeLabel       = if ([string]::IsNullOrWhiteSpace($disk.VolumeName)) {
                "No Label"
            } else {
                $disk.VolumeName
            }
            FileSystem        = $disk.FileSystem
            DriveType         = "Local Disk"
            TotalSizeGB       = $TotalSizeGB
            FreeSpaceGB       = $FreeSpaceGB
            UsedSpaceGB       = $UsedSpaceGB
            FreeSpacePercent  = $FreeSpacePercent
            UsedSpacePercent  = $UsedSpacePercent
            CollectedAt       = $CollectedAt
        }
        
        $null = $diskInfoList.Add($diskObj)
    }

    if ($diskInfoList.Count -eq 0) {
        throw "No valid local disks were found."
    }
    #endregion

    Write-Success "Disk information collected successfully."

    # ---------------------------------------------------------
    # Display System Report
    # ---------------------------------------------------------
    #region Display System Report
    foreach ($diskInfo in $diskInfoList) {
        Show-SystemReport `
            -Title "DISK INFORMATION" `
            -InputObject $diskInfo
    }
    #endregion

    # ---------------------------------------------------------
    # Export Report
    # ---------------------------------------------------------
    #region Export Report
    if (-not [string]::IsNullOrWhiteSpace($ExportPath)) {
        Export-ToolkitReport `
            -InputObject $diskInfoList `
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
