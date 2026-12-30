<#
.SYNOPSIS
    Read-only access review: who has admin rights, which accounts are
    disabled, inactive or locked out. Exports the results to CSV.

.DESCRIPTION
    Changes nothing in AD. Writes one CSV per check to the evidence folder
    and prints a short summary. Inactive accounts include users who have
    never signed in (blank LastLogonDate); in a real review those would be
    raised with each user's manager.

.EXAMPLE
    .\07-Access-Review.ps1
.EXAMPLE
    .\07-Access-Review.ps1 -InactiveDays 30
#>
#Requires -Modules ActiveDirectory
param(
    [string]$OutputFolder = (Join-Path $PSScriptRoot '..\evidence'),
    [int]   $InactiveDays = 90
)

New-Item -ItemType Directory -Path $OutputFolder -Force | Out-Null

$admins   = Get-ADGroupMember 'Domain Admins' -Recursive |
            Select-Object Name, SamAccountName, objectClass
$disabled = Search-ADAccount -AccountDisabled -UsersOnly |
            Select-Object Name, SamAccountName, DistinguishedName
$inactive = Search-ADAccount -AccountInactive -TimeSpan (New-TimeSpan -Days $InactiveDays) -UsersOnly |
            Select-Object Name, SamAccountName, Enabled, LastLogonDate
$locked   = Search-ADAccount -LockedOut -UsersOnly |
            Select-Object Name, SamAccountName

$admins   | Export-Csv (Join-Path $OutputFolder 'domain-admins-review.csv') -NoTypeInformation
$disabled | Export-Csv (Join-Path $OutputFolder 'disabled-accounts.csv')    -NoTypeInformation
$inactive | Export-Csv (Join-Path $OutputFolder 'inactive-accounts.csv')    -NoTypeInformation
$locked   | Export-Csv (Join-Path $OutputFolder 'locked-out-accounts.csv')  -NoTypeInformation

Write-Host "`nDomain Admins ($(@($admins).Count))"
$admins | Format-Table -AutoSize
Write-Host "Disabled accounts ($(@($disabled).Count))"
$disabled | Format-Table Name, SamAccountName -AutoSize
Write-Host "Inactive for $InactiveDays+ days or never signed in ($(@($inactive).Count))"
$inactive | Format-Table -AutoSize
Write-Host "Locked out ($(@($locked).Count))"
$locked | Format-Table -AutoSize

Write-Host "CSV files written to $((Resolve-Path $OutputFolder).Path)"
