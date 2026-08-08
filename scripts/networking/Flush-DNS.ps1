<#
.SYNOPSIS
Safely flushes the local DNS resolver cache.

.DESCRIPTION
Executes the Windows DNS cache flush operation using the native Clear-DnsClientCache
cmdlet. Captures the status and execution timestamp and returns a structured object.

.PARAMETER ExportPath
Optional path used to export the generated report.

.EXAMPLE
.\Flush-DNS.ps1

.EXAMPLE
.\Flush-DNS.ps1 -ExportPath ".\output\FlushDNS.json"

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

    Write-Info "Flushing DNS resolver cache..."
    Write-Section "Action Execution"

    # ---------------------------------------------------------
    # Action Execution
    # ---------------------------------------------------------
    #region Action Execution
    Clear-DnsClientCache -ErrorAction Stop
    $status = "Success"
    #endregion

    # ---------------------------------------------------------
    # Data Collection
    # ---------------------------------------------------------
    #region Data Collection
    $CollectedAt = Get-ToolkitTimestamp
    $computerName = $env:COMPUTERNAME
    #endregion

    # ---------------------------------------------------------
    # Build Result Object
    # ---------------------------------------------------------
    #region Build Result Object
    $resultInfo = [PSCustomObject]@{
        Action       = "Flush DNS Cache"
        ComputerName = $computerName
        Status       = $status
        CollectedAt  = $CollectedAt
    }
    #endregion

    Write-Success "DNS cache flushed successfully."

    # ---------------------------------------------------------
    # Display System Report
    # ---------------------------------------------------------
    #region Display System Report
    Show-SystemReport `
        -Title "DNS FLUSH RESULT" `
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
