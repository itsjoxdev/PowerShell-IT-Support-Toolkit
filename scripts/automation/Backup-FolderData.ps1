<#
.SYNOPSIS
Safely backs up a user-selected folder to a destination path.

.DESCRIPTION
Backs up a source folder to a destination folder. Prevents recursive copying,
handles locked files gracefully, and tracks metrics for reporting.

.PARAMETER SourcePath
The source directory to back up.

.PARAMETER DestinationPath
The root directory where the backup should be created.

.PARAMETER IncludeSubfolders
If specified, subfolders are recursively backed up.

.PARAMETER Overwrite
If specified, overwrites existing files in the destination.

.PARAMETER ExportPath
Optional report export path.

.PARAMETER Format
Optional export format. Supported values are JSON or CSV. Defaults to JSON.

.EXAMPLE
.\Backup-FolderData.ps1 -SourcePath "C:\Data" -DestinationPath "D:\Backups" -IncludeSubfolders
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)]
    [ValidateNotNullOrEmpty()]
    [string]$SourcePath,

    [Parameter(Mandatory=$true)]
    [ValidateNotNullOrEmpty()]
    [string]$DestinationPath,

    [Parameter()]
    [switch]$IncludeSubfolders,

    [Parameter()]
    [switch]$Overwrite,

    [Parameter()]
    [ValidateNotNullOrEmpty()]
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

    Write-Info "Starting Backup-FolderData process..."

    # Validate Source
    if (-not (Test-Path -Path $SourcePath -PathType Container)) {
        throw "SourcePath does not exist or is not a directory: $SourcePath"
    }

    $srcInfo = Get-Item -Path $SourcePath
    if ($srcInfo.Attributes -match 'ReparsePoint') {
        throw "Safety Violation: SourcePath is a reparse point (symbolic link or junction). Aborting to prevent backup of unintended locations."
    }
    $srcFullName = $srcInfo.FullName.TrimEnd('\')

    # Ensure destination path is usable
    if (Test-Path -Path $DestinationPath) {
        $destRootInfo = Get-Item -LiteralPath $DestinationPath
        if (-not $destRootInfo.PSIsContainer) {
            throw "DestinationPath exists but is not a directory: $DestinationPath"
        }
        if ($destRootInfo.Attributes -match 'ReparsePoint') {
            throw "Safety Violation: DestinationPath is a reparse point (symbolic link or junction). Aborting to prevent backup to unintended locations."
        }
        $destRootFullName = $destRootInfo.FullName.TrimEnd('\')
    } else {
        $destRootFullName = [System.IO.Path]::GetFullPath($ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($DestinationPath)).TrimEnd('\')
    }

    # Generate unique backup directory name based on timestamp and source folder name
    $timestamp = (Get-Date).ToString("yyyyMMdd_HHmmss")
    $backupFolderName = "{0}_{1}" -f $srcInfo.Name, $timestamp
    $targetPath = Join-Path -Path $destRootFullName -ChildPath $backupFolderName
    
    # Path validation for safety
    $srcCheck = $srcFullName + '\'
    $destCheck = $destRootFullName + '\'
    $tgtCheck = $targetPath + '\'
    
    if ($srcCheck.Equals($destCheck, [StringComparison]::OrdinalIgnoreCase)) {
        throw "Safety Violation: Source and Destination paths are identical."
    }

    if ($tgtCheck.StartsWith($srcCheck, [StringComparison]::OrdinalIgnoreCase) -and $IncludeSubfolders) {
        throw "Safety Violation: Generated backup target is inside the Source, which causes an infinite recursive loop during subfolder backup."
    }
    
    $counter = 1
    while (Test-Path -Path $targetPath) {
        $backupFolderName = "{0}_{1}_{2}" -f $srcInfo.Name, $timestamp, $counter
        $targetPath = Join-Path -Path $destRootFullName -ChildPath $backupFolderName
        $counter++
    }

    # Create destination
    if (-not (Test-Path -Path $targetPath)) {
        New-Item -Path $targetPath -ItemType Directory -Force | Out-Null
    }

    Write-Section "Backup Details"
    Write-KeyValue -Key "Source" -Value $srcFullName
    Write-KeyValue -Key "Destination" -Value $targetPath
    Write-KeyValue -Key "IncludeSubfolders" -Value $IncludeSubfolders
    Write-KeyValue -Key "Overwrite" -Value $Overwrite

    # Initialize counters
    $filesScanned = 0
    $filesCopied = 0
    $filesFailed = 0
    $bytesCopied = 0

    $status = "Success"

    Write-Section "Copying Data"

    $itemsToCopy = @()
    $enumErrors = $null
    if ($IncludeSubfolders) {
        $itemsToCopy = Get-ChildItem -Path $srcFullName -Recurse -File -Force -Attributes !ReparsePoint -ErrorAction SilentlyContinue -ErrorVariable enumErrors
    } else {
        $itemsToCopy = Get-ChildItem -Path $srcFullName -File -Force -Attributes !ReparsePoint -ErrorAction SilentlyContinue -ErrorVariable enumErrors
    }

    if ($null -ne $enumErrors -and $enumErrors.Count -gt 0) {
        $status = "Partial"
        foreach ($err in $enumErrors) {
            Write-WarningMessage "Enumeration error: $($err.Exception.Message)"
        }
    }

    # Ensure $itemsToCopy is processed correctly even if it's a scalar or null
    $itemsArray = @()
    if ($null -ne $itemsToCopy) {
        if ($itemsToCopy -is [array]) {
            $itemsArray = $itemsToCopy
        } else {
            $itemsArray = @($itemsToCopy)
        }
    }

    foreach ($item in $itemsArray) {
        $filesScanned++
        
        $relPath = $item.FullName.Substring($srcFullName.Length + 1)
        $destItemPath = Join-Path -Path $targetPath -ChildPath $relPath
        $destItemDir = Split-Path -Path $destItemPath -Parent

        try {
            if (-not (Test-Path -Path $destItemDir)) {
                New-Item -Path $destItemDir -ItemType Directory -Force | Out-Null
            }

            if ((Test-Path -Path $destItemPath) -and (-not $Overwrite)) {
                $filesFailed++
                $status = "Partial"
                Write-WarningMessage "Skipping existing file (Overwrite not specified): $relPath"
                continue
            }

            Copy-Item -Path $item.FullName -Destination $destItemPath -Force -ErrorAction Stop
            $filesCopied++
            $bytesCopied += $item.Length
        } catch {
            $filesFailed++
            $status = "Partial"
            Write-ErrorMessage "Failed to copy '$relPath': $($_.Exception.Message)"
        }
    }

    if ($filesScanned -eq 0) {
        if ($status -eq "Partial") {
            $status = "Failed"
            Write-ErrorMessage "Enumeration failed and no files were copied."
        } else {
            $status = "NothingToBackup"
            Write-WarningMessage "No files were found in the source directory."
        }
    } elseif ($filesFailed -eq $filesScanned -and $filesScanned -gt 0) {
        $status = "Failed"
        Write-ErrorMessage "All files failed to copy."
    }

    Write-Section "Backup Summary"

    $resultInfo = [PSCustomObject]@{
        CollectedAt       = Get-ToolkitTimestamp
        Status            = $status
        SourcePath        = $srcFullName
        DestinationPath   = $destRootFullName
        BackupPath        = $targetPath
        FilesScanned      = $filesScanned
        FilesCopied       = $filesCopied
        FilesFailed       = $filesFailed
        BytesCopied       = $bytesCopied
        IncludeSubfolders = $IncludeSubfolders
        Overwrite         = $Overwrite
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
