<#
.SYNOPSIS
Export Windows Event Log entries from a specified log.

.DESCRIPTION
Queries a specified Windows Event Log for recent entries, supporting level, 
time-range, and count filtering. Uses efficient FilterHashtable queries.

.PARAMETER LogName
The name of the Windows Event Log to query (e.g., 'System', 'Application').

.PARAMETER Level
Filter by one or more event levels: Critical, Error, Warning, Information.

.PARAMETER StartTime
Optional start boundary for the event query.

.PARAMETER EndTime
Optional end boundary for the event query. Must be greater than or equal to StartTime if both are provided.

.PARAMETER MaximumEvents
The maximum number of events to return. Defaults to 500 if not specified.

.PARAMETER ExportPath
Optional path used to export the generated report.

.EXAMPLE
.\Export-EventLogs.ps1 -LogName "System" -Level Error, Warning -MaximumEvents 10

.EXAMPLE
.\Export-EventLogs.ps1 -LogName "Application" -StartTime (Get-Date).AddDays(-1) -ExportPath ".\output\AppEvents.json"

.NOTES
Project : PowerShell IT Support Toolkit
Author  : Youssef S.Elhussainy - itsjoxdev
Version : 1.0.0
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [ValidateNotNullOrEmpty()]
    [string]$LogName,

    [Parameter()]
    [ValidateSet('Critical', 'Error', 'Warning', 'Information')]
    [string[]]$Level,

    [Parameter()]
    [datetime]$StartTime,

    [Parameter()]
    [datetime]$EndTime,

    [Parameter()]
    [ValidateRange(1, [int]::MaxValue)]
    [int]$MaximumEvents = 500,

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

    Write-Info "Querying '$LogName' event log..."

    # ---------------------------------------------------------
    # Validation & Action Execution
    # ---------------------------------------------------------
    #region Validation & Action Execution
    
    # Strict validation for StartTime and EndTime
    $hasStartTime = $PSBoundParameters.ContainsKey('StartTime')
    $hasEndTime = $PSBoundParameters.ContainsKey('EndTime')

    if ($hasStartTime -and $hasEndTime) {
        if ($EndTime -lt $StartTime) {
            throw "The specified EndTime ($EndTime) is earlier than the StartTime ($StartTime). Please provide a valid chronological range."
        }
    }

    # Build efficient FilterHashtable
    $filter = @{ LogName = $LogName }
    if ($hasStartTime) { $filter.StartTime = $StartTime }
    if ($hasEndTime) { $filter.EndTime = $EndTime }
    
    if ($PSBoundParameters.ContainsKey('Level')) {
        $levelInts = @()
        foreach ($lvl in $Level) {
            switch ($lvl) {
                'Critical' { $levelInts += 1 }
                'Error' { $levelInts += 2 }
                'Warning' { $levelInts += 3 }
                'Information' { $levelInts += 4 }
            }
        }
        if ($levelInts.Count -gt 0) {
            $filter.Level = $levelInts
        }
    }

    $events = $null
    try {
        $events = Get-WinEvent -FilterHashtable $filter -MaxEvents $MaximumEvents -ErrorAction Stop
    } catch {
        if ($_.Exception.Message -match "No events were found") {
            Write-Info "No matching events found in log '$LogName'."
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
                
                # Map integer level back to readable string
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

                [PSCustomObject]@{
                    LogName      = $evt.LogName
                    TimeCreated  = if ($null -ne $evt.TimeCreated) { $evt.TimeCreated.ToString("yyyy-MM-dd HH:mm:ss") } else { "Unknown" }
                    Id           = $evt.Id
                    Level        = $levelStr
                    ProviderName = $evt.ProviderName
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
        Write-Success "Retrieved $($results.Count) event(s)."
    }

    # ---------------------------------------------------------
    # Display Summary
    # ---------------------------------------------------------
    Write-Host ""
    $critCount = 0; $errCount = 0; $warnCount = 0; $infoCount = 0
    foreach ($r in $results) {
        if ($r.Level -eq 'Critical') { $critCount++ }
        elseif ($r.Level -eq 'Error') { $errCount++ }
        elseif ($r.Level -eq 'Warning') { $warnCount++ }
        elseif ($r.Level -eq 'Information') { $infoCount++ }
    }

    Write-KeyValue -Key "Log Name" -Value $LogName -PadLength 18
    Write-KeyValue -Key "Events Found" -Value $results.Count -PadLength 18
    Write-KeyValue -Key "Critical" -Value $critCount -PadLength 18
    Write-KeyValue -Key "Error" -Value $errCount -PadLength 18
    Write-KeyValue -Key "Warning" -Value $warnCount -PadLength 18
    Write-KeyValue -Key "Information" -Value $infoCount -PadLength 18
    Write-Host ""

    # ---------------------------------------------------------
    # Export Report
    # ---------------------------------------------------------
    if ([string]::IsNullOrWhiteSpace($ExportPath)) {
        $outDir = Initialize-OutputDirectory -Path (Join-Path $PSScriptRoot "..\..\output\exports")
        $ts = Get-ToolkitTimestamp -Format "yyyy-MM-dd-HHmmss"
        $ExportPath = Join-Path $outDir "EventLogs-$LogName-$ts.json"
    }

    Export-ToolkitReport `
        -InputObject $results `
        -OutputPath $ExportPath `
        -Format JSON | Out-Null
        
    Write-Info "Exported to:"
    Write-Host $ExportPath -ForegroundColor DarkGray
}
catch {
    Write-ErrorMessage ("[{0}] {1}" -f $_.Exception.GetType().Name, $_.Exception.Message)
    exit 1
}
