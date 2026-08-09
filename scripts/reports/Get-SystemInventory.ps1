<#
.SYNOPSIS
Collects hardware, operating system, and environment information for an IT support inventory.

.DESCRIPTION
Retrieves detailed information about the local computer's hardware (CPU, Memory, Storage, Graphics), 
operating system, and optionally network configuration, installed software, and services. 
Built for the PowerShell IT Support Toolkit.

.PARAMETER ExportPath
Optional path used to export the generated system inventory report.

.PARAMETER Format
Optional export format. Supported values are JSON or CSV. Defaults to JSON.

.PARAMETER IncludeSoftware
When specified, the script collects installed software information from the registry.

.PARAMETER IncludeNetwork
When specified, the script collects network adapter and IP configuration details.

.PARAMETER IncludeServices
When specified, the script collects Windows service status information.

.EXAMPLE
.\Get-SystemInventory.ps1

.EXAMPLE
.\Get-SystemInventory.ps1 -IncludeSoftware -IncludeNetwork -IncludeServices

.EXAMPLE
.\Get-SystemInventory.ps1 -ExportPath ".\output\SystemInventory.json" -Format JSON

.NOTES
Project : PowerShell IT Support Toolkit
Author  : Youssef S.Elhussainy - itsjoxdev
Version : 1.0.0
#>

