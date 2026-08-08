<#
.SYNOPSIS
Traces the network route to a target, capturing hop-by-hop latency.

.DESCRIPTION
Executes a network trace route to the specified target. Parses the output of the
native Windows tracert.exe utility to extract hop latency and IP addresses, 
avoiding localization issues by utilizing numeric pattern matching.

.PARAMETER Target
The hostname or IP address of the target destination.

.PARAMETER MaxHops
The maximum number of hops to search for the target. Default is 30.

.PARAMETER Timeout
The timeout in milliseconds to wait for each reply. Default is 1000.

.PARAMETER ExportPath
Optional path used to export the generated report.

.EXAMPLE
.\TraceRoute.ps1 -Target "8.8.8.8"

.EXAMPLE
.\TraceRoute.ps1 -Target "google.com" -MaxHops 15 -Timeout 2000 -ExportPath ".\output\trace.json"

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
    [ValidateRange(1, 128)]
    [int]$MaxHops = 30,

    [Parameter()]
    [ValidateRange(100, 10000)]
    [int]$Timeout = 1000,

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

    Write-Info "Tracing route to $Target (Max Hops: $MaxHops, Timeout: ${Timeout}ms)..."
    Write-Section "Action Execution"

    # ---------------------------------------------------------
    # Action Execution & Data Collection
    # ---------------------------------------------------------
    #region Data Collection
    $CollectedAt = Get-ToolkitTimestamp
    $results = @()
    
    # Execute tracert without resolving DNS (-d) to speed up and normalize output
    $traceOutput = & tracert.exe -d -h $MaxHops -w $Timeout $Target 2>&1

    # Tracert output format usually looks like:
    #   1     5 ms     2 ms     2 ms  192.168.1.1
    #   2     *        *        *     Request timed out.
    
    foreach ($line in $traceOutput) {
        $lineString = $line.ToString().Trim()
        
        # Skip empty lines or headers
        if ([string]::IsNullOrWhiteSpace($lineString)) { continue }

        # Regex to match a valid hop line starting with a number
        if ($lineString -match '^\s*(\d+)\s+(.+)$') {
            $hopNum = $matches[1]
            $remainder = $matches[2]
            
            $latency = 0
            $address = "Unknown"
            $status = "Timeout"

            # Check if there is an IP address at the end of the line
            if ($remainder -match '(\d{1,3}\.\d{1,3}\.\d{1,3}\.\d{1,3}|[0-9a-fA-F:]+)\s*$') {
                $address = $matches[1]
                $status = "Reached"
            }

            # Check for latency in milliseconds (e.g. "5 ms" or "<1 ms")
            if ($remainder -match '(?:<)?\s*(\d+)\s*ms') {
                $latency = [int]$matches[1]
            }

            $hopInfo = [PSCustomObject]@{
                HopNumber   = [int]$hopNum
                LatencyMs   = $latency
                Address     = $address
                Status      = $status
                CollectedAt = $CollectedAt
            }
            
            $results += $hopInfo
        }
    }
    #endregion

    Write-Success "Trace route completed."

    # ---------------------------------------------------------
    # Build Result Object & Display System Report
    # ---------------------------------------------------------
    #region Display System Report
    foreach ($res in $results) {
        Show-SystemReport `
            -Title "HOP $($res.HopNumber)" `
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
