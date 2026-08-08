<#
.SYNOPSIS
Tests TCP port connectivity.

.DESCRIPTION
Validates TCP port connectivity to a specified host. Uses System.Net.Sockets.TcpClient
to perform an accurate, lightweight TCP connection test and measures connection latency.
Distinguishes between DNS failure, timeouts, and closed ports.

.PARAMETER ComputerName
The hostname or IP address of the target.

.PARAMETER Port
The TCP port to test (1-65535).

.PARAMETER Timeout
Connection timeout in milliseconds. Default is 3000.

.PARAMETER ExportPath
Optional path used to export the generated report.

.EXAMPLE
.\Test-Port.ps1 -ComputerName "google.com" -Port 443

.EXAMPLE
.\Test-Port.ps1 -ComputerName "10.0.0.1" -Port 3389 -Timeout 5000 -ExportPath ".\output\port.json"

.NOTES
Project : PowerShell IT Support Toolkit
Author  : Youssef S.Elhussainy - itsjoxdev
Version : 1.0.0
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [ValidateNotNullOrEmpty()]
    [string]$ComputerName,

    [Parameter(Mandatory)]
    [ValidateRange(1, 65535)]
    [int]$Port,

    [Parameter()]
    [ValidateRange(1, 60000)]
    [int]$Timeout = 3000,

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

    Write-Info "Testing TCP port $Port on $ComputerName (Timeout: ${Timeout}ms)..."
    Write-Section "Action Execution"

    # ---------------------------------------------------------
    # Action Execution & Data Collection
    # ---------------------------------------------------------
    #region Data Collection
    $tcpClient = New-Object System.Net.Sockets.TcpClient
    $stopwatch = [System.Diagnostics.Stopwatch]::StartNew()
    
    $success = $false
    $status = "Failed"
    $errorDetails = "None"
    $responseTime = 0
    $CollectedAt = Get-ToolkitTimestamp

    try {
        $asyncResult = $tcpClient.BeginConnect($ComputerName, $Port, $null, $null)
        $waitHandle = $asyncResult.AsyncWaitHandle

        if ($waitHandle.WaitOne($Timeout, $false)) {
            # The connection attempt completed (either success or failure)
            # EndConnect will throw an exception if the connection failed
            $tcpClient.EndConnect($asyncResult)
            $success = $true
            $status = "Success"
        } else {
            # Timeout
            $tcpClient.Close()
            $status = "Timeout"
            $errorDetails = "Connection attempt timed out."
        }
    } catch {
        $exception = $_.Exception
        while ($exception.InnerException) {
            $exception = $exception.InnerException
        }
        $errorDetails = $exception.Message
        
        if ($errorDetails -match "No such host is known") {
            $status = "DNS Resolution Failed"
        } elseif ($errorDetails -match "actively refused it") {
            $status = "Port Closed / Connection Refused"
        } else {
            $status = "Host Unreachable / Blocked"
        }
    } finally {
        $stopwatch.Stop()
        if ($success) {
            $responseTime = $stopwatch.ElapsedMilliseconds
            $tcpClient.Close()
        }
    }
    #endregion

    # ---------------------------------------------------------
    # Build Result Object
    # ---------------------------------------------------------
    #region Build Result Object
    $resultInfo = [PSCustomObject]@{
        ComputerName   = $ComputerName
        Port           = $Port
        Protocol       = "TCP"
        Success        = $success
        ResponseTimeMs = $responseTime
        Status         = $status
        ErrorDetails   = $errorDetails
        CollectedAt    = $CollectedAt
    }
    #endregion

    if ($success) {
        Write-Success "Port $Port is open on $ComputerName."
    } else {
        Write-Info "Failed to connect to port $Port on ${ComputerName}: $status"
    }

    # ---------------------------------------------------------
    # Display System Report
    # ---------------------------------------------------------
    #region Display System Report
    Show-SystemReport `
        -Title "TCP PORT TEST RESULT" `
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
