<#
.SYNOPSIS
Validates internet connectivity comprehensively.

.DESCRIPTION
Performs a multi-layered test against an external target to determine true
internet connectivity. Distinguishes explicitly between DNS resolution failure,
ICMP blocking, and actual TCP reachability. Accurately measures TCP connection time.

.PARAMETER Target
The hostname to test connectivity against. Default is "google.com".

.PARAMETER ExportPath
Optional path used to export the generated report.

.EXAMPLE
.\Test-Internet.ps1

.EXAMPLE
.\Test-Internet.ps1 -Target "cloudflare.com" -ExportPath ".\output\internet.json"

.NOTES
Project : PowerShell IT Support Toolkit
Author  : Youssef S.Elhussainy - itsjoxdev
Version : 1.0.0
#>

[CmdletBinding()]
param(
    [Parameter()]
    [ValidateNotNullOrEmpty()]
    [string]$Target = "google.com",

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

    Write-Info "Testing internet connectivity against: $Target..."
    Write-Section "Action Execution"

    # ---------------------------------------------------------
    # Action Execution & Data Collection
    # ---------------------------------------------------------
    #region Data Collection
    $resolvedAddress = ""
    $dnsSuccess = $false
    $icmpSuccess = $false
    $tcpSuccess = $false
    $tcpTimeMs = 0
    $overallStatus = "Testing"
    $CollectedAt = Get-ToolkitTimestamp

    # 1. Test DNS Resolution
    try {
        $dnsResult = Resolve-DnsName -Name $Target -Type A -ErrorAction Stop | Select-Object -First 1
        if ($dnsResult) {
            $resolvedAddress = $dnsResult.IPAddress
            $dnsSuccess = $true
        }
    } catch {
        $overallStatus = "DNS Resolution Failed"
    }

    # 2. Test ICMP (Ping) if DNS succeeded
    if ($dnsSuccess) {
        try {
            $pingObj = New-Object System.Net.NetworkInformation.Ping
            $pingReply = $pingObj.Send($resolvedAddress, 2000)
            if ($pingReply.Status -eq 'Success') {
                $icmpSuccess = $true
            }
            $pingObj.Dispose()
        } catch {
            # Ignore ping exceptions, ICMP might just be blocked entirely
        }
    }

    # 3. Test TCP Connectivity (Port 80/443 equivalent) if DNS succeeded
    if ($dnsSuccess) {
        $tcpClient = New-Object System.Net.Sockets.TcpClient
        $stopwatch = [System.Diagnostics.Stopwatch]::StartNew()
        
        try {
            # Test Port 80 for basic HTTP reachability
            $asyncResult = $tcpClient.BeginConnect($resolvedAddress, 80, $null, $null)
            $waitHandle = $asyncResult.AsyncWaitHandle

            if ($waitHandle.WaitOne(3000, $false)) {
                $tcpClient.EndConnect($asyncResult)
                $tcpSuccess = $true
                $tcpTimeMs = $stopwatch.ElapsedMilliseconds
            }
        } catch {
            # Ignore TCP exceptions here, status handled below
        } finally {
            $stopwatch.Stop()
            $tcpClient.Close()
        }
    }

    # Determine overall status
    if ($tcpSuccess) {
        $overallStatus = "Connected"
    } elseif ($dnsSuccess -and $icmpSuccess -and -not $tcpSuccess) {
        $overallStatus = "Connected (ICMP Only / TCP Blocked)"
    } elseif ($dnsSuccess -and -not $icmpSuccess -and -not $tcpSuccess) {
        $overallStatus = "Disconnected (Host Unreachable)"
    }
    #endregion

    # ---------------------------------------------------------
    # Build Result Object
    # ---------------------------------------------------------
    #region Build Result Object
    $resultInfo = [PSCustomObject]@{
        Target           = $Target
        ResolvedAddress  = if ($resolvedAddress) { $resolvedAddress } else { "None" }
        DNSResolution    = if ($dnsSuccess) { "Success" } else { "Failed" }
        TCPConnectivity  = if ($tcpSuccess) { "Success" } else { "Failed" }
        ICMPAvailability = if ($icmpSuccess) { "Success" } else { "Failed" }
        TcpConnectTimeMs = $tcpTimeMs
        Status           = $overallStatus
        CollectedAt      = $CollectedAt
    }
    #endregion

    if ($tcpSuccess) {
        Write-Success "Internet connectivity verified successfully."
    } else {
        Write-Info "Internet connectivity test completed with status: $overallStatus"
    }

    # ---------------------------------------------------------
    # Display System Report
    # ---------------------------------------------------------
    #region Display System Report
    Show-SystemReport `
        -Title "INTERNET TEST RESULT" `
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
