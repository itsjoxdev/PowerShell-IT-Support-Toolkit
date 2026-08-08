<#
.SYNOPSIS
Configurable ICMP ping test with statistical aggregation.

.DESCRIPTION
Executes an ICMP echo request (ping) sequence against a specified target.
Accurately measures latency and calculates min, max, average, and packet loss
percentage. Safely handles unreachable hosts without terminating the script.

.PARAMETER Target
The hostname or IP address to ping.

.PARAMETER Count
The number of ICMP echo requests to send. Default is 4.

.PARAMETER Timeout
The timeout per request in seconds. Default is 5.

.PARAMETER ExportPath
Optional path used to export the generated report.

.EXAMPLE
.\Test-Ping.ps1 -Target "8.8.8.8"

.EXAMPLE
.\Test-Ping.ps1 -Target "google.com" -Count 10 -Timeout 2 -ExportPath ".\output\ping.json"

.NOTES
Project : PowerShell IT Support Toolkit
Author  : Youssef S.Elhussainy - itsjoxdev
Version : 1.0.0
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [ValidateNotNullOrEmpty()]
    [string]$Target,

    [Parameter()]
    [ValidateRange(1, 1000)]
    [int]$Count = 4,

    [Parameter()]
    [ValidateRange(1, 60)]
    [int]$Timeout = 5,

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

    Write-Info "Pinging $Target with $Count packets (Timeout: ${Timeout}s)..."
    Write-Section "Action Execution"

    # ---------------------------------------------------------
    # Action Execution & Data Collection
    # ---------------------------------------------------------
    #region Data Collection
    $pingObj = New-Object System.Net.NetworkInformation.Ping
    $timeoutMs = $Timeout * 1000

    $sent = 0
    $received = 0
    $latencies = @()
    $overallStatus = "Failed"
    $CollectedAt = Get-ToolkitTimestamp

    for ($i = 0; $i -lt $Count; $i++) {
        try {
            $reply = $pingObj.Send($Target, $timeoutMs)
            $sent++
            
            if ($reply.Status -eq 'Success') {
                $received++
                $latencies += $reply.RoundtripTime
            }
        } catch {
            # Catch DNS resolution errors or underlying socket errors
            $sent++
        }
        
        # Slight delay between pings to mimic standard behavior
        if ($i -lt ($Count - 1)) {
            Start-Sleep -Milliseconds 500
        }
    }

    if ($sent -eq 0) {
        throw "Failed to execute ping operation."
    }

    $packetLossPercent = [math]::Round((($sent - $received) / $sent) * 100, 2)
    
    $minLatency = 0
    $maxLatency = 0
    $avgLatency = 0

    if ($latencies.Count -gt 0) {
        $overallStatus = "Success"
        $minLatency = ($latencies | Measure-Object -Minimum).Minimum
        $maxLatency = ($latencies | Measure-Object -Maximum).Maximum
        $avgLatency = [math]::Round(($latencies | Measure-Object -Average).Average, 2)
    }

    # Clean up the ping object
    $pingObj.Dispose()
    #endregion

    # ---------------------------------------------------------
    # Build Result Object
    # ---------------------------------------------------------
    #region Build Result Object
    $resultInfo = [PSCustomObject]@{
        Target            = $Target
        PacketsSent       = $sent
        PacketsReceived   = $received
        PacketLossPercent = $packetLossPercent
        MinLatency        = $minLatency
        MaxLatency        = $maxLatency
        AvgLatency        = $avgLatency
        Status            = $overallStatus
        CollectedAt       = $CollectedAt
    }
    #endregion

    if ($overallStatus -eq "Success") {
        Write-Success "Ping completed successfully."
    } else {
        Write-Info "Ping completed with 100% packet loss."
    }

    # ---------------------------------------------------------
    # Display System Report
    # ---------------------------------------------------------
    #region Display System Report
    Show-SystemReport `
        -Title "PING RESULT" `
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