[CmdletBinding()]
param(
    [Parameter()]
    [ValidateNotNullOrEmpty()]
    [string]$ExportPath,

    [Parameter()]
    [ValidateSet('JSON', 'CSV')]
    [string]$Format = 'JSON',

    [Parameter()]
    [switch]$IncludeSoftware,

    [Parameter()]
    [switch]$IncludeNetwork,

    [Parameter()]
    [switch]$IncludeServices
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# Import common module
$CommonModule = Join-Path $PSScriptRoot "..\common\Common.psm1"
Import-Module $CommonModule -Force

try {
    Show-Banner -ScriptName $MyInvocation.MyCommand.Name

    Write-Info "Starting system inventory collection..."

    $inventory = [PSCustomObject]@{
        Metadata        = $null
        Computer        = $null
        OperatingSystem = $null
        BIOS            = $null
        CPU             = $null
        Memory          = $null
        Storage         = $null
        Graphics        = $null
        Network         = $null
        Software        = $null
        Services        = $null
    }

    # ---------------------------------------------------------
    # Data Collection
    # ---------------------------------------------------------
    Write-Section "Data Collection"

    # Metadata
    $inventory.Metadata = [PSCustomObject]@{
        CollectedAt = Get-ToolkitTimestamp
        CollectedBy = [Environment]::UserName
        IsAdmin     = (Test-Administrator)
    }

    # Computer
    try {
        $cs = Get-CimInstance Win32_ComputerSystem -ErrorAction Stop
        $inventory.Computer = [PSCustomObject]@{
            ComputerName = $cs.Name
            Manufacturer = $cs.Manufacturer
            Model        = $cs.Model
            Owner        = $cs.PrimaryOwnerName
            Domain       = $cs.Domain
        }
        Write-Success "Collected Computer Information."
    } catch {
        Write-WarningMessage "Failed to collect Computer information: $($_.Exception.Message)"
    }

    # BIOS
    try {
        $bios = Get-CimInstance Win32_BIOS -ErrorAction Stop
        $inventory.BIOS = [PSCustomObject]@{
            Manufacturer = $bios.Manufacturer
            Name         = $bios.Name
            Version      = $bios.SMBIOSBIOSVersion
            ReleaseDate  = if ($null -ne $bios.ReleaseDate) { $bios.ReleaseDate.ToString('yyyy-MM-dd') } else { "Unknown" }
            SerialNumber = $bios.SerialNumber
        }
        Write-Success "Collected BIOS Information."
    } catch {
        Write-WarningMessage "Failed to collect BIOS information: $($_.Exception.Message)"
    }

    # Operating System
    try {
        $os = Get-CimInstance Win32_OperatingSystem -ErrorAction Stop
        $lastBoot = if ($null -ne $os.LastBootUpTime) { $os.LastBootUpTime } else { $null }
        $uptime = if ($null -ne $lastBoot) { (Get-Date) - $lastBoot } else { $null }
        
        $inventory.OperatingSystem = [PSCustomObject]@{
            ProductName      = $os.Caption
            Version          = $os.Version
            BuildNumber      = $os.BuildNumber
            Architecture     = $os.OSArchitecture
            InstallDate      = if ($null -ne $os.InstallDate) { $os.InstallDate.ToString('yyyy-MM-dd HH:mm:ss') } else { "Unknown" }
            LastBootTime     = if ($null -ne $lastBoot) { $lastBoot.ToString('yyyy-MM-dd HH:mm:ss') } else { "Unknown" }
            UptimeDays       = if ($null -ne $uptime) { [math]::Round($uptime.TotalDays, 2) } else { "Unknown" }
            SystemDirectory  = $os.SystemDirectory
            Locale           = $os.Locale
        }
        Write-Success "Collected Operating System Information."
    } catch {
        Write-WarningMessage "Failed to collect Operating System information: $($_.Exception.Message)"
    }

    # CPU
    try {
        $cpus = @(Get-CimInstance Win32_Processor -ErrorAction Stop)
        $cpuList = @()
        foreach ($cpu in $cpus) {
            $cpuList += [PSCustomObject]@{
                Name              = $cpu.Name
                Manufacturer      = $cpu.Manufacturer
                NumberOfCores     = $cpu.NumberOfCores
                LogicalProcessors = $cpu.NumberOfLogicalProcessors
                MaxClockSpeed     = $cpu.MaxClockSpeed
                Architecture      = switch ($cpu.Architecture) {
                    0 { "x86" }
                    9 { "x64" }
                    12 { "ARM64" }
                    default { "Unknown ($($cpu.Architecture))" }
                }
            }
        }
        $inventory.CPU = $cpuList
        Write-Success "Collected CPU Information."
    } catch {
        Write-WarningMessage "Failed to collect CPU information: $($_.Exception.Message)"
    }

    # Memory
    try {
        $memModules = @(Get-CimInstance Win32_PhysicalMemory -ErrorAction Stop)
        $totalMemBytes = 0
        $memList = @()
        foreach ($mem in $memModules) {
            $cap = 0
            if ($null -ne $mem.Capacity) { $cap = $mem.Capacity }
            $totalMemBytes += $cap
            $memList += [PSCustomObject]@{
                Manufacturer = $mem.Manufacturer
                PartNumber   = if ($null -ne $mem.PartNumber) { $mem.PartNumber.Trim() } else { "Unknown" }
                CapacityGB   = [math]::Round($cap / 1GB, 2)
                Speed        = $mem.Speed
            }
        }
        
        $inventory.Memory = [PSCustomObject]@{
            TotalPhysicalGB = [math]::Round($totalMemBytes / 1GB, 2)
            Modules         = $memList
        }
        Write-Success "Collected Memory Information."
    } catch {
        Write-WarningMessage "Failed to collect Memory information: $($_.Exception.Message)"
    }

    # Storage
    try {
        $disks = @(Get-CimInstance Win32_DiskDrive -ErrorAction Stop)
        $diskList = @()
        foreach ($disk in $disks) {
            $diskList += [PSCustomObject]@{
                Model        = $disk.Model
                SerialNumber = if ($null -ne $disk.SerialNumber) { $disk.SerialNumber.Trim() } else { "Unknown" }
                MediaType    = $disk.MediaType
                SizeGB       = if ($null -ne $disk.Size -and $disk.Size -gt 0) { [math]::Round($disk.Size / 1GB, 2) } else { 0 }
                Status       = $disk.Status
            }
        }

        $volumes = @(Get-CimInstance Win32_LogicalDisk -Filter "DriveType=3" -ErrorAction Stop)
        $volList = @()
        foreach ($vol in $volumes) {
            $freePct = 0
            $freeSpace = if ($null -ne $vol.FreeSpace) { $vol.FreeSpace } else { 0 }
            if ($null -ne $vol.Size -and $vol.Size -gt 0) {
                $freePct = [math]::Round(($freeSpace / $vol.Size) * 100, 2)
            }
            $volList += [PSCustomObject]@{
                DriveLetter = $vol.DeviceID
                FileSystem  = $vol.FileSystem
                SizeGB      = if ($null -ne $vol.Size) { [math]::Round($vol.Size / 1GB, 2) } else { 0 }
                FreeSpaceGB = if ($null -ne $vol.FreeSpace) { [math]::Round($vol.FreeSpace / 1GB, 2) } else { 0 }
                FreePercent = $freePct
            }
        }

        $inventory.Storage = [PSCustomObject]@{
            PhysicalDisks  = $diskList
            LogicalVolumes = $volList
        }
        Write-Success "Collected Storage Information."
    } catch {
        Write-WarningMessage "Failed to collect Storage information: $($_.Exception.Message)"
    }

    # Graphics
    try {
        $gpus = @(Get-CimInstance Win32_VideoController -ErrorAction Stop)
        $gpuList = @()
        foreach ($gpu in $gpus) {
            $gpuList += [PSCustomObject]@{
                Name         = $gpu.Name
                DriverVersion= $gpu.DriverVersion
                VideoMemoryMB= if ($null -ne $gpu.AdapterRAM) { [math]::Round($gpu.AdapterRAM / 1MB, 2) } else { "Unknown" }
                Status       = $gpu.Status
            }
        }
        $inventory.Graphics = $gpuList
        Write-Success "Collected Graphics Information."
    } catch {
        Write-WarningMessage "Failed to collect Graphics information: $($_.Exception.Message)"
    }

    # Network
    if ($IncludeNetwork) {
        try {
            $adapters = @(Get-CimInstance Win32_NetworkAdapterConfiguration -Filter "IPEnabled=True" -ErrorAction Stop)
            $netList = @()
            
            $netAdapters = $null
            try { $netAdapters = Get-NetAdapter -ErrorAction SilentlyContinue } catch {}

            foreach ($adapter in $adapters) {
                $ipArray = @()
                if ($null -ne $adapter.IPAddress) {
                    $ipArray = @($adapter.IPAddress)
                }
                
                $ipv4 = @($ipArray | Where-Object { $_ -match '\.' }) -join ', '
                $ipv6 = @($ipArray | Where-Object { $_ -match ':' }) -join ', '
                
                $linkSpeed = "Unknown"
                if ($null -ne $netAdapters -and $null -ne $adapter.MACAddress) {
                    $na = $netAdapters | Where-Object { ($null -ne $_.MacAddress) -and ($_.MacAddress -replace '-', ':' -eq $adapter.MACAddress) } | Select-Object -First 1
                    if ($null -ne $na -and $null -ne $na.LinkSpeed) { $linkSpeed = $na.LinkSpeed }
                }

                $netList += [PSCustomObject]@{
                    Description     = $adapter.Description
                    MACAddress      = $adapter.MACAddress
                    LinkSpeed       = $linkSpeed
                    IPv4Address     = if ([string]::IsNullOrWhiteSpace($ipv4)) { "None" } else { $ipv4 }
                    IPv6Address     = if ([string]::IsNullOrWhiteSpace($ipv6)) { "None" } else { $ipv6 }
                    DefaultGateways = if ($null -ne $adapter.DefaultIPGateway) { $adapter.DefaultIPGateway -join ', ' } else { "None" }
                    DNSServers      = if ($null -ne $adapter.DNSServerSearchOrder) { $adapter.DNSServerSearchOrder -join ', ' } else { "None" }
                    DHCPEnabled     = $adapter.DHCPEnabled
                }
            }
            $inventory.Network = $netList
            Write-Success "Collected Network Information."
        } catch {
            Write-WarningMessage "Failed to collect Network information: $($_.Exception.Message)"
        }
    }

    # Software
    if ($IncludeSoftware) {
        try {
            $softwareList = @()
            $paths = @(
                "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*",
                "HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*",
                "HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*"
            )
            
            foreach ($path in $paths) {
                $keys = Get-ItemProperty -Path $path -ErrorAction SilentlyContinue
                if ($null -ne $keys) {
                    foreach ($key in $keys) {
                        if ($null -ne $key.PSObject.Properties['DisplayName']) {
                            $name = $key.DisplayName
                            if (-not [string]::IsNullOrWhiteSpace($name)) {
                                $version = if ($null -ne $key.PSObject.Properties['DisplayVersion']) { $key.DisplayVersion } else { "Unknown" }
                                $publisher = if ($null -ne $key.PSObject.Properties['Publisher']) { $key.Publisher } else { "Unknown" }
                                $installDate = if ($null -ne $key.PSObject.Properties['InstallDate']) { $key.InstallDate } else { "Unknown" }

                                $softwareList += [PSCustomObject]@{
                                    Name        = [string]$name
                                    Version     = [string]$version
                                    Publisher   = [string]$publisher
                                    InstallDate = [string]$installDate
                                }
                            }
                        }
                    }
                }
            }
            
            if ($softwareList.Count -gt 0) {
                $softwareList = @($softwareList | Sort-Object Name -Unique)
            }
            $inventory.Software = $softwareList
            Write-Success "Collected $($inventory.Software.Count) Installed Software items."
        } catch {
            Write-WarningMessage "Failed to collect Software information: $($_.Exception.Message)"
        }
    }

    # Services
    if ($IncludeServices) {
        try {
            $services = @(Get-CimInstance Win32_Service -ErrorAction Stop)
            $svcList = @()
            foreach ($svc in $services) {
                $svcList += [PSCustomObject]@{
                    Name        = $svc.Name
                    DisplayName = $svc.DisplayName
                    Status      = $svc.State
                    StartMode   = $svc.StartMode
                    StartName   = $svc.StartName
                }
            }
            $inventory.Services = $svcList
            Write-Success "Collected $($inventory.Services.Count) Services."
        } catch {
            Write-WarningMessage "Failed to collect Services information: $($_.Exception.Message)"
        }
    }

    # ---------------------------------------------------------
    # Display System Report
    # ---------------------------------------------------------
    Write-Section "Inventory Summary"
    
    $summaryObj = [PSCustomObject]@{
        ComputerName   = if ($null -ne $inventory.Computer) { $inventory.Computer.ComputerName } else { "Unknown" }
        OSVersion      = if ($null -ne $inventory.OperatingSystem) { "$($inventory.OperatingSystem.ProductName) ($($inventory.OperatingSystem.Version))" } else { "Unknown" }
        UptimeDays     = if ($null -ne $inventory.OperatingSystem) { $inventory.OperatingSystem.UptimeDays } else { "Unknown" }
        PhysicalRAM_GB = if ($null -ne $inventory.Memory) { $inventory.Memory.TotalPhysicalGB } else { "Unknown" }
        RAMModules     = if ($null -ne $inventory.Memory -and $null -ne $inventory.Memory.Modules) { $inventory.Memory.Modules.Count } else { 0 }
        CPUModel       = if ($null -ne $inventory.CPU -and $inventory.CPU.Count -gt 0) { $inventory.CPU[0].Name } else { "Unknown" }
        GPUs           = if ($null -ne $inventory.Graphics) { $inventory.Graphics.Count } else { 0 }
        PhysicalDisks  = if ($null -ne $inventory.Storage -and $null -ne $inventory.Storage.PhysicalDisks) { $inventory.Storage.PhysicalDisks.Count } else { 0 }
        LogicalVolumes = if ($null -ne $inventory.Storage -and $null -ne $inventory.Storage.LogicalVolumes) { $inventory.Storage.LogicalVolumes.Count } else { 0 }
    }
    
    if ($IncludeSoftware -and $null -ne $inventory.Software) {
        $summaryObj | Add-Member -MemberType NoteProperty -Name "InstalledSoftware" -Value $inventory.Software.Count
    }
    if ($IncludeServices -and $null -ne $inventory.Services) {
        $summaryObj | Add-Member -MemberType NoteProperty -Name "Services" -Value $inventory.Services.Count
    }
    
    Show-SystemReport -InputObject $summaryObj

    # ---------------------------------------------------------
    # Export Report
    # ---------------------------------------------------------
    if (-not [string]::IsNullOrWhiteSpace($ExportPath)) {
        Write-Section "Export Report"
        
        if ($Format -eq 'JSON' -and $ExportPath -notmatch '\.json$') {
            Write-WarningMessage "ExportFormat is JSON but ExportPath does not end in .json"
        } elseif ($Format -eq 'CSV' -and $ExportPath -notmatch '\.csv$') {
            Write-WarningMessage "ExportFormat is CSV but ExportPath does not end in .csv"
        }

        $exportObject = $inventory
        if ($Format -eq 'CSV') {
            $exportObject = [PSCustomObject]@{
                CollectedAt    = if ($null -ne $inventory.Metadata) { $inventory.Metadata.CollectedAt } else { $null }
                CollectedBy    = if ($null -ne $inventory.Metadata) { $inventory.Metadata.CollectedBy } else { $null }
                ComputerName   = if ($null -ne $inventory.Computer) { $inventory.Computer.ComputerName } else { $null }
                Manufacturer   = if ($null -ne $inventory.Computer) { $inventory.Computer.Manufacturer } else { $null }
                Model          = if ($null -ne $inventory.Computer) { $inventory.Computer.Model } else { $null }
                OSName         = if ($null -ne $inventory.OperatingSystem) { $inventory.OperatingSystem.ProductName } else { $null }
                OSVersion      = if ($null -ne $inventory.OperatingSystem) { $inventory.OperatingSystem.Version } else { $null }
                UptimeDays     = if ($null -ne $inventory.OperatingSystem) { $inventory.OperatingSystem.UptimeDays } else { $null }
                CPUModel       = if ($null -ne $inventory.CPU -and $inventory.CPU.Count -gt 0) { $inventory.CPU[0].Name } else { $null }
                TotalRAM_GB    = if ($null -ne $inventory.Memory) { $inventory.Memory.TotalPhysicalGB } else { $null }
                TotalDisks     = if ($null -ne $inventory.Storage -and $null -ne $inventory.Storage.PhysicalDisks) { $inventory.Storage.PhysicalDisks.Count } else { 0 }
                TotalVolumes   = if ($null -ne $inventory.Storage -and $null -ne $inventory.Storage.LogicalVolumes) { $inventory.Storage.LogicalVolumes.Count } else { 0 }
            }
        }
        
        Export-ToolkitReport -InputObject $exportObject -OutputPath $ExportPath -Format $Format | Out-Null
        Write-Info "Inventory exported successfully: $ExportPath"
    }

}
catch {
    Write-ErrorMessage ("[{0}] {1}" -f $_.Exception.GetType().Name, $_.Exception.Message)
    exit 1
}
