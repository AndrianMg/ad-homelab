<#
.SYNOPSIS
    Creates the Finance share with group-based (AGDLP) permissions.

.DESCRIPTION
    Accounts -> Global group -> Domain Local group -> Permission:
    Finance users are in GG_Finance, GG_Finance is a member of
    DL_Finance_Modify, and only DL_Finance_Modify is granted Modify on the
    folder. Access then changes through group membership, never by editing
    the folder's permissions.

    Inherited permissions are removed, so only Domain Admins, SYSTEM and
    DL_Finance_Modify can reach the folder. In production the share would
    sit on a member file server, not the DC. Safe to run more than once.
#>
#Requires -RunAsAdministrator
#Requires -Modules ActiveDirectory
param(
    [string]$Path      = 'C:\Shares\Finance',
    [string]$ShareName = 'Finance',
    [string]$GroupsOU  = 'OU=Groups,OU=LAB,DC=lab,DC=internal',
    [string]$Netbios   = 'LAB'
)

$dlGroup = 'DL_Finance_Modify'

if (-not (Test-Path $Path)) {
    New-Item -Path $Path -ItemType Directory | Out-Null
}

# Domain Local group that holds the permission, with the Global group inside it
if (-not (Get-ADGroup -Filter "Name -eq '$dlGroup'")) {
    New-ADGroup -Name $dlGroup -GroupScope DomainLocal -GroupCategory Security -Path $GroupsOU
}
Add-ADGroupMember -Identity $dlGroup -Members GG_Finance

# Share permissions
if (-not (Get-SmbShare -Name $ShareName -ErrorAction SilentlyContinue)) {
    New-SmbShare -Name $ShareName -Path $Path `
        -FullAccess "$Netbios\Domain Admins" -ChangeAccess "$Netbios\$dlGroup" | Out-Null
}

# NTFS permissions: remove inheritance, grant only what is needed
icacls $Path /inheritance:r /grant "$Netbios\Domain Admins:(OI)(CI)F" 'SYSTEM:(OI)(CI)F' "$Netbios\$($dlGroup):(OI)(CI)M"

# Verify
Get-SmbShare -Name $ShareName
Get-SmbShareAccess -Name $ShareName
icacls $Path
Get-ADGroupMember $dlGroup | Select-Object Name, objectClass
