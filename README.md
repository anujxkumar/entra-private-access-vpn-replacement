# Replace an SSL VPN with Microsoft Entra Private Access (Global Secure Access)

> **Use this when:** remote users only need the SSL VPN to reach on-prem file shares (and some line-of-business servers), and you want to retire the VPN in favour of Microsoft Entra Private Access with the Global Secure Access client.
> **Platforms:** Microsoft Entra ID (P1 + Private Access licence), Global Secure Access, Private Network Connector on Windows Server, Intune, Windows 10/11 (Entra joined or hybrid joined), Active Directory · **Effort:** 2–4 days + pilot · **Risk:** Medium (name resolution and Group Policy over the tunnel)

> [!NOTE]
> **In plain words:** Many staff only use the VPN to open shared drives. Entra Private Access replaces that: a small app on the laptop quietly connects them to just those shares after checking who they are. There's no "connect to VPN" button, and nothing on the office network is exposed to the internet.
>
> **Who it helps:** Organisations that want to retire an old SSL VPN.  
> **What you end up with:** Remote staff open the same file paths as they do in the office, and the VPN is switched off.  
> **Real-world size:** 2–4 days plus a pilot.

**At a glance**

```mermaid
flowchart LR
  U["Remote user<br/>Global Secure Access client"] --> E["Entra ID<br/>Conditional Access"]
  E --> GSA["Microsoft SSE edge"]
  GSA --> C["Private network<br/>connector on-prem"]
  C --> FS["File shares and<br/>LOB apps"]
  VPN["Old SSL VPN"] -. "retired" .-> FS
```

