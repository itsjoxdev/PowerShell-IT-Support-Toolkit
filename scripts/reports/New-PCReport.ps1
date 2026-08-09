<#
.SYNOPSIS
Collects hardware, operating system, and environment information for an IT support PC report.

.DESCRIPTION
Retrieves detailed information about the local computer's hardware, operating system, 
and optionally network configuration, installed software, and services. Built for the 
PowerShell IT Support Toolkit.

.PARAMETER ExportPath
Optional path used to export the generated PC report.

.PARAMETER Format
Optional export format. Supported values are JSON or CSV. Defaults to JSON.

.PARAMETER IncludeNetwork
When specified, the script collects network adapter and IP configuration details.

.PARAMETER IncludeSoftware
When specified, the script collects installed software information from the registry.

.PARAMETER IncludeServices
When specified, the script collects Windows service status information.

.EXAMPLE
.\New-PCReport.ps1

.EXAMPLE
.\New-PCReport.ps1 -IncludeNetwork -IncludeSoftware -IncludeServices

.EXAMPLE
.\New-PCReport.ps1 -ExportPath ".\output\PCReport.json" -Format JSON

.NOTES
Project : PowerShell IT Support Toolkit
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
    [switch]$IncludeNetwork,

    [Parameter()]
    [switch]$IncludeSoftware,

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

    Write-Info "Starting PC report collection..."

    $pcReport = [PSCustomObject]@{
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
    $pcReport.Metadata = [PSCustomObject]@{
        CollectedAt = Get-ToolkitTimestamp
        CollectedBy = [Environment]::UserName
        IsAdmin     = (Test-Administrator)
    }

    # Computer
    try {
        $cs = Get-CimInstance Win32_ComputerSystem -ErrorAction Stop
        $pcReport.Computer = [PSCustomObject]@{
            ComputerName = $cs.Name
            Manufacturer = $cs.Manufacturer
            Model        = $cs.Model
            Domain       = $cs.Domain
            SystemType   = $cs.SystemType
            LoggedOnUser = if ($null -ne $cs.UserName) { $cs.UserName } else { "None" }
        }
        Write-Success "Collected Computer Information."
    }
    catch {
        Write-WarningMessage "Failed to collect Computer information: $($_.Exception.Message)"
    }

    # BIOS
    try {
        $bios = Get-CimInstance Win32_BIOS -ErrorAction Stop
        $pcReport.BIOS = [PSCustomObject]@{
            Manufacturer = $bios.Manufacturer
            Version      = $bios.SMBIOSBIOSVersion
            ReleaseDate  = if ($null -ne $bios.ReleaseDate) { $bios.ReleaseDate.ToString('yyyy-MM-dd') } else { "Unknown" }
            SerialNumber = $bios.SerialNumber
        }
        Write-Success "Collected BIOS Information."
    }
    catch {
        Write-WarningMessage "Failed to collect BIOS information: $($_.Exception.Message)"
    }

    # Operating System
    try {
        $os = Get-CimInstance Win32_OperatingSystem -ErrorAction Stop
        $lastBoot = if ($null -ne $os.LastBootUpTime) { $os.LastBootUpTime } else { $null }
        $uptime = if ($null -ne $lastBoot) { (Get-Date) - $lastBoot } else { $null }
        
        $pcReport.OperatingSystem = [PSCustomObject]@{
            ProductName     = $os.Caption
            Version         = $os.Version
            BuildNumber     = $os.BuildNumber
            Architecture    = $os.OSArchitecture
            InstallDate     = if ($null -ne $os.InstallDate) { $os.InstallDate.ToString('yyyy-MM-dd HH:mm:ss') } else { "Unknown" }
            LastBootTime    = if ($null -ne $lastBoot) { $lastBoot.ToString('yyyy-MM-dd HH:mm:ss') } else { "Unknown" }
            UptimeDays      = if ($null -ne $uptime) { [math]::Round($uptime.TotalDays, 2) } else { "Unknown" }
            SystemDirectory = $os.SystemDirectory
        }
        Write-Success "Collected Operating System Information."
    }
    catch {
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
        $pcReport.CPU = $cpuList
        Write-Success "Collected CPU Information."
    }
    catch {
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
        
        $pcReport.Memory = [PSCustomObject]@{
            TotalPhysicalGB = [math]::Round($totalMemBytes / 1GB, 2)
            Modules         = $memList
        }
        Write-Success "Collected Memory Information."
    }
    catch {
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

        $pcReport.Storage = [PSCustomObject]@{
            PhysicalDisks  = $diskList
            LogicalVolumes = $volList
        }
        Write-Success "Collected Storage Information."
    }
    catch {
        Write-WarningMessage "Failed to collect Storage information: $($_.Exception.Message)"
    }

    # Graphics
    try {
        $gpus = @(Get-CimInstance Win32_VideoController -ErrorAction Stop)
        $gpuList = @()
        foreach ($gpu in $gpus) {
            $gpuList += [PSCustomObject]@{
                Name          = $gpu.Name
                DriverVersion = $gpu.DriverVersion
                VideoMemoryMB = if ($null -ne $gpu.AdapterRAM) { [math]::Round($gpu.AdapterRAM / 1MB, 2) } else { "Unknown" }
                Status        = $gpu.Status
            }
        }
        $pcReport.Graphics = $gpuList
        Write-Success "Collected Graphics Information."
    }
    catch {
        Write-WarningMessage "Failed to collect Graphics information: $($_.Exception.Message)"
    }

    # Network
    if ($IncludeNetwork) {
    try {
        $netList = @()
        
        $netAdapters = @(Get-NetAdapter -ErrorAction SilentlyContinue | Where-Object { $_.Virtual -eq $false -or $_.Status -eq 'Up' })
        if (-not $netAdapters) {
            $netAdapters = @(Get-CimInstance Win32_NetworkAdapter -Filter "PhysicalAdapter=True" -ErrorAction Stop)
        }

        foreach ($adapter in $netAdapters) {
            $name = $adapter.Name
            if ($null -ne $adapter.InterfaceAlias) { $name = $adapter.InterfaceAlias }
            elseif ($null -ne $adapter.NetConnectionID) { $name = $adapter.NetConnectionID }
            
            $desc = "Unknown"
            if ($null -ne $adapter.InterfaceDescription) { $desc = $adapter.InterfaceDescription }
            elseif ($null -ne $adapter.Description) { $desc = $adapter.Description }
            
            $status = "Unknown"
            if ($null -ne $adapter.Status) { $status = $adapter.Status }
            elseif ($null -ne $adapter.NetConnectionStatus) { 
                if ($adapter.NetConnectionStatus -eq 2) { $status = "Up" } 
                else { $status = "Down" } 
            }
            
            $mac = $adapter.MacAddress
            
            $ipv4 = ""
            $ipv6 = ""
            $gw = ""
            $dns = @()

            if ($null -ne $adapter.InterfaceIndex) {
                $ipConfig = Get-NetIPConfiguration -InterfaceIndex $adapter.InterfaceIndex -ErrorAction SilentlyContinue
                if ($ipConfig) {
                    if ($ipConfig.IPv4Address) {
                        $ipv4Obj = @($ipConfig.IPv4Address.IPAddress | Where-Object { $_ -match '\.' }) | Select-Object -First 1
                        if ($null -ne $ipv4Obj) { $ipv4 = [string]$ipv4Obj }
                    }
                    if ($ipConfig.IPv6Address) {
                        $ipv6Obj = @($ipConfig.IPv6Address.IPAddress | Where-Object { $_ -match ':' }) | Select-Object -First 1
                        if ($null -ne $ipv6Obj) { $ipv6 = [string]$ipv6Obj }
                    }
                    if ($ipConfig.IPv4DefaultGateway) {
                        $gwObj = @($ipConfig.IPv4DefaultGateway.NextHop) | Select-Object -First 1
                        if ($null -ne $gwObj) { $gw = [string]$gwObj }
                    }
                    if ($ipConfig.DNSServer) { 
                        $dns = @($ipConfig.DNSServer.ServerAddresses) 
                    }
                }
            }
            
            if ([string]::IsNullOrWhiteSpace($ipv4) -and $null -ne $mac) {
                $wmiConfig = Get-CimInstance Win32_NetworkAdapterConfiguration -Filter "MACAddress='$mac' and IPEnabled=True" -ErrorAction SilentlyContinue | Select-Object -First 1
                if ($wmiConfig) {
                    if ($wmiConfig.IPAddress) {
                        $ipv4Obj = @($wmiConfig.IPAddress | Where-Object { $_ -match '\.' }) | Select-Object -First 1
                        if ($null -ne $ipv4Obj) { $ipv4 = [string]$ipv4Obj }
                        $ipv6Obj = @($wmiConfig.IPAddress | Where-Object { $_ -match ':' }) | Select-Object -First 1
                        if ($null -ne $ipv6Obj) { $ipv6 = [string]$ipv6Obj }
                    }
                    if ($wmiConfig.DefaultIPGateway) {
                        $gwObj = @($wmiConfig.DefaultIPGateway) | Select-Object -First 1
                        if ($null -ne $gwObj) { $gw = [string]$gwObj }
                    }
                    if ($wmiConfig.DNSServerSearchOrder) { 
                        $dns = @($wmiConfig.DNSServerSearchOrder) 
                    }
                }
            }

            if ([string]::IsNullOrWhiteSpace($name)) { $name = "Unknown" }
            if ([string]::IsNullOrWhiteSpace($desc)) { $desc = "Unknown" }
            if ([string]::IsNullOrWhiteSpace($status)) { $status = "Unknown" }
            if ([string]::IsNullOrWhiteSpace($mac)) { $mac = "Unknown" }
            if ([string]::IsNullOrWhiteSpace($ipv4)) { $ipv4 = "" }
            if ([string]::IsNullOrWhiteSpace($ipv6)) { $ipv6 = "" }
            if ([string]::IsNullOrWhiteSpace($gw)) { $gw = "" }

            $netList += [PSCustomObject]@{
                Name        = $name;
                Description = $desc;
                Status      = $status;
                MacAddress  = $mac;
                IPv4        = $ipv4;
                IPv6        = $ipv6;
                Gateway     = $gw;
                DNSServers  = $dns;
            }
        }
        
        $pcReport.Network = [PSCustomObject]@{
            Adapters = @($netList)
        }
    }
    catch {
        $pcReport.Network = [PSCustomObject]@{
            Adapters = @()
        }
    }
    }

    # Software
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
                                Name        = $name;
                                Version     = $version;
                                Publisher   = $publisher;
                                InstallDate = $installDate;
                            }
                        }
                    }
                }
            }
        }
        
        if ($softwareList.Count -gt 0) {
            $softwareList = @($softwareList | Sort-Object Name -Unique)
        }
        $pcReport.Software = $softwareList
        Write-Success "Collected $($pcReport.Software.Count) Installed Software items."
    }
    catch {
        Write-WarningMessage "Failed to collect Software information: $($_.Exception.Message)"
        $pcReport.Software = @()
    }

    # Services
    try {
        $services = @(Get-CimInstance Win32_Service -ErrorAction Stop)
        $svcList = @()
        foreach ($svc in $services) {
            $svcList += [PSCustomObject]@{
                Name        = $svc.Name;
                DisplayName = $svc.DisplayName;
                Status      = $svc.State;
                StartType   = $svc.StartMode;
            }
        }
        $pcReport.Services = $svcList
        Write-Success "Collected $($pcReport.Services.Count) Services."
    }
    catch {
        Write-WarningMessage "Failed to collect Services information: $($_.Exception.Message)"
        $pcReport.Services = @()
    }

    # ---------------------------------------------------------
    # Display System Report
    # ---------------------------------------------------------
    Write-Section "PC Report Summary"
    
    $summaryObj = [PSCustomObject]@{
        ComputerName   = if ($null -ne $pcReport.Computer) { $pcReport.Computer.ComputerName } else { "Unknown" };
        Manufacturer   = if ($null -ne $pcReport.Computer) { $pcReport.Computer.Manufacturer } else { "Unknown" };
        Model          = if ($null -ne $pcReport.Computer) { $pcReport.Computer.Model } else { "Unknown" };
        OSVersion      = if ($null -ne $pcReport.OperatingSystem) { "$($pcReport.OperatingSystem.ProductName) ($($pcReport.OperatingSystem.Version))" } else { "Unknown" };
        UptimeDays     = if ($null -ne $pcReport.OperatingSystem) { $pcReport.OperatingSystem.UptimeDays } else { "Unknown" };
        PhysicalRAM_GB = if ($null -ne $pcReport.Memory) { $pcReport.Memory.TotalPhysicalGB } else { "Unknown" };
        CPUModel       = if ($null -ne $pcReport.CPU -and $pcReport.CPU.Count -gt 0) { $pcReport.CPU[0].Name } else { "Unknown" };
        GPUs           = if ($null -ne $pcReport.Graphics) { $pcReport.Graphics.Count } else { 0 };
        PhysicalDisks  = if ($null -ne $pcReport.Storage -and $null -ne $pcReport.Storage.PhysicalDisks) { $pcReport.Storage.PhysicalDisks.Count } else { 0 };
        LogicalVolumes = if ($null -ne $pcReport.Storage -and $null -ne $pcReport.Storage.LogicalVolumes) { $pcReport.Storage.LogicalVolumes.Count } else { 0 };
    }
    
    if ($IncludeSoftware -and $null -ne $pcReport.Software) {
        $summaryObj | Add-Member -MemberType NoteProperty -Name "InstalledSoftware" -Value $pcReport.Software.Count
    }
    if ($IncludeServices -and $null -ne $pcReport.Services) {
        $summaryObj | Add-Member -MemberType NoteProperty -Name "Services" -Value $pcReport.Services.Count
    }
    
    Show-SystemReport -InputObject $summaryObj

    # ---------------------------------------------------------
    # Export Report
    # ---------------------------------------------------------
    if ([string]::IsNullOrWhiteSpace($ExportPath)) {
        $outDir = Initialize-OutputDirectory -Path (Join-Path $PSScriptRoot "..\..\output\reports")
        $ts = Get-ToolkitTimestamp -Format "yyyy-MM-dd-HHmmss"
        $ext = if ($Format -eq 'CSV') { "csv" } else { "json" }
        $ExportPath = Join-Path $outDir "PCReport-$ts.$ext"
    }
    
    Write-Section "Export Report"
    
    if ($Format -eq 'JSON' -and $ExportPath -notmatch '\.json$') {
        Write-WarningMessage "ExportFormat is JSON but ExportPath does not end in .json"
    }
    elseif ($Format -eq 'CSV' -and $ExportPath -notmatch '\.csv$') {
        Write-WarningMessage "ExportFormat is CSV but ExportPath does not end in .csv"
    }

    $exportObject = $pcReport
    if ($Format -eq 'CSV') {
        $exportObject = [PSCustomObject]@{
            CollectedAt  = if ($null -ne $pcReport.Metadata) { $pcReport.Metadata.CollectedAt } else { $null };
            CollectedBy  = if ($null -ne $pcReport.Metadata) { $pcReport.Metadata.CollectedBy } else { $null };
            ComputerName = if ($null -ne $pcReport.Computer) { $pcReport.Computer.ComputerName } else { $null };
            Manufacturer = if ($null -ne $pcReport.Computer) { $pcReport.Computer.Manufacturer } else { $null };
            Model        = if ($null -ne $pcReport.Computer) { $pcReport.Computer.Model } else { $null };
            SystemType   = if ($null -ne $pcReport.Computer) { $pcReport.Computer.SystemType } else { $null };
            LoggedOnUser = if ($null -ne $pcReport.Computer) { $pcReport.Computer.LoggedOnUser } else { $null };
            OSName       = if ($null -ne $pcReport.OperatingSystem) { $pcReport.OperatingSystem.ProductName } else { $null };
            OSVersion    = if ($null -ne $pcReport.OperatingSystem) { $pcReport.OperatingSystem.Version } else { $null };
            UptimeDays   = if ($null -ne $pcReport.OperatingSystem) { $pcReport.OperatingSystem.UptimeDays } else { $null };
            CPUModel     = if ($null -ne $pcReport.CPU -and $pcReport.CPU.Count -gt 0) { $pcReport.CPU[0].Name } else { $null };
            TotalRAM_GB  = if ($null -ne $pcReport.Memory) { $pcReport.Memory.TotalPhysicalGB } else { $null };
            TotalDisks   = if ($null -ne $pcReport.Storage -and $null -ne $pcReport.Storage.PhysicalDisks) { $pcReport.Storage.PhysicalDisks.Count } else { 0 };
            TotalVolumes = if ($null -ne $pcReport.Storage -and $null -ne $pcReport.Storage.LogicalVolumes) { $pcReport.Storage.LogicalVolumes.Count } else { 0 };
        }
    }
    
    Export-ToolkitReport -InputObject $exportObject -OutputPath $ExportPath -Format $Format | Out-Null
    Write-Info "Report:"
    Write-Host $ExportPath -ForegroundColor DarkGray

}
catch {
    Write-ErrorMessage ("[{0}] {1}" -f $_.Exception.GetType().Name, $_.Exception.Message)
    exit 1
}

