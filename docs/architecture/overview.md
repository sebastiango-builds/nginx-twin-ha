# Architecture overview

Two identical backend hosts, each running a website and an API in Docker
Compose. Lab project on a single, nested Proxmox host.

Status: backend pools implemented and tested directly. Gateways are not part
of this release.

## Topology

```mermaid
flowchart LR
    client["lab01-client<br/>10.71.1.42"]

    subgraph app01["app01 10.71.1.31"]
        webA["web (Nginx)<br/>:8080"]
        apiA["api (FastAPI)<br/>:8000"]
    end

    subgraph app02["app02 10.71.1.32"]
        webB["web (Nginx)<br/>:8080"]
        apiB["api (FastAPI)<br/>:8000"]
    end

    client --> webA
    client --> apiA
    client --> webB
    client --> apiB
```

## Components

| Component | Host | Role |
|---|---|---|
| Website (Nginx container) | app01, app02 | Static page showing service and backend name, `/health` |
| API (FastAPI container) | app01, app02 | `/health`, `/api/`, `/api/whoami`, `/api/fail`, `/api/slow` |
| Docker Compose | app01, app02 | Runs both services from the same `compose.yaml` |
| lab01-client | VM | Test source |

IP, port and DNS details: [network plan](../network/network-plan.md).

## How a request is answered

1. The client sends HTTP directly to a backend IP and port (8080 website, 8000 API).
2. The container answers with its service and backend name, so the serving instance is visible.

## Configuration model

- `backend/` is identical on app01 and app02, checked with `SHA256SUMS`.
- Only the env file differs per host (`BACKEND_ID`, `BACKEND_IP`).
- Ports are published only on each VM's own IP, not on `0.0.0.0`.

## Boundaries and limitations

- All five VMs run on **one Proxmox host**, nested inside another virtualization layer. Host loss takes down everything.
- No TLS, no authentication, plain HTTP inside the lab.
- The API image does not pin `fastapi` and `uvicorn` versions yet.