## Contents
- [Repository contents](#repository-contents)
- [1. Overview & scope](#1-overview--scope)
- [2. Review / discovery](#2-review--discovery)
- [3. Planning](#3-planning)
- [4. Deployment / configuration](#4-deployment--configuration)
- [5. Validation & testing](#5-validation--testing)
- [6. Rollback](#6-rollback)
- [7. Findings & exceptions](#7-findings--exceptions)
- [8. Lessons learned](#8-lessons-learned)
- [9. Close-out](#9-close-out)
- [References](#references)

## Repository contents
| Path | What it is | Used in |
|---|---|---|
| [`scripts/Map-NetworkDrives.ps1`](scripts/Map-NetworkDrives.ps1) | Maps drives by FQDN for the signed-in user and writes a detection file (Intune Win32 app) | [Phase 5](#phase-5--drive-mappings) |
| [`scripts/Test-PrivateAccess.ps1`](scripts/Test-PrivateAccess.ps1) | Client-side check: GSA client service, NRPT rules for private DNS, name resolution, ports, DC locator, Kerberos tickets | [5. Validation](#5-validation--testing), [7. Findings](#7-findings--exceptions) |
| [`docs/application-segments.md`](docs/application-segments.md) | Segment design: file servers, domain controllers (Kerberos / Group Policy), line-of-business servers | [Phase 3](#phase-3--quick-access-segments-and-private-dns) |
| [`docs/intune-win32-packaging.md`](docs/intune-win32-packaging.md) | Packaging the drive-map script as a Win32 app (install command, detection rule) | [Phase 5](#phase-5--drive-mappings) |

---

## 1. Overview & scope
~~~text
Remote PC ── GSA client ──► Microsoft edge ──► Private Network Connector (on-prem server, outbound 443 only) ──► file servers / DCs
~~~
| In scope | Out of scope |
|---|---|
| Private Network Connector(s), Quick Access (or per-app) segments, Private DNS, GSA client via Intune, drive mappings, Conditional Access on the Private Access app, VPN decommission | Internet Access / Microsoft traffic profiles, replacing site-to-site VPNs, device migration |

**End state:** remote users open `\\fileserver.corp.example.com\share` (and short names, via Private DNS) with no VPN; on the office LAN the same names work directly.

---

## 2. Review / discovery
| Item | How |
|---|---|
| What the VPN users actually reach | SSL VPN access rules / address objects; firewall logs for the VPN pool |
| How drives are mapped today (GPO, logon script, manual) and **whether paths use short names or FQDNs** | GPMC → Drive Maps preferences; logon scripts |
| Device join state (GSA client needs Entra joined or hybrid joined Windows) | Entra admin center → Devices → Join type |
| Licences | Entra ID P1 + Private Access licence for every user |
| Server for the connector (Windows Server 2016+, line of sight to file servers and DCs, outbound 443) | Pick one; plan a second for redundancy |
| Internal DNS suffix(es) / AD forest name | `Get-ADDomain` → DNSRoot |

**Questions for the client**
1. Do remote users rely on **Group Policy** or password changes while remote, or only on file access?
2. Can drive-mapping GPOs be changed to FQDNs, or must short names keep working?
3. Who signs off VPN decommission, and how long should it stay as a fallback?

---

## 3. Planning
| Decision | Recommendation |
|---|---|
| App model | Start with **Quick Access** (VPN-like ranges/FQDNs), then split sensitive servers into per-app enterprise apps |
| Segments | FQDN-based where possible; file servers TCP 445; DCs on the Kerberos/AD port list (see [`docs/application-segments.md`](docs/application-segments.md)) |
| Name resolution | **Private DNS** on Quick Access with the AD DNS suffix, so short names and FQDNs resolve through the connector |
| Drive mappings | FQDN paths; delivered by Intune (Win32 script) for Entra-joined devices, GPO for hybrid devices |
| On the office LAN | **Intelligent Local Access** (private network detection) so office traffic bypasses the tunnel |
| Conditional Access | Assign CA to the Private Access app(s); avoid sign-in frequency on Quick Access because Private DNS queries also use it |
| Pilot | IT + 3–5 remote users for a week, VPN still available |

---

## 4. Deployment / configuration

### Phase 1 — Connector
1. Entra admin center → **Global Secure Access → Connect → Connectors and sensors → Private Network Connectors** → download.
2. Install on the chosen server, sign in with an admin account; status must show **Active**.
3. Put the connector in a connector group (e.g. `HQ`). Add a second server to the same group for redundancy.

### Phase 2 — Traffic forwarding and client
1. **Global Secure Access → Connect → Traffic forwarding** → enable the **Private Access profile**; assign the pilot group.
2. Deploy the **Global Secure Access client** to pilot devices with Intune (Win32 app or the client's MSI with silent install).
3. Confirm on a pilot PC: tray icon → *Connected*.

### Phase 3 — Quick Access segments and Private DNS
1. **Global Secure Access → Applications → Quick access** → name, connector group → **Save**.
2. **Add Quick Access application segment** for each file server FQDN (TCP 445) and other servers users need. Segment design and the domain-controller port list: [`docs/application-segments.md`](docs/application-segments.md).
3. **Private DNS** tab → **Enable Private DNS** → **Add DNS suffix** → the AD DNS suffix (e.g. `corp.example.com`) → Save.
4. **Users and groups** → assign the pilot group directly (nested groups aren't supported).

### Phase 4 — Domain controllers (Kerberos SSO, Group Policy, password change)
Only needed if remote users authenticate to on-prem resources with Kerberos or need GPO/password change while remote.
1. Create an enterprise app (or Quick Access segments) for the DCs in the connector's AD site, by **specific FQDN or IP** (no wildcards), with the DC port list.
2. Assign all synced users who use Private Access.
3. Test with `nltest /dsgetdc:corp.example.com /force` and `klist` from a remote pilot PC.

### Phase 5 — Drive mappings
- **Hybrid joined devices:** change Group Policy Drive Maps to FQDN paths (`\\fs01.corp.example.com\data`).
- **Entra joined devices (no GPO):** package [`scripts/Map-NetworkDrives.ps1`](scripts/Map-NetworkDrives.ps1) as a Win32 app that runs in the **user** context:
  ```powershell
  powershell.exe -ExecutionPolicy Bypass -File .\Map-NetworkDrives.ps1 -Drive 'S=\\fs01.corp.example.com\data\shared','P=\\fs01.corp.example.com\projects'
  ```
  Detection rule and packaging steps: [`docs/intune-win32-packaging.md`](docs/intune-win32-packaging.md).

### Phase 6 — Office LAN behaviour (Intelligent Local Access)
1. **Global Secure Access → Connect → Private networks → Add Private network**: internal DNS server IP, an internal FQDN, and the IP it must resolve to on the LAN.
2. Link the Quick Access app (and DC app) as target resources.
3. On a LAN PC: GSA client → **Connections** shows *Connected to a private network*; Advanced diagnostics → Traffic shows **Action = Local** for the file server.

### Phase 7 — Conditional Access and VPN decommission
1. CA policy targeting the Private Access app(s): require MFA and/or compliant device for the pilot, then all users.
2. After the pilot period with no VPN use, disable SSL VPN access for the migrated users, then remove the SSL VPN configuration and its firewall rules.

---

## 5. Validation & testing
Run on a remote pilot PC (home network, no VPN):
```powershell
.\scripts\Test-PrivateAccess.ps1 -Fqdn 'fs01.corp.example.com' -ShortName 'fs01' -Domain 'corp.example.com' -Ports 445
```

| Test | Expected |
|---|---|
| `\\fs01.corp.example.com\data` | Opens; GSA Advanced diagnostics → Traffic shows the flow as **Tunnel** |
| `\\fs01\data` (short name) | Opens (Private DNS suffix appended) |
| Mapped drives after sign-in | Present |
| `nltest /dsgetdc:<domain>` (if DCs published) | Returns a DC |
| Same PC on the office LAN | Opens; traffic **Local** (ILA) |
| CA | Sign-in log shows the policy applied to the Private Access app |

---

## 6. Rollback
- Pilot: users still have the SSL VPN; remove them from the Private Access assignment.
- After decommission: re-enable the SSL VPN configuration (keep an export of it for the agreed period).
- Disabling the Private Access traffic forwarding profile stops all tunnelled private traffic immediately.

---

## 7. Findings & exceptions
| # | Finding | Impact | Action |
|---|---|---|---|
| F1 | Drives mapped with **short names** (`\\server\share`) failed over Private Access, FQDN paths worked | Existing GPO/scripts mapped nothing remotely | Enabled **Private DNS** with the AD suffix on Quick Access; moved mappings to FQDNs |
| F2 | Pushing a DNS suffix search list to clients was considered as a workaround | Works, but changes resolution for every app and adds ambiguity if names exist in two namespaces | Not used once Private DNS was enabled |
| F3 | Group Policy over the tunnel initially failed (GroupPolicy 1055/1030, DNS Client 1014) | Remote hybrid devices didn't refresh policy | Published DCs with the AD port list, then policy processed successfully after the client refreshed its configuration |
| F4 | On the office LAN with the client connected, DC traffic could still go through the tunnel | Hair-pinning, slower GPO | Configured **Intelligent Local Access** (earlier interface-metric tweaks are not a supported fix) |
| F5 | The share opened by its FQDN path, but the drive pushed from Intune didn't show up | Drive mappings are per user; a script running as SYSTEM maps nothing the user can see | Package the mapping as a Win32 app with **Install behavior = User** and a per-user detection file |

**Note:** the Global Secure Access client needs Entra joined or hybrid joined Windows devices; plan how to handle any other devices before the VPN is switched off.

---

## 8. Lessons learned
1. Inventory how drives are mapped **before** you start. Short names are the most common blocker.
2. Enable Private DNS on day one; it removes most name-resolution tickets.
3. Decide early whether remote users need GPO and password change. If yes, publish the DCs properly; if no, keep the scope to file servers.
4. Pilot from real home networks, not from the office.

## 9. Close-out
- [ ] Connector servers, connector group and segments documented
- [ ] Private DNS suffixes and Private network (ILA) definition recorded
- [ ] CA policies on Private Access apps documented
- [ ] SSL VPN disabled, config export archived, firewall rules removed
- [ ] User guide sent: "no VPN needed, use the same drive letters"

## Symptoms and error messages this guide helps with

If you searched for one of these, you're in the right place:

- **Replace an SSL VPN with Microsoft Entra Private Access**: Global Secure Access design.
- **Global Secure Access client connected but file shares or mapped drives don't work**: Private DNS, connector reachability and Kerberos to domain controllers.
- **Which domain controller ports does Private Access need?**: Ports for Kerberos, LDAP, DNS and SMB.
- **Quick Access vs per-app access in Entra Private Access**: When to use each.
- **Map network drives with Intune for Private Access users**: Drive mapping section.

## References
**Microsoft Learn: Global Secure Access**
- [Tutorial: VPN replacement with Quick Access](https://learn.microsoft.com/entra/global-secure-access/tutorial-private-access-vpn-replacement) · [Configure Quick Access](https://learn.microsoft.com/entra/global-secure-access/how-to-configure-quick-access)
- [Private DNS for Private Access](https://learn.microsoft.com/entra/global-secure-access/concept-private-name-resolution)
- [Configure private network connectors](https://learn.microsoft.com/entra/global-secure-access/how-to-configure-connectors)
- [Global Secure Access clients](https://learn.microsoft.com/entra/global-secure-access/concept-clients)
- [Kerberos SSO with Private Access (DC ports)](https://learn.microsoft.com/entra/global-secure-access/how-to-configure-kerberos-sso)
- [Intelligent Local Access](https://learn.microsoft.com/entra/global-secure-access/enable-intelligent-local-access)
- [Per-app access segmentation](https://learn.microsoft.com/entra/global-secure-access/tutorial-private-access-app-segmentation)

**Microsoft Learn: Windows / Intune**
- [Service overview and network port requirements for Windows](https://learn.microsoft.com/troubleshoot/windows-server/networking/service-overview-and-network-port-requirements)
- [Win32 app management in Intune](https://learn.microsoft.com/intune/app-management/deployment/win32)
