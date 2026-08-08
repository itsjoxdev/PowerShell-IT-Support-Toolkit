<#
.SYNOPSIS
Finds large files under a specified directory.

.DESCRIPTION
Recursively searches a directory for files exceeding a specified minimum size.
Produces a technician-friendly report sorted by size descending. Gracefully
handles inaccessible directories and files.

.PARAMETER Path
The target directory to scan.

.PARAMETER MinimumSizeMB
The minimum file size in Megabytes to include in the report. Default is 100.

.PARAMETER Top
The maximum number of files to return. Default is 50.

.PARAMETER ExportPath
Optional path used to export the generated report.

.EXAMPLE
.\Find-LargeFile.ps1 -Path "C:\Users"

.EXAMPLE
.\Find-LargeFile.ps1 -Path "D:\" -MinimumSizeMB 500 -Top 10 -ExportPath ".\output\largefiles.json"

.NOTES
Project : PowerShell IT Support Toolkit
Author  : Youssef S.Elhussainy - itsjoxdev
Version : 1.0.0
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [ValidateNotNullOrEmpty()]
    [string]$Path,

    [Parameter()]
    [ValidateRange(1, 1048576)]
    [int]$MinimumSizeMB = 100,

    [Parameter()]
    [ValidateRange(1, 10000)]
    [int]$Top = 50,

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

    Write-Info "Searching for files > ${MinimumSizeMB}MB in: $Path (Top $Top)..."
    Write-Section "Action Execution"

    # ---------------------------------------------------------
    # Action Execution & Data Collection
    # ---------------------------------------------------------
    #region Data Collection
    $CollectedAt = Get-ToolkitTimestamp

    # 1. Validate Target Path
    try {
        $resolvedPathObj = Resolve-Path -LiteralPath $Path -ErrorAction Stop
        $resolvedPath = $resolvedPathObj.Path
    } catch {
        throw "Failed to resolve path '$Path'. Ensure it exists."
    }

    $targetItem = Get-Item -LiteralPath $resolvedPath -ErrorAction Stop
    if (-not $targetItem.PSIsContainer) {
        throw "Target path '$resolvedPath' is a file, not a directory."
    }

    $minSizeBytes = [long]$MinimumSizeMB * 1MB

    # 2. Retrieve Files
    # Use SilentlyContinue to gracefully skip access denied folders
    $enumErrors = @()
    $files = Get-ChildItem -LiteralPath $resolvedPath -File -Recurse -ErrorAction SilentlyContinue -ErrorVariable enumErrors | 
             Where-Object { $_.Length -ge $minSizeBytes } | 
             Sort-Object -Property Length -Descending | 
             Select-Object -First $Top

    $results = @(
        if ($files) {
            foreach ($file in @($files)) {
                $sizeMB = [math]::Round($file.Length / 1MB, 2)
                
                [PSCustomObject]@{
                    FileName     = $file.Name
                    FullPath     = $file.FullName
                    Directory    = $file.DirectoryName
                    SizeBytes    = $file.Length
                    SizeMB       = $sizeMB
                    LastModified = $file.LastWriteTime.ToString("yyyy-MM-dd HH:mm:ss")
                    CollectedAt  = $CollectedAt
                }
            }
        }
    )
    #endregion

    if ($results.Count -gt 0) {
        Write-Success "Found $($results.Count) large files."
    } else {
        Write-Info "No files found matching the criteria."
    }

    if ($null -ne $enumErrors -and $enumErrors.Count -gt 0) {
        Write-WarningMessage "Encountered $($enumErrors.Count) inaccessible directories/files during scan."
    }

    # ---------------------------------------------------------
    # Display System Report
    # ---------------------------------------------------------
    #region Display System Report
    foreach ($res in $results) {
        Show-SystemReport `
            -Title "LARGE FILE: $($res.FileName)" `
            -InputObject $res
    }
    #endregion

    # ---------------------------------------------------------
    # Export Report
    # ---------------------------------------------------------
    #region Export Report
    if (-not [string]::IsNullOrWhiteSpace($ExportPath)) {
        Export-ToolkitReport `
            -InputObject $results `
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
