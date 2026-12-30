# Active Directory Home Lab

A small Windows Server 2025 domain built from scratch in VirtualBox to practise Active Directory administration: domain controller build, DNS and DHCP, PowerShell user provisioning, Group Policy, permission design, helpdesk tasks and security event auditing.

Everything here was built and tested by hand. All users are fictional, and no passwords are stored in this repo: every script asks for them at run time with `Read-Host -AsSecureString`.

## Skills demonstrated

- Promoting a domain controller and running AD-integrated DNS with forwarders and a reverse lookup zone
- Authorising a DHCP scope in AD and joining a Windows 11 client to the domain
- Building OUs, groups and users from a CSV with a PowerShell script that can safely be run again
- Group Policy: account lockout and password length, drive mapping, user restrictions and a logon banner
- Group-based access control with AGDLP, tested from both an allowed and a denied account
- Helpdesk tasks (password reset, unlock, leaver) traced to their Security event IDs
- Troubleshooting a real DHCP outage from symptoms to root cause using logs

## Lab design

```mermaid
flowchart TB
    Internet((Internet))
    subgraph Host["Ubuntu laptop - VirtualBox 7.2"]
        subgraph ADLab["NAT Network ADLab - 10.0.2.0/24 - VirtualBox DHCP off"]
            GW["NAT gateway<br/>10.0.2.1"]
            DC["DC01 - Windows Server 2025<br/>10.0.2.10 static<br/>AD DS, DNS, DHCP, file share"]
            CL["CLIENT01 - Windows 11 Enterprise<br/>10.0.2.100 by DHCP"]
        end
    end
    CL -- "DNS, Kerberos, LDAP, DHCP, SMB, GPO" --> DC
    DC --> GW
    CL --> GW
    GW --> Internet
```

| Item | Setting |
| --- | --- |
| Domain | `lab.internal` (NetBIOS `LAB`), functional level Windows Server 2025 |
| DC01 | Windows Server 2025 Standard (evaluation), 4 GB RAM, 2 vCPU, 60 GB disk, static `10.0.2.10` |
| CLIENT01 | Windows 11 Enterprise (evaluation), 4 GB RAM, 2 vCPU, 64 GB disk, DHCP |
| Network | VirtualBox NAT Network `ADLab`, so both VMs share one subnet and reach the internet through the NAT gateway |
| DHCP scope | `10.0.2.100` to `10.0.2.200`, 8-day lease, options 003 router, 006 DNS (`10.0.2.10`), 015 domain name |

**Why `lab.internal`:** `.internal` is reserved for private networks, so it can never clash with a public domain, and it avoids `.local`, which conflicts with mDNS.

## Repository layout

```
ad-homelab/
├── README.md
├── scripts/
│   ├── 01-Set-StaticIP.ps1
│   ├── 02-Install-ADDS.ps1
│   ├── 03-New-LabDirectory.ps1     OUs, groups and users from data/users.csv
│   ├── 04-Install-DHCP.ps1
│   ├── 05-New-FinanceShare.ps1     share + NTFS permissions (AGDLP)
│   ├── 06-New-GPOs.ps1             Sales restrictions + logon banner
│   └── 07-Access-Review.ps1        read-only checks, exports to CSV
├── data/
│   └── users.csv                   fictional users
├── evidence/
│   └── domain-admins-review.csv    written by 07-Access-Review.ps1
└── docs/
    └── screenshots/
```

## Running the scripts

Run each script on DC01 in an elevated PowerShell window (the title starts with "Administrator:"), in this order:

