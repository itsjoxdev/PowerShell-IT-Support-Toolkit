<#
.SYNOPSIS
Renews DHCP leases for applicable network adapters.

.DESCRIPTION
Requests a DHCP lease renewal for network adapters that are IP and DHCP enabled.
Uses CIM methods for targeted renewal. Gracefully handles permission issues and
skips static IP interfaces.

.PARAMETER InterfaceAlias
Optional name of the network interface to target for renewal.

.PARAMETER ExportPath
Optional path used to export the generated report.

.EXAMPLE
.\Renew-IP.ps1

.EXAMPLE
.\Renew-IP.ps1 -InterfaceAlias "Wi-Fi" -ExportPath ".\output\renew.json"

.NOTES
Project : PowerShell IT Support Toolkit
Author  : Youssef S.Elhussainy - itsjoxdev
Version : 1.0.0
#>

[CmdletBinding()]
param(
    [Parameter()]
    [string]$InterfaceAlias,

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

    if ([string]::IsNullOrWhiteSpace($InterfaceAlias)) {
        Write-Info "Renewing IP leases for all applicable DHCP adapters..."
    } else {
        Write-Info "Renewing IP lease for adapter: $InterfaceAlias..."
    }

    Write-Section "Action Execution"

    # ---------------------------------------------------------
    # Action Execution & Data Collection
    # ---------------------------------------------------------
    #region Data Collection
    $results = @()
    $CollectedAt = Get-ToolkitTimestamp

    # Fetch adapters to link InterfaceAlias to InterfaceIndex
    if (-not [string]::IsNullOrWhiteSpace($InterfaceAlias)) {
        $adapters = Get-NetAdapter -Name $InterfaceAlias -ErrorAction SilentlyContinue
        if (-not $adapters) {
            throw "Adapter '$InterfaceAlias' not found or is disconnected."
        }
    } else {
        $adapters = Get-NetAdapter -ErrorAction SilentlyContinue | Where-Object { $_.Status -eq 'Up' }
        if (-not $adapters) {
            throw "No active network adapters found."
        }
    }

    foreach ($adapter in $adapters) {
        $ipConfig = Get-NetIPConfiguration -InterfaceIndex $adapter.InterfaceIndex -ErrorAction SilentlyContinue
        
        $prevIpv4 = "None"
        if ($ipConfig -and $ipConfig.IPv4Address) {
            $prevIpv4 = ($ipConfig.IPv4Address.IPAddress) -join ', '
        }

        # Find the CIM instance for this adapter
        $cimFilter = "Index = $($adapter.InterfaceIndex)"
        $cimAdapter = Get-CimInstance -ClassName Win32_NetworkAdapterConfiguration -Filter $cimFilter -ErrorAction SilentlyContinue

        $status = ""
        $newIpv4 = "None"
        $dhcpServer = "Unknown"

        if (-not $cimAdapter) {
            $status = "Skipped (Configuration not found)"
        } elseif (-not $cimAdapter.IPEnabled) {
            $status = "Skipped (IP not enabled)"
        } elseif (-not $cimAdapter.DHCPEnabled) {
            $status = "Skipped (Static IP configured)"
        } else {
            $dhcpServer = if ($cimAdapter.DHCPServer) { $cimAdapter.DHCPServer } else { "Unknown" }
            
            try {
                # Attempt to renew the lease
                Write-Info "Requesting DHCP renewal for $($adapter.InterfaceAlias)..."
                $renewResult = Invoke-CimMethod -InputObject $cimAdapter -MethodName RenewDHCPLease -ErrorAction Stop
                
                if ($renewResult.ReturnValue -eq 0) {
                    $status = "Success"
                    
                    # Allow time for IP assignment
                    Start-Sleep -Seconds 2
                    
                    $newIpConfig = Get-NetIPConfiguration -InterfaceIndex $adapter.InterfaceIndex -ErrorAction SilentlyContinue
                    if ($newIpConfig -and $newIpConfig.IPv4Address) {
                        $newIpv4 = ($newIpConfig.IPv4Address.IPAddress) -join ', '
                    }
                } else {
                    $status = "Failed (CIM Error Code: $($renewResult.ReturnValue))"
                }
            } catch {
                if ($_.Exception.Message -match "Access denied") {
                    $status = "Failed (Access Denied - Try running as Administrator)"
                } else {
                    $status = "Failed ($($_.Exception.Message))"
                }
            }
        }

        # ---------------------------------------------------------
        # Build Result Object
        # ---------------------------------------------------------
        #region Build Result Object
        $renewInfo = [PSCustomObject]@{
            InterfaceAlias = $adapter.InterfaceAlias
            InterfaceIndex = $adapter.InterfaceIndex
            PreviousIPv4   = $prevIpv4
            NewIPv4        = $newIpv4
            DHCPServer     = $dhcpServer
            Status         = $status
            CollectedAt    = $CollectedAt
        }
        $results += $renewInfo
        #endregion
    }
    #endregion

    Write-Success "IP renewal processing completed."

    # ---------------------------------------------------------
    # Display System Report
    # ---------------------------------------------------------
    #region Display System Report
    foreach ($res in $results) {
        Show-SystemReport `
            -Title "DHCP RENEWAL - $($res.InterfaceAlias.ToUpper())" `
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
