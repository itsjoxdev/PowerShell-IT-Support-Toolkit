<#
.SYNOPSIS
Retrieve Windows boot and shutdown diagnostic events.

.DESCRIPTION
Queries the System event log (and optionally the Diagnostics-Performance log) 
for events related to system boot, shutdown, unexpected shutdown/restart, and related performance diagnostics.

.PARAMETER Days
The number of past days to query. Defaults to 7.

.PARAMETER MaximumEvents
The maximum number of events to return. Defaults to 500 if not specified.

.PARAMETER ExportPath
Optional path used to export the generated report.

.EXAMPLE
.\Get-BootEvents.ps1 -Days 3

.EXAMPLE
.\Get-BootEvents.ps1 -Days 30 -ExportPath ".\output\BootEvents.json"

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
    [ValidateNotNullOrEmpty()]
    [string]$ExportPath
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# Import common module
$CommonModule = Join-Path $PSScriptRoot "..\common\Common.psm1"
Import-Module $CommonModule -Force

try {
    Show-Banner -ScriptName $MyInvocation.MyCommand.Name

    Write-Info "Querying boot and shutdown diagnostic events over the past $Days day(s)..."
    Write-Section "Data Collection"

    # ---------------------------------------------------------
    # Data Collection
    # ---------------------------------------------------------
    #region Data Collection
    $now = Get-Date
    $startTime = $now.AddDays(-$Days)
    
    # Primary Boot/Shutdown events from System log
    $systemFilter = @{
        LogName   = 'System'
        StartTime = $startTime
        Id        = @(6005, 6006, 6008, 6009, 41, 109, 1074)
    }

    $events = @()
    try {
        $sysEvents = Get-WinEvent -FilterHashtable $systemFilter -MaxEvents $MaximumEvents -ErrorAction Stop
        if ($sysEvents) { $events += $sysEvents }
    } catch {
        if ($_.FullyQualifiedErrorId -match 'NoMatchingEventsFound') {
            # Expected if zero boot events occurred in the timeframe
        } elseif ($_.CategoryInfo.Category -eq 'ObjectNotFound') {
            throw "The event log 'System' was not found on this system."
        } else {
            throw
        }
    }

    # Optional enrichment: Microsoft-Windows-Diagnostics-Performance/Operational
    $diagFilter = @{
        LogName   = 'Microsoft-Windows-Diagnostics-Performance/Operational'
        StartTime = $startTime
        Id        = @(100, 200)
    }
    
    # MICRO-OPTIMIZATION: If System log fully satisfied the MaximumEvents quota, 
    # we can safely raise the Diag filter StartTime to the oldest retrieved System event.
    # Any Diag event older than this boundary would be discarded anyway during the final global sort.
    if ($events.Count -ge $MaximumEvents) {
        $sysOldestTime = $events[-1].TimeCreated
        if ($sysOldestTime -gt $diagFilter.StartTime) {
            $diagFilter.StartTime = $sysOldestTime
        }
    }
    
    try {
        $diagEvents = Get-WinEvent -FilterHashtable $diagFilter -MaxEvents $MaximumEvents -ErrorAction Stop
        if ($diagEvents) { $events += $diagEvents }
    } catch {
        if ($_.FullyQualifiedErrorId -notmatch 'NoMatchingEventsFound' -and $_.CategoryInfo.Category -ne 'ObjectNotFound') {
            Write-WarningMessage "Optional Diagnostics-Performance log could not be queried: $($_.Exception.Message)"
        }
    }

    if (-not $events -or $events.Count -eq 0) {
        Write-Info "No boot/shutdown diagnostic events found in the specified timeframe."
    }

    # Sort events newest to oldest for quick triage, limit to MaximumEvents if needed
    if ($events) {
        $events = @($events | Sort-Object TimeCreated -Descending)
        if ($MaximumEvents -gt 0 -and $events.Count -gt $MaximumEvents) {
            $events = $events[0..($MaximumEvents - 1)]
        }
    }

    $results = @(
        if ($events) {
            $CollectedAt = Get-ToolkitTimestamp
            foreach ($evt in $events) {

                $levelStr = "Unknown"
                if ($null -ne $evt.LevelDisplayName) {
                    $levelStr = $evt.LevelDisplayName
                } elseif ($null -ne $evt.Level) {
                    switch ($evt.Level) {
                        1 { $levelStr = "Critical" }
                        2 { $levelStr = "Error" }
                        3 { $levelStr = "Warning" }
                        4 { $levelStr = "Information" }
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

                $category = "OtherDiagnostic"
                if ($evt.LogName -eq 'System') {
                    switch ($evt.Id) {
                        6005 { $category = "Boot" }
                        6009 { $category = "Boot" }
                        6006 { $category = "Shutdown" }
                        109  { $category = "Shutdown" }
                        1074 { $category = "Shutdown" }
                        6008 { $category = "UnexpectedShutdown" }
                        41   { $category = "UnexpectedShutdown" }
                    }
                } elseif ($evt.LogName -eq 'Microsoft-Windows-Diagnostics-Performance/Operational') {
                    switch ($evt.Id) {
                        100 { $category = "BootPerformance" }
                        200 { $category = "ShutdownPerformance" }
                    }
                }

                [PSCustomObject]@{
                    TimeCreated  = if ($null -ne $evt.TimeCreated) { $evt.TimeCreated.ToString("yyyy-MM-dd HH:mm:ss") } else { "Unknown" }
                    Id           = $evt.Id
                    Category     = $category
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
        $boot = 0; $shut = 0; $unexp = 0; $perf = 0
        foreach ($r in $results) {
            switch ($r.Category) {
                'Boot' { $boot++ }
                'Shutdown' { $shut++ }
                'UnexpectedShutdown' { $unexp++ }
                'BootPerformance' { $perf++ }
                'ShutdownPerformance' { $perf++ }
            }
        }
        Write-Success "Retrieved $($results.Count) event(s) ($boot Boot, $shut Shutdown, $unexp Unexpected, $perf Performance)."

        # ---------------------------------------------------------
        # Display System Report
        # ---------------------------------------------------------
        #region Display System Report
        foreach ($res in $results) {
            Show-SystemReport `
                -Title "SYSTEM BOOT/SHUTDOWN EVENT: $($res.ProviderName) [$($res.Id)]" `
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

}
catch {
    Write-ErrorMessage ("[{0}] {1}" -f $_.Exception.GetType().Name, $_.Exception.Message)
    exit 1
}