| Script | When | Notes |
| --- | --- | --- |
| `01-Set-StaticIP.ps1` | Fresh Windows Server install, renamed to DC01 | DC01's adapter must be on the ADLab NAT Network |
| `02-Install-ADDS.ps1` | After 01 | Server restarts; sign in as `LAB\Administrator` and run again with `-PostPromotion` |
| `03-New-LabDirectory.ps1` | After promotion | Add `-CreateAdminAccount` to create `adm.andrei` |
| `04-Install-DHCP.ps1` | After 03 | Switch off VirtualBox's DHCP on ADLab first |
| `05-New-FinanceShare.ps1` | After 03 | |
| `06-New-GPOs.ps1` | After 05 | The lockout/password policy and Finance drive map were set in GPMC; the script's header lists the exact settings |
| `07-Access-Review.ps1` | Any time | Read-only; writes CSV files to `evidence/` |

CLIENT01 is joined by hand on the client: `Add-Computer -DomainName lab.internal -NewName CLIENT01 -Credential LAB\adm.andrei -Restart`.

Every script except 01 and 02 checks before creating anything, so it can be run again safely. Files downloaded from GitHub are marked as coming from the internet, so unblock them once before running: `Get-ChildItem .\scripts | Unblock-File`.

## What was built

### 1. Domain controller

- Static IP, then `Install-WindowsFeature AD-Domain-Services` and `Install-ADDSForest` with integrated DNS
- DNS forwarders (`1.1.1.1`, `8.8.8.8`) and a reverse lookup zone for `10.0.2.0/24`
- Health checked with `Get-ADDomain`, `Get-ADDomainController`, an SRV lookup for `_ldap._tcp.dc._msdcs.lab.internal` and `dcdiag /q`; SYSVOL and NETLOGON confirmed shared

### 2. Directory structure (PowerShell)

`03-New-LabDirectory.ps1` reads `users.csv` and creates:

```
lab.internal
└── LAB
    ├── Users
    │   ├── IT
    │   ├── HR
    │   ├── Finance
    │   └── Sales
    ├── Groups      GG_IT, GG_HR, GG_Finance, GG_Sales, DL_Finance_Modify
    ├── Computers   new computers land here (redircmp)
    └── Disabled    leavers
```

- 8 users, each placed in their department OU and global group, with "change password at next logon" set
- The script checks before creating anything, so running it twice does no harm
- A separate admin account (`adm.andrei`, Domain Admins) for admin work, so everyday accounts have no admin rights and every admin action is traceable to a person

### 3. DHCP and the client

- DHCP role installed on DC01 and authorised in AD; VirtualBox's own DHCP switched off to avoid two DHCP servers on one network
- CLIENT01 joined with `Add-Computer -NewName CLIENT01 -DomainName lab.internal` and landed in `OU=Computers,OU=LAB` automatically

### 4. Group Policy

| GPO | Linked to | Effect | Verified |
| --- | --- | --- | --- |
| Default Domain Policy | `lab.internal` | Lockout after 5 bad passwords for 15 min; minimum password length 12 | 5 wrong passwords locked `ghughes`; resets shorter than 12 characters were rejected |
| LAB-Finance-DriveMap | Finance OU | Maps `F:` to `\\DC01\Finance` | `F:` appears for a Finance user |
| LAB-Sales-Restrictions | Sales OU | Blocks Control Panel and Settings | Sales user gets a "Restrictions" message |
| LAB-Computers-Baseline | Computers OU | Logon banner "Authorised users only. Activity is logged." | Banner shown before sign-in on CLIENT01 |

### 5. Finance share with AGDLP

**A**ccounts → **G**lobal group → **D**omain **L**ocal group → **P**ermission:

`efraser`, `fghani` → `GG_Finance` → `DL_Finance_Modify` → Modify on `C:\Shares\Finance`

- Inherited permissions removed; only Domain Admins, SYSTEM and `DL_Finance_Modify` have access
- Access changes through group membership, never by editing the folder's permissions
- Tested both ways: a Finance user can create files on `F:`, and a Sales user gets "Access denied" on `\\DC01\Finance`

### 6. Helpdesk and security drills

Auditing enabled for User Account Management, Security Group Management and Kerberos Authentication Service. Each task was then traced in DC01's Security log:

