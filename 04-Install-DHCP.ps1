<#
.SYNOPSIS
    Installs DHCP on DC01, authorises it in AD and creates the client scope.

.DESCRIPTION
    Before running, switch off VirtualBox's own DHCP on the ADLab NAT Network
    so only one DHCP server answers.

    The service is set to delayed automatic start so AD is ready before the
    DHCP authorisation check (see "DHCP stopped serving addresses" in the
    README). Safe to run more than once.
#>
#Requires -RunAsAdministrator
param(
    [string]$ServerIP   = '10.0.2.10',
    [string]$ServerFqdn = 'dc01.lab.internal',
    [string]$ScopeId    = '10.0.2.0',
    [string]$StartRange = '10.0.2.100',
    [string]$EndRange   = '10.0.2.200',
    [string]$Gateway    = '10.0.2.1',
    [string]$DomainName = 'lab.internal'
)

Install-WindowsFeature DHCP -IncludeManagementTools
Add-DhcpServerSecurityGroup

# Authorise in AD (a DHCP server in a domain only serves once authorised)
if (-not (Get-DhcpServerInDC | Where-Object { $_.IPAddress.IPAddressToString -eq $ServerIP })) {
    Add-DhcpServerInDC -DnsName $ServerFqdn -IPAddress $ServerIP
}

# Scope and options: 003 router, 006 DNS server, 015 DNS domain name
if (-not (Get-DhcpServerv4Scope -ScopeId $ScopeId -ErrorAction SilentlyContinue)) {
    Add-DhcpServerv4Scope -Name 'LAB clients' -StartRange $StartRange -EndRange $EndRange `
        -SubnetMask 255.255.255.0 -LeaseDuration 8.00:00:00 -State Active
}
Set-DhcpServerv4OptionValue -ScopeId $ScopeId -Router $Gateway -DnsServer $ServerIP -DnsDomain $DomainName

# Start after AD is up, then restart to apply
sc.exe config DHCPServer start= delayed-auto | Out-Null
Restart-Service DHCPServer

# Clear Server Manager's "complete DHCP configuration" flag
Set-ItemProperty -Path 'HKLM:\SOFTWARE\Microsoft\ServerManager\Roles\12' -Name ConfigurationState -Value 2

# Verify
Get-DhcpServerInDC
Get-DhcpServerv4Binding
Get-DhcpServerv4Scope -ScopeId $ScopeId
Get-DhcpServerv4OptionValue -ScopeId $ScopeId | Format-Table OptionId, Name, Value
