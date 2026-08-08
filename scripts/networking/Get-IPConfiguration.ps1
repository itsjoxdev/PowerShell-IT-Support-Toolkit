<#
.SYNOPSIS
Collects organized, readable local IPv4/IPv6 configuration.

.DESCRIPTION
Gathers IP configuration details for network adapters, explicitly mapping
essential properties to a structured object. Handles missing or multiple
gateways, DNS servers, and IPs gracefully.

.PARAMETER InterfaceAlias
Optional name of the network interface to filter by.

.PARAMETER ExportPath
Optional path used to export the generated report.

.EXAMPLE
.\Get-IPConfiguration.ps1

.EXAMPLE
.\Get-IPConfiguration.ps1 -InterfaceAlias "Ethernet" -ExportPath ".\output\IPConfig.json"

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
        Write-Info "Collecting IP configuration for all adapters..."
    } else {
        Write-Info "Collecting IP configuration for adapter: $InterfaceAlias..."
    }
    
    Write-Section "Action Execution"

    # ---------------------------------------------------------
    # Action Execution & Data Collection
    # ---------------------------------------------------------
    #region Data Collection
    if (-not [string]::IsNullOrWhiteSpace($InterfaceAlias)) {
        $adapters = Get-NetAdapter -Name $InterfaceAlias -ErrorAction Stop
    } else {
        $adapters = Get-NetAdapter -ErrorAction SilentlyContinue
    }

    if (-not $adapters) {
        throw "No network adapters found matching the criteria."
    }

    $results = @()
    $CollectedAt = Get-ToolkitTimestamp

    foreach ($adapter in $adapters) {
        # Suppress errors if an adapter has no IP configuration
        $ipConfig = Get-NetIPConfiguration -InterfaceIndex $adapter.InterfaceIndex -ErrorAction SilentlyContinue

        $ipv4 = ""
        $ipv6 = ""
        $gateway = ""
        $dns = ""
        $dhcp = $false

        if ($ipConfig) {
            # Multiple IPs/Gateways/DNS are possible; join them for clean output
            if ($ipConfig.IPv4Address) {
                $ipv4 = ($ipConfig.IPv4Address.IPAddress) -join ', '
            }
            if ($ipConfig.IPv6Address) {
                $ipv6 = ($ipConfig.IPv6Address.IPAddress | Where-Object { $_ -notmatch '^fe80' }) -join ', '
                if ([string]::IsNullOrWhiteSpace($ipv6) -and $ipConfig.IPv6Address.Count -gt 0) {
                    $ipv6 = "Link-Local Only"
                }
            }
            if ($ipConfig.IPv4DefaultGateway) {
                $gateway = ($ipConfig.IPv4DefaultGateway.NextHop) -join ', '
            }
            if ($ipConfig.DNSServer) {
                $dns = ($ipConfig.DNSServer.ServerAddresses) -join ', '
            }
            
            # DHCP status from NetIPInterface
            $ipInterface = Get-NetIPInterface -InterfaceIndex $adapter.InterfaceIndex -AddressFamily IPv4 -ErrorAction SilentlyContinue
            if ($ipInterface -and $ipInterface.Dhcp -eq 'Enabled') {
                $dhcp = $true
            }
        }

        # ---------------------------------------------------------
        # Build Result Object
        # ---------------------------------------------------------
        #region Build Result Object
        $interfaceInfo = [PSCustomObject]@{
            InterfaceAlias   = $adapter.InterfaceAlias
            InterfaceIndex   = $adapter.InterfaceIndex
            IPv4Address      = $ipv4
            IPv6Address      = $ipv6
            DefaultGateway   = $gateway
            DNSServer        = $dns
            DHCPEnabled      = $dhcp
            OperationalStatus = $adapter.Status
            MACAddress       = $adapter.MacAddress
            CollectedAt      = $CollectedAt
        }
        $results += $interfaceInfo
        #endregion
    }
    #endregion

    Write-Success "IP configuration collected successfully."

    # ---------------------------------------------------------
    # Display System Report
    # ---------------------------------------------------------
    #region Display System Report
    foreach ($res in $results) {
        Show-SystemReport `
            -Title "IP CONFIGURATION - $($res.InterfaceAlias.ToUpper())" `
            -InputObject $res
    }
    #endregion

    # ---------------------------------------------------------
    # Export Report
    # ---------------------------------------------------------
    #region Export Report
    if (-not [string]::IsNullOrWhiteSpace($ExportPath)) {
        # Export as array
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
