# Architecture overview

A highly available Nginx reverse-proxy gateway: two gateways share one virtual
IP and balance traffic across two identical backend hosts, each running a
website and an API. Lab project on a single, nested Proxmox host.

Status: backends and gateways implemented. Host firewalls and measured
recovery statistics are not part of this release.

## Topology

```mermaid
flowchart TB
    client["lab01-client<br/>10.71.1.42"]
    vip(["VIP 10.71.1.20<br/>owned by one gateway"])

    subgraph gateways["Gateways: Nginx + Keepalived"]
        gw01["gw01 10.71.1.21<br/>VRRP priority 150"]
        gw02["gw02 10.71.1.22<br/>VRRP priority 100"]
    end

    subgraph web_pool["web_pool :8080"]
        webA["web (app01)"]
        webB["web (app02)"]
    end

    subgraph api_pool["api_pool :8000"]
        apiA["api (app01)"]
        apiB["api (app02)"]
    end

    client --> vip
    vip --> gw01
    vip -.-> gw02
    gw01 <-. "VRRP, protocol 112, unicast" .-> gw02

    gw01 -- "/" --> webA & webB
    gw01 -- "/api/" --> apiA & apiB
    gw02 -- "/" --> webA & webB
    gw02 -- "/api/" --> apiA & apiB
```

## Components

| Component | Host | Role |
|---|---|---|
| Nginx | gw01, gw02 | Reverse proxy, round-robin per pool, passive failure handling |
| Keepalived | gw01, gw02 | VRRP: the VIP lives on exactly one gateway, health check on the local Nginx |
| Website (Nginx container) | app01, app02 | Static page showing service and backend name, `/health` |
| API (FastAPI container) | app01, app02 | `/health`, `/api/`, `/api/whoami`, `/api/fail`, `/api/slow` |
| Docker Compose | app01, app02 | Runs both services from the same `compose.yaml` |
| lab01-client | VM | Test source |

IP, port and DNS details: [network plan](../network/network-plan.md).

## Request flow

1. The client sends HTTP to the VIP.
2. The gateway that owns the VIP matches the path: `/api/` goes to `api_pool`, everything else to `web_pool`.
3. Nginx picks a backend round-robin and sets `Host`, `X-Real-IP`, `X-Forwarded-For` and `X-Forwarded-Proto`. Client-supplied forwarding headers are replaced, not appended. The `/api/` prefix is kept.
4. The backend answers with its service and backend name, so the path taken is visible.

## Gateway availability

- Both gateways run the same Nginx config. Their Keepalived configs differ only in router ID, priority and the two unicast addresses.
- Keepalived checks the local `/gateway-health` endpoint, which Nginx answers itself. The check does not depend on the backends, so losing both backends never removes the VIP.
- The VIP moves when this check fails twice in a row, or when the peer stops sending VRRP advertisements.
- A returning gateway stays backup (non-preempt), so clients see no second interruption.

## Failure behavior

| Failure | Expected behavior | Status |
|---|---|---|
| Nginx stops on the active gateway | Health check fails, the VIP moves to the other gateway | Verified, [evidence](../evidence/failover-loop.md) |
| Failed gateway returns | It stays backup and does not take the VIP back | Verified, [evidence](../evidence/failover-loop.md) |
| One API instance stops | Nginx skips it after repeated failures, the other instance serves | Planned re-test |
| Active gateway VM powered off | Backup stops hearing advertisements and takes the VIP | Planned test |
| Both API instances stop | API returns errors, website stays up (separate pools) | Planned test |

Measured recovery times are recorded in the evidence files, not here.

## Boundaries and limitations

- All five VMs run on **one Proxmox host**, nested inside another virtualization layer. This is a shared failure boundary. The HA here protects against VM, service and process failures only.
- No TLS, no authentication, plain HTTP inside the lab.
- No host firewalls yet. VRRP is not restricted to the peer gateway.
- The gateways are the only trusted proxies. Backends take the client IP from the headers the gateway sets.
- Passive health checks only. A dead backend is noticed by failed requests, not by probing.
- The API image does not pin `fastapi` and `uvicorn` versions yet.