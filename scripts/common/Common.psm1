<#
.SYNOPSIS
Common utility functions for the PowerShell IT Support Toolkit.

.DESCRIPTION
This module provides reusable helper functions shared across all scripts
in the PowerShell IT Support Toolkit project.

.NOTES
Author  : Jox
Version : 1.1.0
#>

Set-StrictMode -Version Latest

# -----------------------------------------------------------------------------
# Date & Time Utilities
# -----------------------------------------------------------------------------

function Get-ToolkitTimestamp {
    <#
    .SYNOPSIS
    Returns the current timestamp.
    
    .DESCRIPTION
    Returns the current timestamp formatted as yyyy-MM-dd HH:mm:ss.
    #>
    [CmdletBinding()]
    param(
        [Parameter()]
        [string]$Format = "yyyy-MM-dd HH:mm:ss"
    )

    return (Get-Date -Format $Format)
}

# -----------------------------------------------------------------------------
# Console Output & Formatting
# -----------------------------------------------------------------------------

function Show-Banner {
    <#
    .SYNOPSIS
    Displays the standard toolkit script banner.
    #>
    [CmdletBinding()]
    param (
        [Parameter()]
        [string]$ScriptName = $($MyInvocation.PSCommandPath | Split-Path -Leaf),
        [Parameter()]
        [string]$Version = "1.0.0"
    )

    Write-Host ""
    Write-Host "============================================================" -ForegroundColor Cyan
    Write-Host "             PowerShell IT Support Toolkit" -ForegroundColor Cyan
    Write-Host "============================================================" -ForegroundColor Cyan
    Write-Host (" Script  : {0}" -f $ScriptName) -ForegroundColor White
    Write-Host (" Version : {0}" -f $Version) -ForegroundColor White
    Write-Host (" Date    : {0}" -f (Get-ToolkitTimestamp)) -ForegroundColor DarkGray
    Write-Host "============================================================" -ForegroundColor Cyan
    Write-Host ""
}

function Write-Info {
    <#
    .SYNOPSIS
    Displays an informational message.
    #>
    [CmdletBinding()]
    param (
        [Parameter(Mandatory)]
        [string]$Message
    )

    Write-Host "[INFO]    $Message" -ForegroundColor Cyan
}

function Write-Success {
    <#
    .SYNOPSIS
    Displays a success message.
    #>
    [CmdletBinding()]
    param (
        [Parameter(Mandatory)]
        [string]$Message
    )

    Write-Host "[SUCCESS] $Message" -ForegroundColor Green
}

function Write-WarningMessage {
    <#
    .SYNOPSIS
    Displays a warning message.
    #>
    [CmdletBinding()]
    param (
        [Parameter(Mandatory)]
        [string]$Message
    )

    Write-Host "[WARNING] $Message" -ForegroundColor Yellow
}

function Write-ErrorMessage {
    <#
    .SYNOPSIS
    Displays an error message.
    #>
    [CmdletBinding()]
    param (
        [Parameter(Mandatory)]
        [string]$Message
    )

    Write-Host "[ERROR]   $Message" -ForegroundColor Red
}

function Write-Section {
    <#
    .SYNOPSIS
    Displays a section header.
    
    .DESCRIPTION
    Displays a section header consistently for console output.
    
    .PARAMETER Title
    The title of the section.
    #>
    [CmdletBinding()]
    param (
        [Parameter(Mandatory)]
        [string]$Title
    )

    Write-Host "------------------------------------------------------------" -ForegroundColor Cyan
    Write-Host $Title -ForegroundColor White
    Write-Host "------------------------------------------------------------" -ForegroundColor Cyan
}

function Write-KeyValue {
    <#
    .SYNOPSIS
    Prints aligned key/value pairs.
    
    .DESCRIPTION
    Prints aligned key/value pairs for clean output. The spacing should remain aligned.
    
    .PARAMETER Key
    The key name.
    
    .PARAMETER Value
    The value to display.
    
    .PARAMETER PadLength
    The padding length for the key to ensure alignment.
    #>
    [CmdletBinding()]
    param (
        [Parameter(Mandatory)]
        [string]$Key,

        [Parameter(Mandatory)]
        [string]$Value,

        [Parameter()]
        [int]$PadLength = 14
    )

    $paddedKey = $Key.PadRight($PadLength)
    Write-Host ("{0} : {1}" -f $paddedKey, $Value) -ForegroundColor White
}

function Show-ToolkitHeader {
    <#
    .SYNOPSIS
    Displays the toolkit header.
    #>
    [CmdletBinding()]
    param()

    Write-Host ""
    Write-Host "============================================================" -ForegroundColor Cyan
    Write-Host "PowerShell IT Support Toolkit" -ForegroundColor White
    Write-Host "============================================================" -ForegroundColor Cyan
}

