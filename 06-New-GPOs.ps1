<#
.SYNOPSIS
    Creates and links the Sales restrictions and computer baseline GPOs.

.DESCRIPTION
    LAB-Sales-Restrictions (Sales OU, user setting):
        Blocks Control Panel and Settings.
    LAB-Computers-Baseline (Computers OU, computer setting):
        Shows a logon banner before sign-in.

    Two more policies in the lab were configured in Group Policy Management
    (gpmc.msc), because they are not scriptable with the GroupPolicy module:
      - Default Domain Policy: account lockout threshold 5, lockout duration
        and reset counter 15 minutes, minimum password length 12
        (Computer Configuration > Policies > Windows Settings >
        Security Settings > Account Policies)
      - LAB-Finance-DriveMap, linked to the Finance OU: drive F: mapped to
        \\DC01\Finance (User Configuration > Preferences > Windows Settings >
        Drive Maps)

    Safe to run more than once. Test on CLIENT01 with gpupdate /force and
    gpresult /r; the banner appears after a restart.
#>
#Requires -RunAsAdministrator
#Requires -Modules GroupPolicy
param(
    [string]$Root = 'OU=LAB,DC=lab,DC=internal'
)

function Get-LinkedGpo([string]$Name, [string]$Target) {
    $gpo = Get-GPO -Name $Name -ErrorAction SilentlyContinue
    if (-not $gpo) {
        $gpo = New-GPO -Name $Name
        Write-Host "GPO $Name created"
    }
    $linked = (Get-GPInheritance -Target $Target).GpoLinks | Where-Object DisplayName -eq $Name
    if (-not $linked) {
        New-GPLink -Name $Name -Target $Target | Out-Null
        Write-Host "GPO $Name linked to $Target"
    }
    $gpo
}

# Sales: block Control Panel and PC settings
Get-LinkedGpo -Name 'LAB-Sales-Restrictions' -Target "OU=Sales,OU=Users,$Root" | Out-Null
Set-GPRegistryValue -Name 'LAB-Sales-Restrictions' `
    -Key 'HKCU\Software\Microsoft\Windows\CurrentVersion\Policies\Explorer' `
    -ValueName NoControlPanel -Type DWord -Value 1 | Out-Null

# Computers: logon banner
Get-LinkedGpo -Name 'LAB-Computers-Baseline' -Target "OU=Computers,$Root" | Out-Null
$systemKey = 'HKLM\Software\Microsoft\Windows\CurrentVersion\Policies\System'
Set-GPRegistryValue -Name 'LAB-Computers-Baseline' -Key $systemKey `
    -ValueName legalnoticecaption -Type String -Value 'LAB.INTERNAL' | Out-Null
Set-GPRegistryValue -Name 'LAB-Computers-Baseline' -Key $systemKey `
    -ValueName legalnoticetext -Type String -Value 'Authorised users only. Activity is logged.' | Out-Null

# Verify: GPOs linked under the LAB OUs
"OU=Sales,OU=Users,$Root", "OU=Finance,OU=Users,$Root", "OU=Computers,$Root" | ForEach-Object {
    [pscustomobject]@{
        Target = $_
        Links  = ((Get-GPInheritance -Target $_).GpoLinks.DisplayName -join ', ')
    }
} | Format-Table -AutoSize
