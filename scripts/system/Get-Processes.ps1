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
    Write-Section "Top 25 Processes (by CPU)"
    
    $processes = Get-Process -ErrorAction SilentlyContinue | Sort-Object { 
        $val = 0
        try { $val = $_.CPU } catch {}
        $val
    } -Descending | Select-Object -First 25
    
    $report = @()
    foreach ($proc in $processes) {
        $cpu = $null
        $mem = $null
        $desc = $null
        
        try { if ($null -ne $proc.CPU) { $cpu = [math]::Round($proc.CPU, 2) } } catch {}
        try { if ($null -ne $proc.WorkingSet) { $mem = [math]::Round($proc.WorkingSet / 1MB, 2) } } catch {}
        try { $desc = $proc.Description } catch {}
        
        $report += [PSCustomObject]@{
            Id          = $proc.Id
            Name        = $proc.Name
            CPU         = $cpu
            MemoryMB    = $mem
            Description = $desc
        }
    }
    
    $report | Format-Table -AutoSize
    
    Write-Success "Process information collected successfully."

    if (-not [string]::IsNullOrWhiteSpace($ExportPath)) {
        Export-ToolkitReport `
            -InputObject $report `
            -OutputPath $ExportPath `
            -Format JSON | Out-Null
        Write-Info "Report exported successfully: $ExportPath"
    }

}
catch {
    Write-ErrorMessage ("[{0}] {1}" -f $_.Exception.GetType().Name, $_.Exception.Message)
    exit 1
}
