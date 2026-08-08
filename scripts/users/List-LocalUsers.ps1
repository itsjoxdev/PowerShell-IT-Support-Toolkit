<#
.SYNOPSIS
Lists all local Windows user accounts.

.DESCRIPTION
Generates a technician-friendly inventory of local Windows user accounts.
This is a read-only script and does not modify any accounts.

.PARAMETER ExportPath
Optional path used to export the generated report.

.EXAMPLE
.\List-LocalUsers.ps1

.EXAMPLE
.\List-LocalUsers.ps1 -ExportPath ".\output\LocalUsers.json"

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

    Write-Info "Enumerating local user accounts..."
    Write-Section "Action Execution"

    # ---------------------------------------------------------
    # Data Collection
    # ---------------------------------------------------------
    #region Data Collection
    $users = Get-LocalUser -ErrorAction Stop

    if (-not $users) {
        Write-Info "No local users found."
    }

    $results = @(
        foreach ($user in $users) {
            $CollectedAt = Get-ToolkitTimestamp
            
            [PSCustomObject]@{
                UserName        = if ($null -ne $user.Name) { $user.Name } else { "Unknown" }
                FullName        = if ($null -ne $user.FullName) { $user.FullName } else { "" }
                Description     = if ($null -ne $user.Description) { $user.Description } else { "" }
                Enabled         = if ($null -ne $user.Enabled) { $user.Enabled } else { "Unknown" }
                PasswordLastSet = if ($null -ne $user.PasswordLastSet) { $user.PasswordLastSet.ToString("yyyy-MM-dd HH:mm:ss") } else { "Unknown" }
                AccountExpires  = if ($null -ne $user.AccountExpires) { $user.AccountExpires.ToString("yyyy-MM-dd HH:mm:ss") } else { "Never" }
                CollectedAt     = $CollectedAt
            }
        }
    )
    #endregion

    Write-Success "Found $($results.Count) local user accounts."

    # ---------------------------------------------------------
    # Display System Report
    # ---------------------------------------------------------
    #region Display System Report
    foreach ($res in $results) {
        Show-SystemReport `
            -Title "LOCAL USER: $($res.UserName)" `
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
