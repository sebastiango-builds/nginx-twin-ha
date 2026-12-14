# Architecture overview

Two Nginx gateways share a virtual IP (VIP) with Keepalived and forward
requests to two identical backend hosts, each running a website and an API in
Docker Compose. Lab project on a single, nested Proxmox host.

Status: gateways, VIP and backend pools implemented and tested (release `v0.2.0`).

## Topology

```mermaid
flowchart LR
    client["lab01-client<br/>10.71.1.42"]
    vip(["VIP 10.71.1.20<br/>held by one gateway"])

    subgraph gw01["gw01 10.71.1.21"]
        ngx1["Nginx :80"]
        ka1["Keepalived<br/>priority 150"]
    end

    subgraph gw02["gw02 10.71.1.22"]
        ngx2["Nginx :80"]
        ka2["Keepalived<br/>priority 100"]
    end

    subgraph app01["app01 10.71.1.31"]
        webA["web (Nginx)<br/>:8080"]
        apiA["api (FastAPI)<br/>:8000"]
    end

    subgraph app02["app02 10.71.1.32"]
        webB["web (Nginx)<br/>:8080"]
        apiB["api (FastAPI)<br/>:8000"]
    end

    client --> vip
    vip -.-> ngx1
    vip -.-> ngx2
    ka1 <-. "VRRP unicast" .-> ka2
    ngx1 --> webA & webB & apiA & apiB
    ngx2 --> webA & webB & apiA & apiB
```

## Components

| Component | Host | Role |
|---|---|---|
| Nginx (Debian package) | gw01, gw02 | Reverse proxy: `/` to the website pool, `/api/` to the API pool; local `/gateway-health` |
| Keepalived | gw01, gw02 | Holds the VIP on one gateway, moves it when the local Nginx health check fails |
| Website (Nginx container) | app01, app02 | Static page showing service and backend name, `/health` |
| API (FastAPI container) | app01, app02 | `/health`, `/api/`, `/api/whoami`, `/api/fail`, `/api/slow` |
| Docker Compose | app01, app02 | Runs both services from the same `compose.yaml` |
| lab01-client | VM | Test source |

IP, port and DNS details: [network plan](../network/network-plan.md).

## How a request is answered

1. The client sends HTTP to the VIP 10.71.1.20, port 80. The gateway that holds the VIP receives it.
2. Nginx sends `/api/...` to the API pool (port 8000) and everything else to the website pool (port 8080). The path is passed unchanged, so the API sees its `/api/` prefix.
3. Requests alternate between app01 and app02.
4. Nginx sets `X-Real-IP`, `X-Forwarded-For` and `X-Forwarded-Proto`. A client-sent `X-Forwarded-For` is replaced by the client's address, not appended.
5. The backend answers with its service and backend name, so the serving instance is visible.

## Failure handling

Backend side (Nginx, `gateway/nginx/ha-gateway.conf`):

- Connect timeout 2 s, read timeout 10 s, for `/api/` 15 s. A slower API request ends with `504`.
- On a connection error, timeout or `502`/`503`/`504`, the request is retried once on the other backend (at most 5 s in total). An application `500` is passed through, not retried.
- After 3 failures a backend is left out for 10 s (`max_fails=3 fail_timeout=10s`), then tried again.

Gateway side (Keepalived, `gateway/keepalived/`):

- Both gateways start as BACKUP; the higher priority (gw01, 150) wins only when both start together.
- Every 2 s Keepalived checks `http://127.0.0.1/gateway-health`. Two failed checks put the gateway into FAULT and the peer takes the VIP; two good checks make it BACKUP again.
- Non-preempt: a returning gateway does not take the VIP back. Either gateway may hold the VIP; which one depends on the history of failovers.
- Advertisements every second, unicast between 10.71.1.21 and 10.71.1.22, virtual router ID 20.

Measured behavior: [gateway failover evidence](../evidence/evidence-gateway-failover.md), [backend loss evidence](../evidence/evidence-backend-loss.md).

## Configuration model

- `backend/` is identical on app01 and app02, checked with `backend/SHA256SUMS`. Only the env file differs per host (`BACKEND_ID`, `BACKEND_IP`).
- Backend ports are published only on each VM's own IP, not on `0.0.0.0`.
- `gateway/nginx/ha-gateway.conf` is identical on both gateways. The two Keepalived configs differ only in router ID, priority, own address and peer address.
- `gateway/SHA256SUMS` holds the hashes of the three gateway files.
- Nginx listens on port 80 on all addresses, so it runs on the gateway without the VIP too; `net.ipv4.ip_nonlocal_bind` stays 0.

## Boundaries and limitations

- All five VMs run on **one Proxmox host**, nested inside another virtualization layer. Host loss takes down everything.
- Powering off a gateway VM was not tested in this release.
- No firewall, no TLS, no authentication, plain HTTP inside the lab.
- The API image does not pin `fastapi` and `uvicorn` versions yet.
