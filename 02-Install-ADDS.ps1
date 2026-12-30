<#
.SYNOPSIS
    Promotes DC01 to the first domain controller of lab.internal, then
    finishes DNS setup and runs health checks.

.DESCRIPTION
    Run in two parts on DC01, in an elevated PowerShell session:
      1. .\02-Install-ADDS.ps1
         Installs AD DS and creates the forest. The server restarts itself.
      2. .\02-Install-ADDS.ps1 -PostPromotion
         After signing in as LAB\Administrator: adds DNS forwarders and a
         reverse lookup zone, then checks the domain is healthy.

    The DSRM (Directory Services Restore Mode) password is typed at run time
    and never stored.
#>
#Requires -RunAsAdministrator
param(
    [string]$DomainName  = 'lab.internal',
    [string]$NetbiosName = 'LAB',
    [string[]]$Forwarders = @('1.1.1.1', '8.8.8.8'),
    [string]$ReverseNetwork = '10.0.2.0/24',
    [switch]$PostPromotion
)

if (-not $PostPromotion) {
    if ($env:COMPUTERNAME -ne 'DC01') {
        Write-Warning "Computer name is $env:COMPUTERNAME. Rename it first: Rename-Computer -NewName DC01 -Restart"
        return
    }

    Install-WindowsFeature AD-Domain-Services -IncludeManagementTools

    Install-ADDSForest -DomainName $DomainName -DomainNetbiosName $NetbiosName -InstallDns `
        -SafeModeAdministratorPassword (Read-Host -AsSecureString 'DSRM password') -Force
    # The server restarts automatically. Sign in as LAB\Administrator and run with -PostPromotion.
    return
}

# --- Part 2: after promotion ---

# Forward internet names to public resolvers (skips any already present)
$existing = @((Get-DnsServerForwarder).IPAddress | ForEach-Object { $_.IPAddressToString })
foreach ($fwd in $Forwarders) {
    if ($existing -notcontains $fwd) { Add-DnsServerForwarder -IPAddress $fwd }
}

# Reverse lookup zone, so nslookup can name the DNS server
if (-not (Get-DnsServerZone | Where-Object { $_.IsReverseLookupZone -and $_.ZoneName -like '2.0.10.*' })) {
    Add-DnsServerPrimaryZone -NetworkId $ReverseNetwork -ReplicationScope Domain
}
ipconfig /registerdns | Out-Null

# Health checks
Get-ADDomain | Select-Object DNSRoot, NetBIOSName, DomainMode
Get-ADDomainController | Select-Object HostName, IPv4Address, IsGlobalCatalog
Resolve-DnsName "_ldap._tcp.dc._msdcs.$DomainName" -Type SRV
Get-SmbShare -Name SYSVOL, NETLOGON
Resolve-DnsName microsoft.com | Select-Object -First 1 Name, IPAddress

Write-Host "`ndcdiag /q prints only errors. DFSR or System log errors in the first 24 hours after promotion are normal."
dcdiag /q
