<#
.SYNOPSIS
Safely cleans temporary files.

.DESCRIPTION
Cleans temporary files from the user temp directory, system temp directory, or
a specific custom path. Validates paths thoroughly to prevent dangerous deletion.
Gracefully skips locked files and provides a detailed storage savings report.

.PARAMETER Path
Optional custom path to clean. If not provided, defaults to the user's temp directory.

.PARAMETER OlderThanDays
Only delete files older than this many days. Default is 0 (delete everything possible).

.PARAMETER SystemTemp
Switch to target the Windows system Temp folder instead of the user Temp folder.

.PARAMETER ExportPath
Optional path used to export the generated report.

.EXAMPLE
.\Clear-TempFiles.ps1

.EXAMPLE
.\Clear-TempFiles.ps1 -SystemTemp -OlderThanDays 7 -ExportPath ".\output\temp.json"

.NOTES
Project : PowerShell IT Support Toolkit
Author  : Youssef S.Elhussainy - itsjoxdev
Version : 1.0.0
#>

[CmdletBinding()]
param(
    [Parameter()]
    [ValidateNotNullOrEmpty()]
    [string]$Path,

    [Parameter()]
    [ValidateRange(0, 3650)]
    [int]$OlderThanDays = 0,

    [Parameter()]
    [switch]$SystemTemp,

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

    Write-Info "Initializing temporary file cleanup..."
    
    if ($SystemTemp) {
        if (-not (Test-Administrator)) {
            throw "System Temp cleanup requires Administrator privileges. Please run PowerShell as Administrator."
        }
    }

    Write-Section "Action Execution"

    # ---------------------------------------------------------
    # Action Execution & Data Collection
    # ---------------------------------------------------------
    #region Data Collection
    $CollectedAt = Get-ToolkitTimestamp

    # 1. Resolve Target Path
    if (-not [string]::IsNullOrWhiteSpace($Path) -and $SystemTemp) {
        throw "Cannot specify both -Path and -SystemTemp simultaneously."
    }

    $targetPath = ""
    if (-not [string]::IsNullOrWhiteSpace($Path)) {
        $targetPath = $Path
    } elseif ($SystemTemp) {
        $targetPath = $env:SystemRoot + "\Temp"
    } else {
        $targetPath = [System.IO.Path]::GetTempPath()
    }

    # Ensure no trailing slashes mess up root detection, but resolve cleanly
    try {
        $resolvedPathObj = Resolve-Path -LiteralPath $targetPath -ErrorAction Stop
        $targetPath = $resolvedPathObj.Path
    } catch {
        throw "Failed to resolve target path '$targetPath'. Path may not exist."
    }

    $targetItem = Get-Item -LiteralPath $targetPath -ErrorAction Stop
    if (-not $targetItem.PSIsContainer) {
        throw "Target path '$targetPath' is a file, not a directory. Aborting for safety."
    }

    # Safety constraint: Do not delete root directories or critical system folders
    $rootPath = [System.IO.Path]::GetPathRoot($targetPath)
    $systemFolders = @(
        $rootPath,
        $env:SystemRoot,
        $env:ProgramFiles,
        ${env:ProgramFiles(x86)},
        $env:ProgramData,
        [System.Environment]::GetFolderPath('UserProfile')
    ) | Where-Object { -not [string]::IsNullOrWhiteSpace($_) }

    foreach ($folder in $systemFolders) {
        if ($targetPath.TrimEnd('\') -eq $folder.TrimEnd('\')) {
            throw "Target path '$targetPath' is a protected system directory. Aborting dangerous operation."
        }
    }

    # Protect descendants of Windows, EXCEPT Windows\Temp
    $normalizedTarget = [System.IO.Path]::GetFullPath($targetPath).TrimEnd('\')
    $windowsRoot = [System.IO.Path]::GetFullPath($env:SystemRoot).TrimEnd('\')
    $windowsTemp = Join-Path $windowsRoot "Temp"
    
    $isWindowsChild = ($normalizedTarget -eq $windowsRoot) -or $normalizedTarget.StartsWith($windowsRoot + '\', [StringComparison]::OrdinalIgnoreCase)
    $isWindowsTempOrDescendant = ($normalizedTarget -eq $windowsTemp) -or $normalizedTarget.StartsWith($windowsTemp + '\', [StringComparison]::OrdinalIgnoreCase)
    
    if ($isWindowsChild -and -not $isWindowsTempOrDescendant) {
        throw "Target path '$targetPath' is a protected Windows sub-directory. Aborting dangerous operation."
    }

    Write-Info "Target directory: $targetPath"

    $cutoffDate = (Get-Date).AddDays(-$OlderThanDays)
    
    $filesScanned = 0
    $filesDeleted = 0
    $filesFailed = 0
    $bytesFreed = 0

    # Retrieve all files recursively, silently continuing on access denied folders
    $files = Get-ChildItem -LiteralPath $targetPath -File -Recurse -ErrorAction SilentlyContinue -ErrorVariable enumErrors | Where-Object { $_.LastWriteTime -lt $cutoffDate }

    # Track enumeration errors as failures to prevent misleading success reports
    if ($null -ne $enumErrors) {
        $filesFailed += @($enumErrors).Count
    }

    foreach ($file in $files) {
        $filesScanned++
        
        try {
            # Read metadata inside the try block to prevent race conditions 
            # if the file disappears or becomes inaccessible
            $size = $file.Length
            Remove-Item -LiteralPath $file.FullName -Force -ErrorAction Stop
            $filesDeleted++
            $bytesFreed += $size
        } catch {
            $filesFailed++
        }
    }

    $megabytesFreed = [math]::Round($bytesFreed / 1MB, 2)
    
    $status = "Success"
    if ($filesScanned -eq 0 -and $filesFailed -eq 0) {
        $status = "NothingToClean"
    } elseif ($filesFailed -gt 0 -and $filesDeleted -gt 0) {
        $status = "Partial"
    } elseif ($filesFailed -gt 0 -and $filesDeleted -eq 0) {
        $status = "Failed"
    }
    #endregion

    # ---------------------------------------------------------
    # Build Result Object
    # ---------------------------------------------------------
    #region Build Result Object
    $resultInfo = [PSCustomObject]@{
        TargetPath     = $targetPath
        FilesScanned   = $filesScanned
        FilesDeleted   = $filesDeleted
        FilesFailed    = $filesFailed
        BytesFreed     = $bytesFreed
        MegabytesFreed = $megabytesFreed
        Status         = $status
        CollectedAt    = $CollectedAt
    }
    #endregion

    if ($status -eq "Success" -or $status -eq "Partial") {
        Write-Success "Cleanup finished. Freed $megabytesFreed MB."
    } else {
        Write-Info "Cleanup finished with status: $status."
    }

    # ---------------------------------------------------------
    # Display System Report
    # ---------------------------------------------------------
    #region Display System Report
    Show-SystemReport `
        -Title "TEMP FILES CLEANUP REPORT" `
        -InputObject $resultInfo
    #endregion

    # ---------------------------------------------------------
    # Export Report
    # ---------------------------------------------------------
    #region Export Report
    if (-not [string]::IsNullOrWhiteSpace($ExportPath)) {
        Export-ToolkitReport `
            -InputObject $resultInfo `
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
