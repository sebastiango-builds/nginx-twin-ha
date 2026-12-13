# nginx-twin-ha

Two Nginx reverse-proxy gateways share a virtual IP with Keepalived and spread requests over two identical Docker Compose backends (website and FastAPI).

Lab project on a single, nested Proxmox host. See [Maturity and limitations](#maturity-and-limitations).

## Scope

| In scope (this release) | Out of scope (yet) |
|---|---|
| Two Nginx gateways with a website pool and an API pool | TLS, authentication |
| Keepalived VIP with unicast VRRP and a local health check, non-preempt | Firewalls on the gateways and backends |
| Two backend hosts with website and API in Docker Compose (unchanged since `v0.1.0`) | Monitoring, automated deployment |
| Test scripts and evidence for routing, backend loss and gateway failover | Gateway VM power-off test, safe changes, failure testing beyond the cases below |

## Architecture

```mermaid
flowchart LR
    client["lab01-client<br/>10.71.1.42"]
    vip(["VIP 10.71.1.20"])
    subgraph gws["gateways (Nginx + Keepalived)"]
        gw01["gw01<br/>10.71.1.21"]
        gw02["gw02<br/>10.71.1.22"]
    end
    subgraph app01["app01 10.71.1.31"]
        webA["web :8080"]
        apiA["api :8000"]
    end
    subgraph app02["app02 10.71.1.32"]
        webB["web :8080"]
        apiB["api :8000"]
    end
    client --> vip
    vip -.-> gw01
    vip -.-> gw02
    gw01 --> webA & apiA & webB & apiB
    gw02 --> webA & apiA & webB & apiB
```

The VIP is held by one gateway at a time; either gateway may hold it. `/` goes to the website pool, `/api/` to the API pool.
More detail: [architecture overview](docs/architecture/overview.md), [network plan](docs/network/network-plan.md).

## Tech stack

| Tool | Why |
|---|---|
| Nginx 1.26.3, Debian package (security updates by unattended-upgrades) | Reverse proxy with two upstream pools, retries and passive health checks |
| Keepalived | Moves the VIP between the gateways (VRRP) and tracks the local Nginx health |
| Docker Engine + Compose (Docker's own repository) | Engine, Compose and buildx in matching versions on the backends |
| Nginx (container) | Static website with a health endpoint |
| FastAPI | API with endpoints made for testing: identity, echoed headers, slow and failing responses |
| Bash + curl | Tests without extra tooling |

## Repository structure

```
nginx-twin-ha/
├── backend/   compose file, website template, FastAPI app, env files, hash manifest
├── gateway/   Nginx config (both gateways), Keepalived config per gateway, hash manifest
├── tests/     check-backends.sh, check-routing.sh, failover-loop.sh
└── docs/      architecture, network plan, troubleshooting, evidence
```

## Configuration

| What | Where | Notes |
|---|---|---|
| Per-host backend settings | `backend/env/app01.env`, `app02.env` | Copied to `backend/.env` on the host, which is git-ignored |
| Shared backend files | `backend/SHA256SUMS` | Expected hashes of the four shared files |
| Gateway Nginx config | `gateway/nginx/ha-gateway.conf` | Same file on gw01 and gw02, installed as `/etc/nginx/conf.d/ha-gateway.conf` |
| Keepalived config | `gateway/keepalived/gw01.conf`, `gw02.conf` | Installed as `/etc/keepalived/keepalived.conf`; they differ only in router ID, priority and unicast addresses |
| Gateway files | `gateway/SHA256SUMS` | Hashes of the three gateway files. For `gw02.conf` and `ha-gateway.conf` they equal the hashes on the live gateways in run 2 |

No secrets are used.

## How to run and validate

Backends (unchanged since `v0.1.0`), on each backend (app01 shown, app02 uses `env/app02.env`):

```bash
sudo mkdir -p /opt/ha-gateway && sudo cp -r backend /opt/ha-gateway/
cd /opt/ha-gateway/backend
sudo cp env/app01.env .env
sudo docker compose up -d --build && sleep 5
```

Gateways, on gw01 (gw02 uses `gateway/keepalived/gw02.conf`), with Nginx and Keepalived installed:

```bash
sudo cp gateway/nginx/ha-gateway.conf /etc/nginx/conf.d/ha-gateway.conf
sudo rm -f /etc/nginx/sites-enabled/default
sudo nginx -t && sudo systemctl reload nginx
curl -s http://127.0.0.1/gateway-health          # expected: gateway ok
sudo cp gateway/keepalived/gw01.conf /etc/keepalived/keepalived.conf
sudo keepalived -t && sudo systemctl restart keepalived
ip -br addr show eth0                            # the gateway holding the VIP shows 10.71.1.20/24
```

Checks on the client:

```bash
tests/check-backends.sh                 # backends directly
tests/check-routing.sh                  # through the VIP
tests/failover-loop.sh | tee loop.log   # request loop; stop Nginx on the active gateway by hand meanwhile
```

Each script ends with `All checks passed.` or a summary line. Recorded results: [evidence](#evidence).

## Design decisions

| Decision | Reason | Trade-off |
|---|---|---|
| Two gateways, one VIP moved by Keepalived | Clients use one address that survives the loss of one gateway's Nginx | One gateway is idle until a failover |
| Unicast VRRP between the gateways | More reliable on virtual networks, only two nodes | Peer addresses are fixed in each config |
| Non-preempt, either gateway may hold the VIP | A returning gateway causes no second interruption | The owner is not fixed; check `ip -br addr show eth0` to find it |
| VIP follows the local `/gateway-health` check | A stopped Nginx moves the VIP within seconds | Backend failures do not move the VIP; the pools handle them |
| Nginx listens on port 80 on all addresses, `ip_nonlocal_bind` stays 0 | Nginx starts on the gateway that does not hold the VIP | Each gateway also answers on its own address |
| Passive backend health (`max_fails`, `proxy_next_upstream`) | No extra module, failed requests are retried on the other backend | A backend that drops packets costs about 2 s (connect timeout) per affected request |
| Gateway configs imported from the gw01 config repo, file hashes only | One repository for the whole lab | The local history of that repo is not kept |
| One `backend/` directory, per-host env file | Identical files exist once in Git, only `.env` differs | The env file is copied by hand on each host |
| Ports bound to the VM's own IP, IP addresses instead of hostnames | Services are not reachable on other interfaces; lab hostnames are not in DNS | Addresses must be changed in several files if the plan changes |
| Lab infrastructure data kept in the repo | The repo is private | Not fit for public sharing as is |

## Evidence

- [check-backends](docs/evidence/check-backends.md): backends answer and run identical files (AC-1, AC-2, verified at `v0.1.0`)
- [gateway routing](docs/evidence/evidence-gateway-routing.md): pools, headers, 504 after 15 s (AC-3)
- [backend loss](docs/evidence/evidence-backend-loss.md): API lost on one backend, no failed request (AC-4)
- [gateway failover](docs/evidence/evidence-gateway-failover.md): Nginx stopped on the active gateway (AC-5)
- [VRRP and Keepalived](docs/evidence/evidence-vrrp-keepalived.md): unicast VRRP, health check, config hashes

## Troubleshooting

- Gateways and VIP: [docs/troubleshooting/gateway.md](docs/troubleshooting/gateway.md). First check: `journalctl -u keepalived --no-pager -n 5` and `ip -br addr show eth0` on both gateways.
- Backends and network: [docs/troubleshooting/backends-and-network.md](docs/troubleshooting/backends-and-network.md). First check: `sudo docker compose logs --tail 10 api`.

## Maturity and limitations

This is a **lab**, not a production design.

- Powering off a gateway VM was not tested in this release; its acceptance criterion stays "planned".
- The Nginx-stop failover was measured once in run 2 (7 of 40 requests failed, then the VIP answered from gw02). This is a single sample; the timing is in the [failover evidence](docs/evidence/evidence-gateway-failover.md).
- The backend-loss test sent requests to gw01 directly, not through the VIP, and covered the API pool only.
- The 504 test ran on gw01 against its own address.
- For `gateway/keepalived/gw01.conf` there is no measured hash of the live file; it was copied from it.
- No firewall on the gateways or backends; no TLS, no authentication.
- One Proxmox host, nested in another virtualization layer: a shared failure boundary.
- The gateways have one vCPU and 1 GB RAM: enough for the lab, little headroom.
- `fastapi` and `uvicorn` are not pinned in the Dockerfile.
- Manual deployment, no monitoring.

In production: gateways and backends on separate hypervisors, firewalls, TLS, pinned dependencies, deployment from Git, monitoring and alerting on VRRP state changes, and a tested power-off failover.

## Release

`v0.2.0` "Nginx gateways and Keepalived VIP". Changes: [CHANGELOG.md](CHANGELOG.md).
