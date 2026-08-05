<#
.SYNOPSIS
Retrieves essential system information for Windows computers.

.DESCRIPTION
Collects key hardware, operating system, and network information to assist
IT Support Engineers during troubleshooting and system diagnostics.

.PARAMETER ExportPath
Optional path used to export the generated report.

.EXAMPLE
.\Get-SystemInfo.ps1

.EXAMPLE
.\Get-SystemInfo.ps1 -ExportPath ".\output\SystemInfo.json"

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

    Write-Info "Collecting system information..."
    Write-Section "Hardware"

    # ---------------------------------------------------------
    # Hardware Information
    # ---------------------------------------------------------
    #region Hardware Information
    $compSystem = Get-CimInstance -ClassName Win32_ComputerSystem
    $bios       = Get-CimInstance -ClassName Win32_BIOS

    $ComputerName = $compSystem.Name
    $CurrentUser  = [System.Security.Principal.WindowsIdentity]::GetCurrent().Name
    $Manufacturer = $compSystem.Manufacturer
    $Model        = $compSystem.Model
    $SerialNumber = $bios.SerialNumber
    $BIOSVersion  = ($bios.SMBIOSBIOSVersion | Select-Object -First 1)
    #endregion

    # ---------------------------------------------------------
    # Operating System
    # ---------------------------------------------------------
    Write-Section "Operating System"
    #region Operating System
    $os = Get-CimInstance -ClassName Win32_OperatingSystem

    $WindowsEdition = $os.Caption
    $WindowsVersion = $os.Version
    $BuildNumber    = $os.BuildNumber
    $InstallDate    = (Get-Date $os.InstallDate -Format 'yyyy-MM-dd HH:mm:ss')
    #endregion

    # ---------------------------------------------------------
    # Processor
    # ---------------------------------------------------------
    Write-Section "Processor"
    #region Processor
    $cpu = Get-CimInstance -ClassName Win32_Processor | Select-Object -First 1
    $CPUName = ($cpu.Name -replace '\s+', ' ').Trim()
    #endregion

    # ---------------------------------------------------------
    # Memory
    # ---------------------------------------------------------
    Write-Section "Memory"
    #region Memory
    $MemoryGB = [math]::Round($compSystem.TotalPhysicalMemory / 1GB, 2)
    #endregion

    # ---------------------------------------------------------
    # Storage
    # ---------------------------------------------------------
    Write-Section "Storage"
    #region Storage
    $SystemDrive = $env:SystemDrive
    
    $sysDrive = Get-CimInstance `
        -ClassName Win32_LogicalDisk `
        -Filter "DeviceID='$SystemDrive'"
        
    $DiskSizeGB  = [math]::Round($sysDrive.Size / 1GB, 2)
    $FreeSpaceGB = [math]::Round($sysDrive.FreeSpace / 1GB, 2)
    #endregion

    # ---------------------------------------------------------
    # Network
    # ---------------------------------------------------------
    Write-Section "Network"
    #region Network
    $activeAdapter = Get-NetAdapter | Where-Object { $_.Status -eq 'Up' -and $_.Virtual -eq $false } | Select-Object -First 1
    if (-not $activeAdapter) {
        $activeAdapter = Get-NetAdapter | Where-Object Status -eq 'Up' | Select-Object -First 1
    }
    
    if ($activeAdapter) {
        $MACAddress = $activeAdapter.MacAddress
        $ipInfo = Get-NetIPAddress -InterfaceIndex $activeAdapter.ifIndex -AddressFamily IPv4 -ErrorAction SilentlyContinue | Select-Object -First 1
        $IPv4Address = $ipInfo.IPAddress
    } else {
        $MACAddress  = "N/A"
        $IPv4Address = "N/A"
    }
    #endregion

    # ---------------------------------------------------------
    # Uptime
    # ---------------------------------------------------------
    Write-Section "Uptime"
    #region Uptime
    $lastBoot = $os.LastBootUpTime
    $uptimeSpan = (Get-Date) - $lastBoot
    $Uptime = "{0} Days, {1} Hours, {2} Minutes" -f $uptimeSpan.Days, $uptimeSpan.Hours, $uptimeSpan.Minutes
    #endregion

    # ---------------------------------------------------------
    # Build Result Object
    # ---------------------------------------------------------
    #region Build Result Object
    $SystemInfo = [PSCustomObject]@{
        ComputerName   = $ComputerName
        CurrentUser    = $CurrentUser

        Manufacturer   = $Manufacturer
        Model          = $Model
        SerialNumber   = $SerialNumber
        BIOSVersion    = $BIOSVersion

        WindowsEdition = $WindowsEdition
        Version        = $WindowsVersion
        Build          = $BuildNumber
        InstallDate    = $InstallDate

        CPU            = $CPUName
        TotalMemoryGB  = $MemoryGB

        DiskSizeGB     = $DiskSizeGB
        FreeSpaceGB    = $FreeSpaceGB

        IPv4           = $IPv4Address
        MACAddress     = $MACAddress

        Uptime         = $Uptime
    }
    #endregion

    Write-Success "System information collected successfully."

    # ---------------------------------------------------------
    # Display System Report
    # ---------------------------------------------------------
    Show-SystemReport -InputObject $SystemInfo

    if (-not [string]::IsNullOrWhiteSpace($ExportPath)) {
        Export-ToolkitReport `
            -InputObject $SystemInfo `
            -OutputPath $ExportPath `
            -Format JSON | Out-Null
        Write-Info "Report exported successfully: $ExportPath"
    }

}
catch {
    Write-ErrorMessage ("[{0}] {1}" -f $_.Exception.GetType().Name, $_.Exception.Message)
    exit 1
}