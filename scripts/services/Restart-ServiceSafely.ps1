<#
.SYNOPSIS
Safely restarts a specified Windows service.

.DESCRIPTION
Validates that a service exists. If it is running, it safely stops the service,
waiting for the 'Stopped' state. Then it starts the service, waits for the
'Running' state, and returns the updated service details.

.PARAMETER Name
The exact name of the service to restart.

.PARAMETER ExportPath
Optional path used to export the generated report.

.EXAMPLE
.\Restart-ServiceSafely.ps1 -Name "Spooler"

.EXAMPLE
.\Restart-ServiceSafely.ps1 -Name "Spooler" -ExportPath ".\output\ServiceRestart.json"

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

    Write-Info "Restarting service safely: $Name..."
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
        if (-not $svc.CanStop) {
            throw "Service '$Name' cannot be stopped."
        }

        Write-Info "Stopping service: $Name..."
        Microsoft.PowerShell.Management\Stop-Service `
            -Name $Name `
            -ErrorAction Stop

        # Wait until the service reaches the Stopped state (30 second timeout)
        $svc.WaitForStatus('Stopped', [timespan]::FromSeconds(30))
        
        # Refresh the service object after stopping
        $svc = Get-Service -Name $Name

        if ($svc.Status -ne 'Stopped') {
            throw "Service '$Name' failed to reach the Stopped state."
        }
    } else {
        Write-Info "Service '$Name' is already stopped. Proceeding to start."
    }

    Write-Info "Starting service: $Name..."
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

    Write-Success "Service '$Name' restarted successfully."

    # ---------------------------------------------------------
    # Display System Report
    # ---------------------------------------------------------
    #region Display System Report
    Show-SystemReport `
        -Title "SERVICE RESTART" `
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
