<#
.SYNOPSIS
Retrieves all Windows services.

.DESCRIPTION
Collects information about all Windows services, including status, startup type,
and service type, sorting them alphabetically by display name.

.PARAMETER ExportPath
Optional path used to export the generated report.

.EXAMPLE
.\Get-AllServices.ps1

.EXAMPLE
.\Get-AllServices.ps1 -ExportPath ".\output\Services.json"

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

    Write-Info "Collecting services information..."

    # ---------------------------------------------------------
    # Data Collection
    # ---------------------------------------------------------
    #region Data Collection
    $services = Get-Service
    
    if (-not $services) {
        throw "Unable to retrieve system services."
    }

    $cimServices = Get-CimInstance -ClassName Win32_Service
    $cimServiceDict = @{}
    
    if ($cimServices) {
        foreach ($cim in $cimServices) {
            $cimServiceDict[$cim.Name] = $cim
        }
    }

    $serviceList = [System.Collections.Generic.List[PSObject]]::new()
    $CollectedAt = Get-ToolkitTimestamp

    $services = $services | Sort-Object DisplayName

    foreach ($svc in $services) {
        $startupType = "Unknown"
        $serviceType = "Unknown"

        if ($cimServiceDict.ContainsKey($svc.Name)) {
            $cimSvc = $cimServiceDict[$svc.Name]
            $startupType = if (-not [string]::IsNullOrWhiteSpace($cimSvc.StartMode)) { $cimSvc.StartMode } else { "Unknown" }
            $serviceType = if (-not [string]::IsNullOrWhiteSpace($cimSvc.ServiceType)) { $cimSvc.ServiceType } else { "Unknown" }
        }

        $svcObj = [PSCustomObject]@{
            ServiceName = $svc.Name
            DisplayName = $svc.DisplayName
            Status      = $svc.Status.ToString()
            StartupType = $startupType
            CanStop     = $svc.CanStop
            ServiceType = $serviceType
            CollectedAt = $CollectedAt
        }

        $null = $serviceList.Add($svcObj)
    }

    if ($serviceList.Count -eq 0) {
        throw "No valid services were found."
    }
    #endregion

    Write-Success "Services information collected successfully."

    # ---------------------------------------------------------
    # Display Summary
    # ---------------------------------------------------------
    $runningCount = 0
    $stoppedCount = 0
    foreach ($s in $serviceList) {
        if ($s.Status -eq 'Running') { $runningCount++ }
        elseif ($s.Status -eq 'Stopped') { $stoppedCount++ }
    }
    
    Write-Host ""
    Write-KeyValue -Key "Services Scanned" -Value $serviceList.Count -PadLength 16
    Write-KeyValue -Key "Running" -Value $runningCount -PadLength 16
    Write-KeyValue -Key "Stopped" -Value $stoppedCount -PadLength 16
    Write-Host ""

    # ---------------------------------------------------------
    # Export Report
    # ---------------------------------------------------------
    if ([string]::IsNullOrWhiteSpace($ExportPath)) {
        $ExportPath = Get-ToolkitReportPath -ReportName "Services"
    }

    Export-ToolkitReport `
        -InputObject $serviceList `
        -OutputPath $ExportPath `
        -Format JSON | Out-Null
        
    Write-Info "Report:"
    Write-Host $ExportPath -ForegroundColor DarkGray

}
catch {
    Write-ErrorMessage ("[{0}] {1}" -f $_.Exception.GetType().Name, $_.Exception.Message)
    exit 1
}
