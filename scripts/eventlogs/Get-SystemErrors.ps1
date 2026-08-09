<#
.SYNOPSIS
Retrieve recent critical and error events from a system log.

.DESCRIPTION
Queries an event log (System by default) specifically for Level 1 (Critical) 
and Level 2 (Error) events to help diagnose OS-level instability.

.PARAMETER Days
The number of past days to query. Defaults to 7.

.PARAMETER MaximumEvents
The maximum number of events to return. Defaults to 500.

.PARAMETER LogName
The log to query for errors. Defaults to 'System'.

.PARAMETER ExportPath
Optional path used to export the generated report.

.EXAMPLE
.\Get-SystemErrors.ps1 -Days 3

.EXAMPLE
.\Get-SystemErrors.ps1 -LogName "Application" -MaximumEvents 50

.NOTES
Project : PowerShell IT Support Toolkit
Author  : Youssef S.Elhussainy - itsjoxdev
Version : 1.0.0
#>

[CmdletBinding()]
param(
    [Parameter()]
    [ValidateRange(1, [int]::MaxValue)]
    [int]$Days = 7,

    [Parameter()]
    [ValidateRange(1, [int]::MaxValue)]
    [int]$MaximumEvents = 500,

    [Parameter()]
    [string]$LogName = 'System',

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

    Write-Info "Querying '$LogName' for errors over the past $Days day(s)..."

    # ---------------------------------------------------------
    # Data Collection
    # ---------------------------------------------------------
    #region Data Collection
    $startTime = (Get-Date).AddDays(-$Days)
    
    # Levels: 1=Critical, 2=Error
    $filter = @{
        LogName   = $LogName
        StartTime = $startTime
        Level     = @(1, 2)
    }

    $events = $null
    try {
        $events = Get-WinEvent -FilterHashtable $filter -MaxEvents $MaximumEvents -ErrorAction Stop
    } catch {
        if ($_.Exception.Message -match "No events were found") {
            Write-Info "No errors or critical events found in log '$LogName' during this timeframe."
        } elseif ($_.CategoryInfo.Category -eq 'ObjectNotFound') {
            throw "The event log '$LogName' was not found on this system."
        } else {
            throw
        }
    }

    $results = @(
        if ($events) {
            foreach ($evt in $events) {
                $CollectedAt = Get-ToolkitTimestamp

                $levelStr = "Unknown"
                if ($null -ne $evt.LevelDisplayName) {
                    $levelStr = $evt.LevelDisplayName
                } elseif ($null -ne $evt.Level) {
                    switch ($evt.Level) {
                        1 { $levelStr = "Critical" }
                        2 { $levelStr = "Error" }
                        default { $levelStr = $evt.Level.ToString() }
                    }
                }

                $msg = "No message available."
                if (-not [string]::IsNullOrWhiteSpace($evt.Message)) {
                    $msg = $evt.Message.Trim()
                }

                $userNameStr = "N/A"
                if ($null -ne $evt.UserId) {
                    try {
                        $userNameStr = $evt.UserId.Translate([System.Security.Principal.NTAccount]).Value
                    } catch {
                        $userNameStr = $evt.UserId.Value
                    }
                }

                [PSCustomObject]@{
                    TimeCreated  = if ($null -ne $evt.TimeCreated) { $evt.TimeCreated.ToString("yyyy-MM-dd HH:mm:ss") } else { "Unknown" }
                    Id           = $evt.Id
                    Level        = $levelStr
                    ProviderName = $evt.ProviderName
                    LogName      = $evt.LogName
                    MachineName  = $evt.MachineName
                    UserName     = $userNameStr
                    Message      = $msg
                    CollectedAt  = $CollectedAt
                }
            }
        }
    )
    #endregion
    
    if ($results.Count -gt 0) {
        Write-Success "Retrieved $($results.Count) error/critical event(s)."
    }

    # ---------------------------------------------------------
    # Display Summary
    # ---------------------------------------------------------
    Write-Host ""
    $critCount = 0; $errCount = 0
    foreach ($r in $results) {
        if ($r.Level -eq 'Critical') { $critCount++ }
        elseif ($r.Level -eq 'Error') { $errCount++ }
    }

    Write-KeyValue -Key "Errors Found" -Value $results.Count -PadLength 16
    Write-KeyValue -Key "Critical" -Value $critCount -PadLength 16
    Write-KeyValue -Key "Error" -Value $errCount -PadLength 16
    Write-Host ""

    # ---------------------------------------------------------
    # Export Report
    # ---------------------------------------------------------
    if ([string]::IsNullOrWhiteSpace($ExportPath)) {
        $ExportPath = Get-ToolkitReportPath -ReportName "SystemErrors"
    }

    Export-ToolkitReport `
        -InputObject $results `
        -OutputPath $ExportPath `
        -Format JSON | Out-Null
        
    Write-Info "Report:"
    Write-Host $ExportPath -ForegroundColor DarkGray

}
catch {
    Write-ErrorMessage ("[{0}] {1}" -f $_.Exception.GetType().Name, $_.Exception.Message)
    exit 1
}
