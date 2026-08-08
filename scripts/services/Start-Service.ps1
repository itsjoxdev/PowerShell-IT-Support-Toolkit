<#
.SYNOPSIS
Starts a specified Windows service.

.DESCRIPTION
Validates that a service exists and is not already running, attempts to start it,
waits for the 'Running' state, and returns the updated service details.

.PARAMETER Name
The exact name of the service to start.

.PARAMETER ExportPath
Optional path used to export the generated report.

.EXAMPLE
.\Start-Service.ps1 -Name "Spooler"

.EXAMPLE
.\Start-Service.ps1 -Name "Spooler" -ExportPath ".\output\ServiceStart.json"

.NOTES
Project : PowerShell IT Support Toolkit
Author  : Youssef S.Elhussainy - itsjoxdev
Version : 1.0.0
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [string]$Name,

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

    Write-Info "Starting service: $Name..."
    Write-Section "Action Execution"

    # ---------------------------------------------------------
    # Action Execution
    # ---------------------------------------------------------
    #region Action Execution
    $svc = Get-Service -Name $Name -ErrorAction SilentlyContinue
    
    if (-not $svc) {
        throw "Service '$Name' was not found on the system."
    }

    if ($svc.Status -eq 'Running') {
        throw "Service '$Name' is already running."
    }

    # Start the service
    Microsoft.PowerShell.Management\Start-Service `
        -Name $Name `
        -ErrorAction Stop

    # Wait until the service reaches the Running state (30 second timeout)
    $svc.WaitForStatus('Running', [timespan]::FromSeconds(30))
    
    # Refresh the service object after starting
    $svc = Get-Service -Name $Name

    if ($svc.Status -ne 'Running') {
        throw "Service '$Name' failed to reach the Running state."
    }
    #endregion

    # ---------------------------------------------------------
    # Data Collection
    # ---------------------------------------------------------
    #region Data Collection
    $escapedName = $Name.Replace("'", "''")
    $cimSvc = Get-CimInstance -ClassName Win32_Service -Filter "Name='$escapedName'" | Select-Object -First 1

    $startupType = if ($cimSvc -and -not [string]::IsNullOrWhiteSpace($cimSvc.StartMode)) { $cimSvc.StartMode } else { "Unknown" }
    $serviceType = if ($cimSvc -and -not [string]::IsNullOrWhiteSpace($cimSvc.ServiceType)) { $cimSvc.ServiceType } else { "Unknown" }
    
    $CollectedAt = Get-ToolkitTimestamp
    #endregion

    # ---------------------------------------------------------
    # Build Result Object
    # ---------------------------------------------------------
    #region Build Result Object
    $serviceInfo = [PSCustomObject]@{
        ServiceName = $svc.Name
        DisplayName = $svc.DisplayName
        Status      = $svc.Status.ToString()
        StartupType = $startupType
        CanStop     = $svc.CanStop
        ServiceType = $serviceType
        CollectedAt = $CollectedAt
    }
    #endregion

    Write-Success "Service '$Name' started successfully."

    # ---------------------------------------------------------
    # Display System Report
    # ---------------------------------------------------------
    #region Display System Report
    Show-SystemReport `
        -Title "SERVICE START" `
        -InputObject $serviceInfo
    #endregion

    # ---------------------------------------------------------
    # Export Report
    # ---------------------------------------------------------
    #region Export Report
    if (-not [string]::IsNullOrWhiteSpace($ExportPath)) {
        Export-ToolkitReport `
            -InputObject $serviceInfo `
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
