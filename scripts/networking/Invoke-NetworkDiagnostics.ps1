<#
.SYNOPSIS
Executes a logical troubleshooting sequence to isolate network layer failures.

.DESCRIPTION
Performs a comprehensive, multi-step diagnostic sequence to identify network
issues. It validates adapter status, IP configuration, gateway reachability,
DNS resolution, and external connectivity. Safely differentiates between
ICMP blocking and actual reachability failures.

.PARAMETER Target
The external hostname to use for internet connectivity tests. Default is "google.com".

.PARAMETER FlushDNS
Optional switch to clear the local DNS resolver cache before running diagnostics.

.PARAMETER ExportPath
Optional path used to export the generated report.

.EXAMPLE
.\Invoke-NetworkDiagnostics.ps1

.EXAMPLE
.\Invoke-NetworkDiagnostics.ps1 -Target "cloudflare.com" -FlushDNS -ExportPath ".\output\diagnostics.json"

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
    [switch]$FlushDNS,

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

    Write-Info "Starting network diagnostics targeting: $Target..."
    if ($FlushDNS) {
        Write-Info "Flushing DNS Cache prior to diagnostics..."
        Clear-DnsClientCache -ErrorAction SilentlyContinue
    }

    # ---------------------------------------------------------
    # Action Execution & Data Collection
    # ---------------------------------------------------------
    #region Data Collection
    $script:results = @()

    function Add-DiagnosticStep {
        param (
            [string]$Step,
            [string]$TargetName,
            [string]$Status,
            [string]$Details
        )
        $script:results += [PSCustomObject]@{
            DiagnosticStep = $Step
            Target         = $TargetName
            Status         = $Status
            Details        = $Details
            Timestamp      = Get-ToolkitTimestamp
        }
    }

    $activeAdapter = $null
    $defaultGateway = $null
    $dnsSuccess = $false

    # Step 1: Adapter Status
    try {
        $adapters = Get-NetAdapter -ErrorAction SilentlyContinue | Where-Object { $_.Status -eq 'Up' }
        if ($adapters) {
            $activeAdapter = $adapters[0]
            Add-DiagnosticStep -Step "1. Adapter Status" -TargetName "Local Adapters" -Status "Pass" -Details "Found active adapter: $($activeAdapter.InterfaceAlias)"
        } else {
            Add-DiagnosticStep -Step "1. Adapter Status" -TargetName "Local Adapters" -Status "Fail" -Details "No active network adapters found."
        }
    } catch {
        Add-DiagnosticStep -Step "1. Adapter Status" -TargetName "Local Adapters" -Status "Fail" -Details "Failed to query adapters: $($_.Exception.Message)"
    }

    # Step 2: IP Configuration
    if ($activeAdapter) {
        try {
            $ipConfig = Get-NetIPConfiguration -InterfaceIndex $activeAdapter.InterfaceIndex -ErrorAction SilentlyContinue
            if ($ipConfig -and $ipConfig.IPv4Address) {
                $ip = $ipConfig.IPv4Address.IPAddress[0]
                if ($ip -like "169.254.*") {
                    Add-DiagnosticStep -Step "2. IP Configuration" -TargetName $activeAdapter.InterfaceAlias -Status "Warning" -Details "Adapter has APIPA address: $ip"
                } else {
                    Add-DiagnosticStep -Step "2. IP Configuration" -TargetName $activeAdapter.InterfaceAlias -Status "Pass" -Details "Valid IP address found: $ip"
                }
                
                if ($ipConfig.IPv4DefaultGateway) {
                    $defaultGateway = $ipConfig.IPv4DefaultGateway.NextHop[0]
                }
            } else {
                Add-DiagnosticStep -Step "2. IP Configuration" -TargetName $activeAdapter.InterfaceAlias -Status "Fail" -Details "No IPv4 address assigned."
            }
        } catch {
            Add-DiagnosticStep -Step "2. IP Configuration" -TargetName $activeAdapter.InterfaceAlias -Status "Fail" -Details "Failed to query IP configuration."
        }
    } else {
        Add-DiagnosticStep -Step "2. IP Configuration" -TargetName "N/A" -Status "Fail" -Details "Skipped due to no active adapter."
    }

    # Step 3: Default Gateway Reachability
    if ($defaultGateway) {
        try {
            $pingObj = New-Object System.Net.NetworkInformation.Ping
            $reply = $pingObj.Send($defaultGateway, 2000)
            if ($reply.Status -eq 'Success') {
                Add-DiagnosticStep -Step "3. Gateway Reachability" -TargetName $defaultGateway -Status "Pass" -Details "Gateway is reachable."
            } else {
                Add-DiagnosticStep -Step "3. Gateway Reachability" -TargetName $defaultGateway -Status "Fail" -Details "Gateway ping failed: $($reply.Status)"
            }
            $pingObj.Dispose()
        } catch {
            Add-DiagnosticStep -Step "3. Gateway Reachability" -TargetName $defaultGateway -Status "Fail" -Details "Gateway ping encountered an error."
        }
    } elseif ($activeAdapter) {
        Add-DiagnosticStep -Step "3. Gateway Reachability" -TargetName "N/A" -Status "Fail" -Details "No default gateway configured."
    } else {
        Add-DiagnosticStep -Step "3. Gateway Reachability" -TargetName "N/A" -Status "Fail" -Details "Skipped due to no active adapter."
    }

    # Step 4: DNS Resolution
    if ($activeAdapter) {
        try {
            $dnsResult = Resolve-DnsName -Name $Target -Type A -ErrorAction Stop | Select-Object -First 1
            if ($dnsResult) {
                $dnsSuccess = $true
                Add-DiagnosticStep -Step "4. DNS Resolution" -TargetName $Target -Status "Pass" -Details "Resolved to $($dnsResult.IPAddress)"
            }
        } catch {
            Add-DiagnosticStep -Step "4. DNS Resolution" -TargetName $Target -Status "Fail" -Details "DNS resolution failed."
        }
    } else {
        Add-DiagnosticStep -Step "4. DNS Resolution" -TargetName $Target -Status "Fail" -Details "Skipped due to no active adapter."
    }

    # Step 5: External Connectivity
    if ($dnsSuccess) {
        $tcpSuccess = $false
        $icmpSuccess = $false
        
        # Test TCP (Port 80)
        try {
            $tcpClient = New-Object System.Net.Sockets.TcpClient
            $asyncResult = $tcpClient.BeginConnect($Target, 80, $null, $null)
            if ($asyncResult.AsyncWaitHandle.WaitOne(2000, $false)) {
                $tcpClient.EndConnect($asyncResult)
                $tcpSuccess = $true
            }
            $tcpClient.Close()
        } catch {}

        # Test ICMP
        try {
            $pingObj = New-Object System.Net.NetworkInformation.Ping
            $reply = $pingObj.Send($Target, 2000)
            if ($reply.Status -eq 'Success') {
                $icmpSuccess = $true
            }
            $pingObj.Dispose()
        } catch {}

        if ($tcpSuccess -and $icmpSuccess) {
            Add-DiagnosticStep -Step "5. External Connectivity" -TargetName $Target -Status "Pass" -Details "Internet is reachable (TCP & ICMP)."
        } elseif ($tcpSuccess -and -not $icmpSuccess) {
            Add-DiagnosticStep -Step "5. External Connectivity" -TargetName $Target -Status "Warning" -Details "Internet is reachable (TCP only; ICMP blocked)."
        } else {
            Add-DiagnosticStep -Step "5. External Connectivity" -TargetName $Target -Status "Fail" -Details "Target is unreachable on TCP and ICMP."
        }
    } elseif ($activeAdapter) {
        Add-DiagnosticStep -Step "5. External Connectivity" -TargetName $Target -Status "Fail" -Details "Skipped due to DNS failure."
    } else {
        Add-DiagnosticStep -Step "5. External Connectivity" -TargetName $Target -Status "Fail" -Details "Skipped due to no active adapter."
    }
    #endregion

    Write-Success "Diagnostics completed."

    # ---------------------------------------------------------
    # Display Summary
    # ---------------------------------------------------------
    Write-Host ""
    $passCount = 0; $failCount = 0; $warnCount = 0
    foreach ($r in $script:results) {
        if ($r.Status -eq 'Pass') { $passCount++ }
        elseif ($r.Status -eq 'Fail') { $failCount++ }
        elseif ($r.Status -eq 'Warning') { $warnCount++ }
    }

    Write-KeyValue -Key "Steps Run" -Value $script:results.Count -PadLength 16
    Write-KeyValue -Key "Passed" -Value $passCount -PadLength 16
    Write-KeyValue -Key "Failed" -Value $failCount -PadLength 16
    Write-KeyValue -Key "Warnings" -Value $warnCount -PadLength 16
    Write-Host ""

    # ---------------------------------------------------------
    # Export Report
    # ---------------------------------------------------------
    if ([string]::IsNullOrWhiteSpace($ExportPath)) {
        $ExportPath = Get-ToolkitReportPath -ReportName "NetworkDiagnostics"
    }

    Export-ToolkitReport `
        -InputObject $script:results `
        -OutputPath $ExportPath `
        -Format JSON | Out-Null
        
    Write-Info "Report:"
    Write-Host $ExportPath -ForegroundColor DarkGray
}
catch {
    Write-ErrorMessage ("[{0}] {1}" -f $_.Exception.GetType().Name, $_.Exception.Message)
    exit 1
}
