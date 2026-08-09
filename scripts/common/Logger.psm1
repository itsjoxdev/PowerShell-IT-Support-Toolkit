<#
.SYNOPSIS
File logging module for the PowerShell IT Support Toolkit.

.DESCRIPTION
Provides standard file logging capabilities for automated and long-running scripts,
maintaining a consistent log format with standard log levels.
#>

Set-StrictMode -Version Latest

# -----------------------------------------------------------------------------
# File Logging
# -----------------------------------------------------------------------------

function Write-ToolkitLog {
    <#
    .SYNOPSIS
    Appends a formatted log entry to a specified log file.
    
    .DESCRIPTION
    Appends a log entry to a file. Automatically creates the parent directory if it does not exist.
    Will not overwrite existing logs, only appends.
    
    .PARAMETER Message
    The log message text.
    
    .PARAMETER Level
    The severity level of the log entry. Default is 'INFO'.
    
    .PARAMETER LogPath
    The path to the log file. Defaults to '%LOCALAPPDATA%\PowerShell-IT-Support-Toolkit\logs\toolkit.log'.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$Message,

        [Parameter()]
        [ValidateSet('INFO', 'SUCCESS', 'WARNING', 'ERROR')]
        [string]$Level = 'INFO',

        [Parameter()]
        [string]$LogPath
    )

    try {
        if ([string]::IsNullOrWhiteSpace($LogPath)) {
            $CommonModule = Join-Path $PSScriptRoot "Common.psm1"
            if (-not (Get-Command Get-ToolkitLogPath -ErrorAction SilentlyContinue)) {
                Import-Module $CommonModule -Force
            }
            $LogPath = Get-ToolkitLogPath
        }

        # Format the timestamp independently to avoid circular dependency on Common.psm1
        $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
        $logEntry = "[{0}] [{1,-7}] {2}" -f $timestamp, $Level, $Message

        $dir = Split-Path -Path $LogPath -Parent
        if (-not [string]::IsNullOrWhiteSpace($dir) -and -not (Test-Path -LiteralPath $dir)) {
            $null = New-Item -ItemType Directory -Path $dir -Force -ErrorAction Stop
        }

        Add-Content -LiteralPath $LogPath -Value $logEntry -Encoding UTF8 -ErrorAction Stop
    } catch {
        # Fallback to Write-Warning to prevent the script from crashing if log file is locked, path is invalid, or permissions are denied
        Write-Warning "Failed to write to toolkit log file '$LogPath': $($_.Exception.Message)"
    }
}

# -----------------------------------------------------------------------------
# Module Exports
# -----------------------------------------------------------------------------

Export-ModuleMember -Function @(
    'Write-ToolkitLog'
)