function Show-SystemReport {
    <#
    .SYNOPSIS
    Displays a PSCustomObject in a clean IT Support report format.
    
    .DESCRIPTION
    Renders an object passed to it in a cleanly formatted console layout.
    Does not hardcode logic, simply reads properties from the input object.
    
    .PARAMETER InputObject
    The PSCustomObject containing the report information.
    #>
    [CmdletBinding()]
    param (
        [Parameter(Mandatory)]
        [PSCustomObject]$InputObject,
        
        [Parameter()]
        [string]$Title = "SYSTEM INFORMATION"
    )

    Show-ToolkitHeader
    Write-Host ""
    Write-Host $Title -ForegroundColor Cyan
    Write-Host ""

    $properties = $InputObject.PSObject.Properties
    
    if ($properties) {
        $maxKeyLength = 14
        foreach ($prop in $properties) {
            if ($prop.Name.Length -gt $maxKeyLength) {
                $maxKeyLength = $prop.Name.Length
            }
        }

        foreach ($prop in $properties) {
            $val = if ($null -ne $prop.Value) { $prop.Value.ToString() } else { "" }
            Write-KeyValue -Key $prop.Name -Value $val -PadLength $maxKeyLength
        }
    }

    Write-Host ""
    Write-Host "============================================================" -ForegroundColor Cyan
}

# -----------------------------------------------------------------------------
# System & Security Utilities
# -----------------------------------------------------------------------------

function Test-Administrator {
    <#
    .SYNOPSIS
    Checks if the current session is running with Administrator privileges.
    #>
    [CmdletBinding()]
    param ()

    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = New-Object Security.Principal.WindowsPrincipal($identity)

    return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

# -----------------------------------------------------------------------------
# File & Export Utilities
# -----------------------------------------------------------------------------

function Initialize-OutputDirectory {
    <#
    .SYNOPSIS
    Ensures the output directory exists.
    #>
    [CmdletBinding()]
    param (
        [Parameter()]
        [string]$Path = (Join-Path $env:LOCALAPPDATA "PowerShell-IT-Support-Toolkit")
    )

    $resolvedPath = Resolve-Path $Path -ErrorAction SilentlyContinue

    if (-not $resolvedPath) {
        New-Item -ItemType Directory -Path $Path -Force | Out-Null
        Write-Success "Output directory created: $Path"
        $resolvedPath = Resolve-Path $Path
    }
    else {
        Write-Info "Output directory already exists."
    }

    return $resolvedPath.Path
}

function Get-ToolkitReportPath {
    <#
    .SYNOPSIS
    Gets a standard path for a generated report.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$ReportName,
        [Parameter()]
        [string]$Extension = "json"
    )
    
    $outDir = Initialize-OutputDirectory -Path (Join-Path $env:LOCALAPPDATA "PowerShell-IT-Support-Toolkit\reports")
    $ts = Get-ToolkitTimestamp -Format "yyyy-MM-dd-HHmmss"
    return Join-Path $outDir "$ReportName-$ts.$Extension"
}

function Get-ToolkitExportPath {
    <#
    .SYNOPSIS
    Gets a standard path for a generated export.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$ExportName,
        [Parameter()]
        [string]$Extension = "json"
    )
    
    $outDir = Initialize-OutputDirectory -Path (Join-Path $env:LOCALAPPDATA "PowerShell-IT-Support-Toolkit\exports")
    $ts = Get-ToolkitTimestamp -Format "yyyy-MM-dd-HHmmss"
    return Join-Path $outDir "$ExportName-$ts.$Extension"
}

function Get-ToolkitLogPath {
    <#
    .SYNOPSIS
    Gets the centralized path for the toolkit log file.
    #>
    [CmdletBinding()]
    param()
    
    $outDir = Initialize-OutputDirectory -Path (Join-Path $env:LOCALAPPDATA "PowerShell-IT-Support-Toolkit\logs")
    return Join-Path $outDir "toolkit.log"
}

function Export-ToolkitReport {
    <#
    .SYNOPSIS
    Exports a PSCustomObject to JSON or CSV.
    
    .DESCRIPTION
    Exports a given PSCustomObject to a specified format (JSON or CSV). 
    Automatically creates the output directory if needed.
    
    .PARAMETER InputObject
    The PSCustomObject to export.
    
    .PARAMETER OutputPath
    The destination file path.
    
    .PARAMETER Format
    The export format (JSON or CSV).
    #>
    [CmdletBinding()]
    param (
        [Parameter(Mandatory)]
        [ValidateNotNull()]
        $InputObject,

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$OutputPath,

        [Parameter(Mandatory)]
        [ValidateSet('JSON', 'CSV')]
        [string]$Format
    )

    $directory = Split-Path -Path $OutputPath -Parent
    if (-not [string]::IsNullOrWhiteSpace($directory)) {
        if (-not (Test-Path -Path $directory)) {
            New-Item -ItemType Directory -Path $directory -Force | Out-Null
        }
    }

    if ($Format -eq 'JSON') {
        $InputObject | ConvertTo-Json -Depth 10 | Out-File -FilePath $OutputPath -Encoding UTF8 -Force
    }
    elseif ($Format -eq 'CSV') {
        $InputObject | Export-Csv -Path $OutputPath -NoTypeInformation -Encoding UTF8 -Force
    }

    return (Get-Item -Path $OutputPath).FullName
}

# -----------------------------------------------------------------------------
# Module Exports
# -----------------------------------------------------------------------------

Export-ModuleMember -Function @(
    'Get-ToolkitTimestamp',
    'Show-Banner',
    'Write-Info',
    'Write-Success',
    'Write-WarningMessage',
    'Write-ErrorMessage',
    'Write-Section',
    'Write-KeyValue',
    'Show-ToolkitHeader',
    'Show-SystemReport',
    'Test-Administrator',
    'Initialize-OutputDirectory',
    'Get-ToolkitReportPath',
    'Get-ToolkitExportPath',
    'Get-ToolkitLogPath',
    'Export-ToolkitReport'
)