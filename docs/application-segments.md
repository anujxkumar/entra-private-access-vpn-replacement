# Application segment design

Start broad in **Quick Access** to replace the VPN, then move sensitive servers into their own enterprise apps with their own user assignments and Conditional Access.

## File servers
| Destination | Ports | Protocol | Notes |
|---|---|---|---|
| `fs01.corp.example.com` (FQDN) | 445 | TCP | SMB. Add each file server; avoid wide wildcards in production |
| `dfs.corp.example.com` namespace servers (if DFS-N) | 445 | TCP | Add the namespace servers **and** every folder target server |

## Domain controllers (only if remote users need Kerberos SSO, Group Policy or password change)
Publish the DCs in the connector's AD site by **specific FQDN or IP**, no wildcards.

| Port | Protocol | Purpose |
|---|---|---|
| 88 | TCP/UDP | Kerberos |
| 123 | UDP | NTP |
| 135 | TCP/UDP | RPC endpoint mapper |
| 389 | TCP/UDP | LDAP / DC locator |
| 445 | TCP/UDP | SMB (SYSVOL, NETLOGON, Group Policy) |
| 464 | TCP/UDP | Kerberos password change |
| 636 | TCP | LDAPS |
| 3268, 3269 | TCP | Global Catalog |
| 49152–65535 | TCP/UDP | RPC dynamic ports |

DNS (53) is **not** published as a segment: Private DNS forwards queries for your suffixes through the connector.

## Line-of-business servers
One segment per server and port (e.g. `app01.corp.example.com` TCP 1433 for SQL, TCP 443 for an internal web app). Group them into an enterprise app per application so you can assign only the users who need them.

## Private DNS
Quick Access → Private DNS → Enable → add the AD forest DNS name (and any other internal suffixes). Keep Private DNS on Quick Access even after you segment apps.

## References
- [Kerberos SSO with Private Access](https://learn.microsoft.com/entra/global-secure-access/how-to-configure-kerberos-sso)
- [Private DNS](https://learn.microsoft.com/entra/global-secure-access/concept-private-name-resolution)
- [Segmentation strategies](https://learn.microsoft.com/entra/global-secure-access/how-to-private-access-segmentation-strategies)