| Task | How | Evidence |
| --- | --- | --- |
| Password reset | `Set-ADAccountPassword -Reset`, then force change at next logon | Event **4724**: subject `adm.andrei`, target `efraser` |
| Lockout | 5 wrong passwords for `ghughes` on CLIENT01 | Event **4740**: locked out by `DC01$`, **Caller Computer Name: CLIENT01** |
| Unlock | `Search-ADAccount -LockedOut`, `Unlock-ADAccount` | `Search-ADAccount -LockedOut` returns nothing afterwards |
| Leaver | Disable, add description, remove from groups, move to `OU=Disabled` | Events **4725** (disabled) and **4729** (removed from `GG_Sales`), both by `adm.andrei` |
| Access review | Domain Admins members, disabled accounts, inactive accounts | Only `Administrator` and `adm.andrei` are Domain Admins; 4 users have never signed in (would be raised with their managers) |

## Troubleshooting log

### DHCP stopped serving addresses

**Symptom:** CLIENT01 had a `169.254.x.x` address, `ipconfig /renew` timed out, and a new domain user could not sign in ("domain isn't available").

**Narrowing it down:**

1. VirtualBox: both NICs attached to NAT Network `ADLab`, cable connected, network enabled
2. DC01: static IP correct, gateway reachable, `DHCPServer` service **Running**, `Get-DhcpServerv4Binding` **True**
3. CLIENT01 given a temporary static IP: gateway ping and `nslookup lab.internal` against DC01 both worked, so the network was fine and only DHCP was failing
4. The DHCP audit log (`C:\Windows\System32\dhcp\DhcpSrvLog-<day>.log`) showed the cause

**Root cause:** after several unclean restarts, the DHCP service started before AD was ready. It logged event **50** (Unreachable Domain) and **56** (Authorization failure, stopped servicing): the rogue-DHCP protection stopped it handing out leases while the service still showed as Running. After a normal boot it logged **55** (Authorized, servicing).

**Fix:** DHCP set to start after the core services, so AD is up before its authorisation check:

```powershell
sc.exe config DHCPServer start= delayed-auto
```

CLIENT01 was switched back to DHCP and received `10.0.2.100` again.

**Lesson:** a service showing Running is not the same as a service working. The log had the answer.

### Host disk filled up

The Ubuntu partition (98 GB) filled three times, and VirtualBox paused the VMs with `VERR_DISK_FULL`. Contributing causes were the installation ISOs, dynamically growing virtual disks and snapshots taken while VMs were running, which also save their memory. A deleted ISO still attached to a VM kept its space until the VM shut down.

**Fix:** moved both VMs to a larger data drive with VirtualBox **Machine → Move**, set it as the default machine folder, and switched to taking snapshots only while VMs are powered off.

### Smaller lessons

- Domain Admins still need an elevated session: changing services or network settings fails with "Access is denied" in a normal PowerShell window
- Password complexity blocks passwords that contain the account name or parts of the display name, including on admin resets

## What production would add

- A second domain controller for redundancy, and DHCP failover
- A separate member server for file shares instead of the DC
- Windows LAPS for unique local administrator passwords
- A tiered admin model and no rollback of DC snapshots
- Centralised logging so lockouts and admin actions raise alerts
- A domain name that is a subdomain of a registered public domain

## Next step

Hybrid identity: syncing `lab.internal` users to Microsoft Entra ID with Entra Cloud Sync, including UPN suffix planning for the non-routable domain.

## Screenshots

See [`docs/screenshots`](docs/screenshots): domain health checks, the OU tree, the DHCP lease, the domain join, `gpresult`, the mapped drive and denied access, the logon banner, and the Security events for each drill.

---

Built by Andrei Murug · [LinkedIn](https://www.linkedin.com/in/<your-profile>) · Windows Server and Windows 11 evaluation editions
