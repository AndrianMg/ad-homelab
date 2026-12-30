<#
.SYNOPSIS
    Builds the LAB OU structure, department groups and users from a CSV.

.DESCRIPTION
    Creates OU=LAB with Users (IT, HR, Finance, Sales), Groups, Computers and
    Disabled; one global security group per department (GG_<Department>);
    and one user per CSV row, placed in their department OU and group with
    "change password at next logon" set. New computer accounts are
    redirected to OU=Computers.

    Safe to run more than once: anything that already exists is skipped.
    Passwords are typed at run time and never stored.

.EXAMPLE
    .\03-New-LabDirectory.ps1
.EXAMPLE
    .\03-New-LabDirectory.ps1 -CreateAdminAccount
    Also creates the separate admin account adm.andrei in Domain Admins.
#>
#Requires -RunAsAdministrator
#Requires -Modules ActiveDirectory
param(
    [string]$CsvPath   = (Join-Path $PSScriptRoot '..\data\users.csv'),
    [string]$Domain    = 'DC=lab,DC=internal',
    [string]$UpnSuffix = 'lab.internal',
    [string]$AdminSam  = 'adm.andrei',
    [switch]$CreateAdminAccount
)

$root = "OU=LAB,$Domain"
$departments = 'IT', 'HR', 'Finance', 'Sales'

function New-OUIfMissing([string]$Name, [string]$Path) {
    $found = Get-ADOrganizationalUnit -Filter "Name -eq '$Name'" -SearchBase $Path -SearchScope OneLevel
    if (-not $found) {
        New-ADOrganizationalUnit -Name $Name -Path $Path
        Write-Host "OU $Name created"
    }
}

# OU structure
New-OUIfMissing 'LAB' $Domain
'Users', 'Groups', 'Computers', 'Disabled' | ForEach-Object { New-OUIfMissing $_ $root }
$departments | ForEach-Object { New-OUIfMissing $_ "OU=Users,$root" }

# One global security group per department (the G in AGDLP)
foreach ($d in $departments) {
    $g = "GG_$d"
    if (-not (Get-ADGroup -Filter "Name -eq '$g'")) {
        New-ADGroup -Name $g -GroupScope Global -GroupCategory Security -Path "OU=Groups,$root"
        Write-Host "Group $g created"
    }
}

# Users from the CSV
$password = Read-Host -AsSecureString 'Starting password for new users (12+ characters, 3 of 4 character types)'

Import-Csv $CsvPath | ForEach-Object {
    $sam = ($_.FirstName.Substring(0, 1) + $_.LastName).ToLower()
    if (Get-ADUser -Filter "SamAccountName -eq '$sam'") {
        Write-Host "Skip $sam (exists)"
        return
    }

    New-ADUser -Name "$($_.FirstName) $($_.LastName)" `
        -GivenName $_.FirstName -Surname $_.LastName `
        -SamAccountName $sam -UserPrincipalName "$sam@$UpnSuffix" `
        -Department $_.Department -Title $_.Title `
        -Path "OU=$($_.Department),OU=Users,$root" `
        -AccountPassword $password -ChangePasswordAtLogon $true -Enabled $true

    Add-ADGroupMember -Identity "GG_$($_.Department)" -Members $sam
    Write-Host "User $sam created in $($_.Department)"
}

# New computer accounts land in OU=Computers instead of the default container
redircmp "OU=Computers,$root" | Out-Null

# Optional: separate admin account, so everyday accounts carry no admin rights
if ($CreateAdminAccount) {
    if (-not (Get-ADUser -Filter "SamAccountName -eq '$AdminSam'")) {
        New-ADUser -Name 'Andrei Admin' -SamAccountName $AdminSam -UserPrincipalName "$AdminSam@$UpnSuffix" `
            -Path "OU=IT,OU=Users,$root" -Enabled $true `
            -AccountPassword (Read-Host -AsSecureString "Password for $AdminSam")
        Add-ADGroupMember -Identity 'Domain Admins' -Members $AdminSam
        Write-Host "Admin account $AdminSam created and added to Domain Admins"
    }
}

# Summary
Get-ADUser -Filter * -SearchBase "OU=Users,$root" -Properties Department |
    Sort-Object Department, Name |
    Format-Table Name, SamAccountName, Department, Enabled
