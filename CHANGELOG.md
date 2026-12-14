# Changelog

All notable changes per release. Releases are tagged `vMAJOR.MINOR.PATCH`.

## v0.2.0 "Nginx gateways and Keepalived VIP" (2026-12-10)

### Added

- Gateway configs in `gateway/`: Nginx reverse proxy with website and API pools (same file on gw01 and gw02), Keepalived per gateway, `gateway/SHA256SUMS`. Imported from the gw01 config repo; only file hashes are cited.
- VIP 10.71.1.20 with unicast VRRP, health check on `/gateway-health`, non-preempt; either gateway may hold the VIP.
- `tests/check-routing.sh` and `tests/failover-loop.sh`, the client scripts already named in the `v0.1.0` network plan.
- Evidence for routing, backend loss, gateway failover and VRRP/Keepalived, with raw outputs in `docs/evidence/outputs/`.
- `docs/troubleshooting/gateway.md`, the gateway troubleshooting page linked from the network plan.

### Changed

- README and architecture overview describe the gateways and the VIP.
- Network plan: acceptance criteria AC-3 to AC-5 now show their result and evidence; AC-5 uses the run 2 values (7 of 40 requests failed, client without answer for at most 5.1 s).
- `.gitignore`: two entries that were joined on one line are split.

### Not in this release

- Gateway VM power-off failover: not measured, stays planned.

## v0.1.0 (2026-12-06)

Backend pools complete.

### Added

- Two identical Docker Compose backends (website and FastAPI) on app01 and app02, per-host env files, `backend/SHA256SUMS`.
- `tests/check-backends.sh` and its evidence (AC-1, AC-2).
- README, architecture overview, network plan, backend troubleshooting.
