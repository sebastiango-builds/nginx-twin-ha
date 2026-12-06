# nginx-twin-ha

Two identical Docker Compose backends (website and FastAPI), the foundation of a highly available Nginx reverse-proxy gateway. Gateways and the virtual IP follow in the next release.

Lab project on a single, nested Proxmox host. See [Maturity and limitations](#maturity-and-limitations).

## Scope

| In scope (this release) | Out of scope (yet) |
|---|---|
| Two backend hosts with website and API in Docker Compose | Nginx gateways, load balancing, Keepalived VIP |
| Identifiable responses, health endpoints, failure endpoints | TLS, authentication |
| Direct test script and evidence | Firewalls, monitoring, automated deployment |

## Architecture

```mermaid
flowchart LR
    client["lab01-client<br/>10.71.1.42"]
    subgraph app01["app01 10.71.1.31"]
        webA["web :8080"]
        apiA["api :8000"]
    end
    subgraph app02["app02 10.71.1.32"]
        webB["web :8080"]
        apiB["api :8000"]
    end
    client --> webA
    client --> apiA
    client --> webB
    client --> apiB
```

More detail: [architecture overview](docs/architecture/overview.md), [network plan](docs/network/network-plan.md).

## Tech stack

| Tool | Why |
|---|---|
| Docker Engine + Compose (Docker's own repository) | Engine, Compose and buildx in matching versions |
| Nginx (container) | Static website with a health endpoint |
| FastAPI | API with endpoints made for testing: identity, echoed headers, slow and failing responses |
| Bash + curl | Tests without extra tooling |

## Prerequisites

- Two Debian 13 VMs for the backends and one client VM (addresses in the [network plan](docs/network/network-plan.md)).
- Docker Engine with the Compose plugin, installed from the repository defined in `backend/apt/docker.sources`.

## Quick start

On each backend (app01 shown, app02 uses `env/app02.env`):

```bash
sudo mkdir -p /opt/ha-gateway && sudo cp -r backend /opt/ha-gateway/
cd /opt/ha-gateway/backend
sudo cp env/app01.env .env
sudo docker compose up -d --build && sleep 5
```

On the client:

```bash
tests/check-backends.sh
```

Expected: 12 `PASS` lines and `All checks passed.` Recorded output: [evidence](docs/evidence/check-backends.md).

## Configuration

| What | Where | Notes |
|---|---|---|
| Per-host settings | `backend/env/app01.env`, `app02.env` | Copied to `backend/.env` on the host, which is git-ignored |
| Shared files | `backend/SHA256SUMS` | Expected hashes of the four shared files |

No secrets are used.

## Testing

`tests/check-backends.sh` checks, on both backends: `/health` of web and API, that each response names its backend, that `/api/whoami` reports the real client IP, and that `/api/fail` returns 500.

## Troubleshooting

See [docs/troubleshooting/backends-and-network.md](docs/troubleshooting/backends-and-network.md). First check: `sudo docker compose logs --tail 10 api`.

## Design decisions

| Decision | Reason |
|---|---|
| One `backend/` directory, per-host env file | Identical files exist once in Git, only `.env` differs |
| Ports bound to the VM's own IP | Services are not reachable on other interfaces such as Docker bridges |
| Separate ports per service (8080, 8000) | Each service can be addressed and failed on its own |
| IP addresses instead of hostnames | Lab hostnames are not in DNS |
| Docker only through `sudo` | The `docker` group is equivalent to root |
| API container runs as `nobody` | A bug in the app cannot act as root in the container |

## Maturity and limitations

This is a **lab**, not a production design.

- One Proxmox host, nested in another virtualization layer: a shared failure boundary.
- No TLS, no authentication, no host firewall.
- `fastapi` and `uvicorn` are not pinned in the Dockerfile.
- Manual deployment, no monitoring.

In production: pinned dependencies, TLS, firewalls, deployment from Git, monitoring.

## Repository structure

```
nginx-twin-ha/
├── backend/   compose file, website template, FastAPI app, env files, hash manifest
├── tests/     check-backends.sh
└── docs/      architecture, network plan, troubleshooting, evidence
```