<#
.SYNOPSIS
Safely creates a Windows local user account.

.DESCRIPTION
Creates a local Windows user account, configures standard attributes, 
and assigns it to a requested local group. Requires Administrator privileges.

.PARAMETER UserName
Required local username to create.

.PARAMETER Password
Required secure string password for the new user.

.PARAMETER FullName
Optional full name for the user account.

.PARAMETER Description
Optional account description.

.PARAMETER Group
Optional local group name. Defaults to "Users".

.PARAMETER PasswordNeverExpires
Switch to configure the password to never expire.

.PARAMETER UserMayNotChangePassword
Switch to prevent the user from changing their password.

.PARAMETER Disabled
Switch to create the account in a disabled state.

.PARAMETER ExportPath
Optional report export path.

.PARAMETER Format
Supported values: JSON, CSV. Default is JSON.

.EXAMPLE
$secPassword = ConvertTo-SecureString "P@ssw0rd123" -AsPlainText -Force
.\New-LocalUser.ps1 -UserName "TestUser" -Password $secPassword -FullName "Test User" -Group "Administrators"
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)]
    [ValidateNotNullOrEmpty()]
    [string]$UserName,

    [Parameter(Mandatory=$true)]
    [System.Security.SecureString]$Password,

    [Parameter()]
    [string]$FullName,

    [Parameter()]
    [string]$Description,

    [Parameter()]
    [ValidateNotNullOrEmpty()]
    [string]$Group = "Users",

    [Parameter()]
    [switch]$PasswordNeverExpires,

    [Parameter()]
    [switch]$UserMayNotChangePassword,

    [Parameter()]
    [switch]$Disabled,

    [Parameter()]
    [string]$ExportPath,

    [Parameter()]
    [ValidateSet('JSON', 'CSV')]
    [string]$Format = 'JSON'
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# Import common module
$CommonModule = Join-Path $PSScriptRoot "..\common\Common.psm1"
Import-Module $CommonModule -Force

try {
    Show-Banner -ScriptName $MyInvocation.MyCommand.Name

    Write-Info "Starting Local User creation..."

    if (-not (Test-Administrator)) {
        throw "Administrator privileges are required to create local users."
    }

    Write-Section "Validation"
    
    # Check if user already exists
    $existingUser = $null
    try {
        $existingUser = Get-LocalUser -Name $UserName -ErrorAction Stop
    } catch [Microsoft.PowerShell.Commands.UserNotFoundException] {
        # Genuinely does not exist
    } catch {
        throw
    }

    if ($null -ne $existingUser) {
        Write-WarningMessage "User '$UserName' already exists. Aborting creation to ensure existing accounts are not modified."
        
        $resultInfo = [PSCustomObject]@{
            CollectedAt              = Get-ToolkitTimestamp
            Status                   = "AlreadyExists"
            UserName                 = $UserName
            FullName                 = if (-not [string]::IsNullOrWhiteSpace($FullName)) { $FullName } else { $null }
            Description              = if (-not [string]::IsNullOrWhiteSpace($Description)) { $Description } else { $null }
            Group                    = $Group
            PasswordNeverExpires     = $PasswordNeverExpires
            UserMayNotChangePassword = $UserMayNotChangePassword
            Disabled                 = $Disabled
            Created                  = $false
            GroupAssignment          = "Skipped"
        }

        Show-SystemReport -InputObject $resultInfo
        exit 0
    }

    # Check if group exists
    $existingGroup = $null
    try {
        $existingGroup = Get-LocalGroup -Name $Group -ErrorAction Stop
    } catch [Microsoft.PowerShell.Commands.GroupNotFoundException] {
        # Genuinely does not exist
    } catch {
        throw
    }

    if ($null -eq $existingGroup) {
        throw "The specified local group '$Group' does not exist."
    }

    Write-Success "Validation passed."

    Write-Section "Account Creation"
    
    $status = "Failed"
    $created = $false
    $groupAssignment = "Pending"

    $newUserArgs = @{
        Name                     = $UserName
        Password                 = $Password
        ErrorAction              = 'Stop'
    }

    if (-not [string]::IsNullOrWhiteSpace($FullName)) {
        $newUserArgs.FullName = $FullName
    }
    if (-not [string]::IsNullOrWhiteSpace($Description)) {
        $newUserArgs.Description = $Description
    }
    if ($PasswordNeverExpires) {
        $newUserArgs.PasswordNeverExpires = $true
    }
    if ($UserMayNotChangePassword) {
        $newUserArgs.UserMayNotChangePassword = $true
    }
    if ($Disabled) {
        $newUserArgs.Disabled = $true
    }

    try {
        $null = New-LocalUser @newUserArgs
        $created = $true
        $status = "Partial"
        Write-Success "User '$UserName' created successfully."
    } catch {
        throw "Failed to create user '$UserName': $($_.Exception.Message)"
    }

    Write-Section "Group Assignment"

    try {
        Add-LocalGroupMember -Group $Group -Member $UserName -ErrorAction Stop
        $groupAssignment = "Success"
        $status = "Success"
        Write-Success "User '$UserName' added to group '$Group'."
    } catch {
        $groupAssignment = "Failed"
        $status = "Partial"
        Write-ErrorMessage "Failed to add user '$UserName' to group '$Group': $($_.Exception.Message)"
    }

    Write-Section "Creation Summary"

    $resultInfo = [PSCustomObject]@{
        CollectedAt              = Get-ToolkitTimestamp
        Status                   = $status
        UserName                 = $UserName
        FullName                 = if (-not [string]::IsNullOrWhiteSpace($FullName)) { $FullName } else { $null }
        Description              = if (-not [string]::IsNullOrWhiteSpace($Description)) { $Description } else { $null }
        Group                    = $Group
        PasswordNeverExpires     = $PasswordNeverExpires
        UserMayNotChangePassword = $UserMayNotChangePassword
        Disabled                 = $Disabled
        Created                  = $created
        GroupAssignment          = $groupAssignment
    }

    Show-SystemReport -InputObject $resultInfo

    if (-not [string]::IsNullOrWhiteSpace($ExportPath)) {
        Write-Section "Export Report"
        Export-ToolkitReport -InputObject $resultInfo -OutputPath $ExportPath -Format $Format | Out-Null
        Write-Info "Report exported successfully: $ExportPath"
    }

} catch {
    Write-ErrorMessage ("[{0}] {1}" -f $_.Exception.GetType().Name, $_.Exception.Message)
    exit 1
}
