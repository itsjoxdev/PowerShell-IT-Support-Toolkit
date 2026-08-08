<#
.SYNOPSIS
Safely disable a local Windows user account.

.DESCRIPTION
Validates the user exists, checks if it is already disabled, disables the account,
and verifies the final state.

.PARAMETER UserName
The exact name of the local user account to disable.

.PARAMETER ExportPath
Optional path used to export the generated report.

.EXAMPLE
.\Disable-User.ps1 -UserName "TestUser"

.EXAMPLE
.\Disable-User.ps1 -UserName "TestUser" -ExportPath ".\output\DisableUser.json"

.NOTES
Project : PowerShell IT Support Toolkit
Author  : Youssef S.Elhussainy - itsjoxdev
Version : 1.0.0
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [ValidateNotNullOrEmpty()]
    [string]$UserName,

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

    Write-Info "Disabling local user: $UserName..."
    Write-Section "Action Execution"

    # ---------------------------------------------------------
    # Validation & Action Execution
    # ---------------------------------------------------------
    #region Action Execution
    if (-not (Test-Administrator)) {
        throw "Modifying local user accounts requires Administrator privileges. Please run PowerShell as Administrator."
    }

    try {
        $user = Get-LocalUser -Name $UserName -ErrorAction Stop
    } catch {
        if ($_.CategoryInfo.Category -eq 'ObjectNotFound') {
            throw "Local user '$UserName' was not found on the system."
        }
        throw
    }

    $previousState = if ($user.Enabled) { "Enabled" } else { "Disabled" }

    if (-not $user.Enabled) {
        Write-WarningMessage "User '$UserName' is already disabled. No action taken."
        $finalState = "Disabled"
        $status = "NoChange"
    }
    else {
        Disable-LocalUser -Name $UserName -ErrorAction Stop
        
        # Verify post-action state
        $user = Get-LocalUser -Name $UserName -ErrorAction Stop
        if ($user.Enabled) {
            throw "Failed to disable user '$UserName'. The account is still enabled."
        }
        
        $finalState = "Disabled"
        $status = "Success"
        Write-Success "User '$UserName' disabled successfully."
    }
    #endregion

    # ---------------------------------------------------------
    # Build Result Object
    # ---------------------------------------------------------
    #region Build Result Object
    $CollectedAt = Get-ToolkitTimestamp

    $resultInfo = [PSCustomObject]@{
        UserName        = $user.Name
        PreviousState   = $previousState
        RequestedAction = "Disable"
        FinalState      = $finalState
        Status          = $status
        CollectedAt     = $CollectedAt
    }
    #endregion

    # ---------------------------------------------------------
    # Display System Report
    # ---------------------------------------------------------
    #region Display System Report
    Show-SystemReport `
        -Title "USER DISABLE" `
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
