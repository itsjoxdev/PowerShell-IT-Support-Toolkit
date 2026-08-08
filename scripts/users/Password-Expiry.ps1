<#
.SYNOPSIS
Report password expiration information for local Windows user accounts.

.DESCRIPTION
Analyzes one or all local user accounts to determine password expiration dates,
flags, and statuses. Strictly read-only. Classifies passwords as NeverExpires,
Expired, ExpiringSoon (<= 14 days), Valid, or Unknown.

.PARAMETER UserName
Optional exact name of the local user account to query. If omitted, queries all.

.PARAMETER ExportPath
Optional path used to export the generated report.

.EXAMPLE
.\Password-Expiry.ps1

.EXAMPLE
.\Password-Expiry.ps1 -UserName "TestUser" -ExportPath ".\output\PasswordExpiry.json"

.NOTES
Project : PowerShell IT Support Toolkit
Author  : Youssef S.Elhussainy - itsjoxdev
Version : 1.0.0
#>

[CmdletBinding()]
param(
    [Parameter()]
    [string]$UserName,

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

    if (-not [string]::IsNullOrWhiteSpace($UserName)) {
        Write-Info "Checking password expiry for local user: $UserName..."
    } else {
        Write-Info "Checking password expiry for all local users..."
    }
    
    Write-Section "Action Execution"

    # ---------------------------------------------------------
    # Data Collection
    # ---------------------------------------------------------
    #region Data Collection
    $users = @()
    if (-not [string]::IsNullOrWhiteSpace($UserName)) {
        try {
            $userObj = Get-LocalUser -Name $UserName -ErrorAction Stop
        } catch {
            if ($_.CategoryInfo.Category -eq 'ObjectNotFound') {
                throw "Local user '$UserName' was not found on the system."
            }
            throw
        }
        $users += $userObj
    } else {
        $users = Get-LocalUser -ErrorAction Stop
        if (-not $users) {
            Write-Info "No local users found."
        }
    }

    $results = @(
        foreach ($user in $users) {
            $CollectedAt = Get-ToolkitTimestamp
            $escapedName = $user.Name.Replace("'", "''")
            
            # Supplement with WMI to definitively check the 'PasswordExpires' flag (which means "Does it expire?")
            $cimUser = $null
            try {
                $cimUser = Get-CimInstance -ClassName Win32_UserAccount -Filter "Name='$escapedName' and LocalAccount=True" -ErrorAction Stop | Select-Object -First 1
            } catch {
                Write-WarningMessage "Failed to retrieve WMI/CIM expiration information for user '$($user.Name)'."
            }

            $passwordLastSet = $user.PasswordLastSet
            
            $passwordNeverExpires = $null
            if ($cimUser -and $null -ne $cimUser.PasswordExpires) {
                # In WMI Win32_UserAccount, PasswordExpires=$false means it never expires.
                $passwordNeverExpires = -not $cimUser.PasswordExpires
            }

            $expirationDate = $null
            if ($passwordNeverExpires -eq $false) {
                if ($null -ne $user.PasswordExpires) {
                    $expirationDate = $user.PasswordExpires
                } elseif ($null -ne $passwordLastSet) {
                    try {
                        $maxAgeSeconds = [int64]([ADSI]"WinNT://localhost").InvokeGet("MaxPasswordAge")
                        if ($maxAgeSeconds -gt 0 -and $maxAgeSeconds -lt 4294967295) {
                            $expirationDate = $passwordLastSet.AddSeconds($maxAgeSeconds)
                        }
                    } catch {
                        # Leave $expirationDate as $null if policy cannot be reliably determined
                    }
                }
            }

            $now = Get-Date
            $passwordExpired = $null
            $status = "Unknown"
            
            if ($passwordNeverExpires -eq $true) {
                $status = "NeverExpires"
                $passwordExpired = $false
            }
            elseif ($null -ne $expirationDate) {
                if ($expirationDate -lt $now) {
                    $status = "Expired"
                    $passwordExpired = $true
                }
                elseif (($expirationDate - $now).TotalDays -le 14) {
                    $status = "ExpiringSoon"
                    $passwordExpired = $false
                }
                else {
                    $status = "Valid"
                    $passwordExpired = $false
                }
            }
            
            [PSCustomObject]@{
                UserName             = $user.Name
                PasswordLastSet      = if ($null -ne $passwordLastSet) { $passwordLastSet.ToString("yyyy-MM-dd HH:mm:ss") } else { "Unknown" }
                PasswordExpires      = if ($null -ne $expirationDate) { $expirationDate.ToString("yyyy-MM-dd HH:mm:ss") } else { "Unknown" }
                PasswordNeverExpires = if ($null -ne $passwordNeverExpires) { $passwordNeverExpires } else { "Unknown" }
                PasswordExpired      = if ($null -ne $passwordExpired) { $passwordExpired } else { "Unknown" }
                Status               = $status
                CollectedAt          = $CollectedAt
            }
        }
    )
    #endregion

    Write-Success "Processed password expiry for $($results.Count) user(s)."

    # ---------------------------------------------------------
    # Display System Report
    # ---------------------------------------------------------
    #region Display System Report
    foreach ($res in $results) {
        Show-SystemReport `
            -Title "PASSWORD EXPIRY: $($res.UserName)" `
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
