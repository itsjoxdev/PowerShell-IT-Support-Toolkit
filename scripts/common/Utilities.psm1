<#
.SYNOPSIS
General utilities for the PowerShell IT Support Toolkit.

.DESCRIPTION
Provides generic, reusable utility functions across the toolkit, including path resolution and safety checks.
#>

Set-StrictMode -Version Latest

# -----------------------------------------------------------------------------
# Path & Safety Utilities
# -----------------------------------------------------------------------------

function Test-IsReparsePoint {
    <#
    .SYNOPSIS
    Tests whether a given file or directory is a reparse point (e.g., symbolic link, junction).
    
    .DESCRIPTION
    Safely resolves the item and evaluates its attributes to determine if it is a reparse point.
    Returns $true if it is, $false otherwise.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$Path
    )

    try {
        $item = Get-Item -LiteralPath $Path -ErrorAction Stop
        return ($item.Attributes -match 'ReparsePoint')
    } catch {
        throw "Failed to evaluate path for ReparsePoint: $($_.Exception.Message)"
    }
}

function Resolve-ToolkitPath {
    <#
    .SYNOPSIS
    Resolves an absolute path securely.
    
    .DESCRIPTION
    Resolves a path to its absolute location, throwing an error if the path does not exist.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$Path
    )

    try {
        $resolved = Resolve-Path -LiteralPath $Path -ErrorAction Stop
        return $resolved.Path
    } catch {
        throw "Failed to resolve path '$Path': $($_.Exception.Message)"
    }
}

# -----------------------------------------------------------------------------
# Module Exports
# -----------------------------------------------------------------------------

Export-ModuleMember -Function @(
    'Test-IsReparsePoint',
    'Resolve-ToolkitPath'
)
