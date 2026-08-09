<#
.SYNOPSIS
Retrieves essential running process information for Windows computers.

.DESCRIPTION
Collects key running processes to assist IT Support Engineers during 
troubleshooting and system diagnostics.

.PARAMETER ExportPath
Optional path used to export the generated report.

.EXAMPLE
.\Get-Processes.ps1

.EXAMPLE
.\Get-Processes.ps1 -ExportPath ".\output\Processes.json"

.NOTES
Project : PowerShell IT Support Toolkit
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

    Write-Info "Collecting running processes..."
    Write-Host ""
    Write-Section "Top 25 Processes (by CPU)"

    $allProcesses = Get-Process -ErrorAction SilentlyContinue
    
    $processes = $allProcesses | Sort-Object { 
        $val = 0
        try { 
            if ($null -ne $_.CPU) { 
                $val = $_.CPU 
            } 
        } 
        catch {
        }
        $val
    } -Descending | Select-Object -First 25
    
    $report = @()
    foreach ($proc in $processes) {
        $cpu = $null
        $mem = $null
        $desc = $null
        
        try { 
            if ($null -ne $proc.CPU) { 
                $cpu = [math]::Round($proc.CPU, 2) 
            } 
        } 
        catch {
        }

        try { 
            if ($null -ne $proc.WorkingSet) { 
                $mem = [math]::Round($proc.WorkingSet / 1MB, 2) 
            } 
        } 
        catch {
        }

        try { 
            $desc = $proc.Description 
        } 
        catch {
        }
        
        $report += [PSCustomObject]@{
            Id          = $proc.Id
            Name        = $proc.Name
            CPU         = $cpu
            MemoryMB    = $mem
            Description = $desc
        }
    }
    
    $topProcName = ""
    $topCpu = $null
    
    if ($processes.Count -gt 0) {
        $topProcName = $processes[0].Name
        try { 
            if ($null -ne $processes[0].CPU) { 
                $topCpu = [math]::Round($processes[0].CPU, 2) 
            } 
        } 
        catch {
        }
    }

    Write-KeyValue -Key "Processes Collected" -Value $allProcesses.Count -PadLength 20
    Write-KeyValue -Key "Top CPU Process" -Value $topProcName -PadLength 20
    Write-KeyValue -Key "Top CPU Usage" -Value $topCpu -PadLength 20
    Write-Host ""

    if ([string]::IsNullOrWhiteSpace($ExportPath)) {
        $ExportPath = Get-ToolkitReportPath -ReportName "Processes"
    }

    Export-ToolkitReport `
        -InputObject $report `
        -OutputPath $ExportPath `
        -Format JSON | Out-Null
        
    Write-Info "Report:"
    Write-Host $ExportPath -ForegroundColor DarkGray
    Write-Host ""
    
    Write-Success "Process information collected successfully."
}
catch {
    Write-ErrorMessage ("[{0}] {1}" -f $_.Exception.GetType().Name, $_.Exception.Message)
    exit 1
}
