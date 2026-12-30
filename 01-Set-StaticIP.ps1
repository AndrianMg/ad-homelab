<#
.SYNOPSIS
    Gives DC01 a static IPv4 address on the ADLab NAT Network.

.DESCRIPTION
    Run on DC01 in an elevated PowerShell session, after renaming the server
    to DC01 and before installing AD DS. DNS points at 127.0.0.1 because DC01
    becomes its own DNS server when it is promoted.

.EXAMPLE
    .\01-Set-StaticIP.ps1
#>
#Requires -RunAsAdministrator
param(
    [string]$InterfaceAlias = 'Ethernet',
    [string]$IPAddress      = '10.0.2.10',
    [int]   $PrefixLength   = 24,
    [string]$Gateway        = '10.0.2.1'
)

# Switch off DHCP and clear any address and default route it assigned
Set-NetIPInterface -InterfaceAlias $InterfaceAlias -Dhcp Disabled
Get-NetIPAddress -InterfaceAlias $InterfaceAlias -AddressFamily IPv4 -ErrorAction SilentlyContinue |
    Remove-NetIPAddress -Confirm:$false
Get-NetRoute -InterfaceAlias $InterfaceAlias -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue |
    Remove-NetRoute -Confirm:$false

# Static address, gateway and DNS
New-NetIPAddress -InterfaceAlias $InterfaceAlias -IPAddress $IPAddress `
    -PrefixLength $PrefixLength -DefaultGateway $Gateway | Out-Null
Set-DnsClientServerAddress -InterfaceAlias $InterfaceAlias -ServerAddresses 127.0.0.1

# Verify
Get-NetIPConfiguration -InterfaceAlias $InterfaceAlias
Test-NetConnection -ComputerName $Gateway | Select-Object RemoteAddress, PingSucceeded
