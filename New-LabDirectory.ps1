#Requires -Modules ActiveDirectory
param(
    [string]$CsvPath = "C:\Lab\users.csv",
    [string]$Domain  = "DC=lab,DC=internal"
)

$root = "OU=LAB,$Domain"
$departments = "IT", "HR", "Finance", "Sales"

function New-OUIfMissing([string]$Name, [string]$Path) {
    $found = Get-ADOrganizationalUnit -Filter "Name -eq '$Name'" -SearchBase $Path -SearchScope OneLevel
    if (-not $found) { New-ADOrganizationalUnit -Name $Name -Path $Path; Write-Host "OU $Name created" }
}

# OU structure
New-OUIfMissing "LAB" $Domain
"Users", "Groups", "Computers", "Disabled" | ForEach-Object { New-OUIfMissing $_ $root }
$departments | ForEach-Object { New-OUIfMissing $_ "OU=Users,$root" }

# One global security group per department (the G in AGDLP)
foreach ($d in $departments) {
    $g = "GG_$d"
    if (-not (Get-ADGroup -Filter "Name -eq '$g'")) {
        New-ADGroup -Name $g -GroupScope Global -GroupCategory Security -Path "OU=Groups,$root"
        Write-Host "Group $g created"
    }
}

# Users from the CSV; the password is typed, never stored in the script
$password = Read-Host -AsSecureString "Starting password for new users"

Import-Csv $CsvPath | ForEach-Object {
    $sam = ($_.FirstName.Substring(0,1) + $_.LastName).ToLower()
    if (Get-ADUser -Filter "SamAccountName -eq '$sam'") { Write-Host "Skip $sam (exists)"; return }

    New-ADUser -Name "$($_.FirstName) $($_.LastName)" `
        -GivenName $_.FirstName -Surname $_.LastName `
        -SamAccountName $sam -UserPrincipalName "$sam@lab.internal" `
        -Department $_.Department -Title $_.Title `
        -Path "OU=$($_.Department),OU=Users,$root" `
        -AccountPassword $password -ChangePasswordAtLogon $true -Enabled $true

    Add-ADGroupMember -Identity "GG_$($_.Department)" -Members $sam
    Write-Host "User $sam created in $($_.Department)"
}