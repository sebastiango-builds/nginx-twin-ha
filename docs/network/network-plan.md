# Network plan

Address, port and name plan for the lab, the checks that were run before
building the gateways, and the acceptance criteria with their results.

## Hosts

| Host | VM ID | Role | IP | vCPU | RAM | Disk |
|---|---|---|---|---|---|---|
| gw01 | 111 | Gateway: Nginx + Keepalived | 10.71.1.21 | 1 | 1 GB | 10 GB |
| gw02 | 112 | Gateway: Nginx + Keepalived | 10.71.1.22 | 1 | 1 GB | 10 GB |
| app01 | 113 | Backend: website + API | 10.71.1.31 | 2 | 2 GB | 20 GB |
| app02 | 114 | Backend: website + API | 10.71.1.32 | 2 | 2 GB | 20 GB |
| lab01-client | 115 | Test client | 10.71.1.42 | 1 | 2 GB | 15 GB |
| (VIP) | - | Floating service address, held by one gateway | 10.71.1.20 | - | - | - |

- Subnet `10.71.1.0/24`, default gateway `10.71.1.1`, static addresses from cloud-init.
- OS on all VMs: Debian 13 (trixie), time zone UTC.
- Gateways: Nginx 1.26.3 (Debian package, security updates by unattended-upgrades) and Keepalived.
- Admin access is SSH with key authentication on all VMs.

## Ports and protocols

| Flow | From | To | Port / protocol | Status |
|---|---|---|---|---|
| Client traffic | client | VIP / gateways | TCP 80 | Implemented |
| Website pool | gateways | app01, app02 | TCP 8080 (container port 80) | Implemented |
| API pool | gateways | app01, app02 | TCP 8000 | Implemented |
| VRRP advertisements | gw01 <-> gw02 | unicast | IP protocol 112 | Implemented |
| Local health check | Keepalived | own Nginx (127.0.0.1) | TCP 80, `/gateway-health` | Implemented |
| Administration | admin sources | all VMs | TCP 22 | In use |

Backend ports are published only on each VM's own IP, not on `0.0.0.0`.
Host firewall rules for these flows are not in place yet.

## Gateway availability

| Setting | gw01 | gw02 |
|---|---|---|
| Initial VRRP state | BACKUP | BACKUP |
| Priority | 150 | 100 |
| Virtual router ID | 20 | 20 |
| Peer (unicast) | 10.71.1.22 | 10.71.1.21 |
| Returning node | does not take the VIP back (non-preempt) | same |

Either gateway may hold the VIP. The priority only decides which node wins
when both start at the same time. The VIP moves when the active gateway's
local Nginx stops answering `/gateway-health` (two failed checks, 2 s apart),
or when the peer stops sending advertisements.

## Naming and addressing decisions

| Decision | Reason |
|---|---|
| IP addresses in all configs, no hostnames | Lab hostnames are not in DNS, `/etc/hosts` is managed by cloud-init, and Nginx and Keepalived resolve names only at start. |
| One port per service (web 8080, api 8000) | The gateway addresses each pool directly, and one service failing does not affect the other. |
| VIP 10.71.1.20 | Reserved for Keepalived, outside the range of the VMs. |
| Nginx listens on port 80 on all addresses | The VIP works as soon as Keepalived adds it, and Nginx starts on the backup node, which does not own the VIP. |
| Unicast VRRP | More reliable on virtual networks, and only two nodes are involved. |
| No TLS, plain HTTP | Out of scope for this lab. Listed in the README under limitations. |

## Pre-build checks

Run on all five VMs.

| Check | Result |
|---|---|
| Unique machine ID and hostname on every VM | Passed |
| IP address and default route match the address plan | Passed |
| Every VM reaches all five lab IPs and the default gateway by ping | Passed |
| HTTPS to the Debian mirror returns 200 | Passed |
| IPv4 DNS resolution of `deb.debian.org` | Passed |
| Time synchronized on every VM | Passed |
| vCPU, RAM and disk match the host table | Passed |

Finding that shaped the design: the gateways have one vCPU and 1 GB RAM.
That is enough for Nginx and Keepalived, but it leaves little headroom.

See [backend and network troubleshooting](../troubleshooting/backends-and-network.md)
and [gateway troubleshooting](../troubleshooting/gateway.md) for symptom, cause and fix.

## Acceptance criteria

Run 2 is the gateway build and test session of 2026-12-02. Not tested yet:
gateway VM power-off, service isolation and the firewall re-run.

| ID | Criterion | How it is checked | Result |
|---|---|---|---|
| AC-1 | Backends: all four instances answer `/health`, name their service and backend, report the real client IP in `/api/whoami`, and `/api/fail` returns 500 | `tests/check-backends.sh` | Verified at `v0.1.0` ([evidence](../evidence/check-backends.md)); passed again on 2026-12-06 |
| AC-2 | Both backends run identical shared files; only the env file differs | `sha256sum -c SHA256SUMS` on app01 and app02 | Verified at `v0.1.0` ([evidence](../evidence/check-backends.md)) |
| AC-3 | Routing: `/` reaches the website pool and `/api/` the API pool, both backends of each pool are used, and backends see the real client IP | Run 2: `curl` through each gateway and the VIP; `tests/check-routing.sh` on 2026-12-06 and 2026-12-10 | Verified ([evidence](../evidence/evidence-gateway-routing.md)) |
| AC-4 | Backend loss: stopping one API instance causes no client-visible failure beyond a short delay | Run 2: API container stopped and packets dropped on app01 while requests ran through gw01 | Verified, all requests answered, at most 2 s delay ([evidence](../evidence/evidence-backend-loss.md)) |
| AC-5 | Gateway failure: stopping Nginx on the active gateway moves the VIP to the other gateway, and a returning gateway does not take it back | Run 2: request loop on the client, Nginx stopped by hand on gw01, `ip -br addr show eth0`; `tests/failover-loop.sh` on 2026-12-06 | Verified: 7 of 40 requests failed, client without answer for at most 5.1 s, gw01 did not take the VIP back ([evidence](../evidence/evidence-gateway-failover.md)) |
| - | Gateway VM power-off moves the VIP | Power off the VM holding the VIP while the request loop runs | Planned, not tested in this release |

## Failure boundary

All five VMs run on **one Proxmox host**, which itself runs nested inside
another virtualization layer. Loss of that host takes down gateways, backends
and client at once. The design protects against VM, service and process
failures, not against host, storage or power failures.
In production the gateways and backends would sit on separate hypervisors.
