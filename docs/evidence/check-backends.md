# Evidence: check-backends

Results of `tests/check-backends.sh` for release `v0.1.0`.
Re-run after any change to `backend/` and update the release line and the
output together.

Verified at release: `v0.1.0`

## Direct checks from lab01-client (AC-1)

Command, run on lab01-client: `./check-backends.sh` (`tests/check-backends.sh` in
this repo).

```text
PASS  app01 web /health returns 200
PASS  app01 api /health returns 200
PASS  app01 web names itself
PASS  app01 api names itself
PASS  app01 whoami reports client 10.71.1.42
PASS  app01 /api/fail returns 500
PASS  app02 web /health returns 200
PASS  app02 api /health returns 200
PASS  app02 web names itself
PASS  app02 api names itself
PASS  app02 whoami reports client 10.71.1.42
PASS  app02 /api/fail returns 500
All checks passed.
```

What this shows:

- All four instances (web and API on app01 and app02) answer `/health` with HTTP 200.
- Every response names its service and backend, so the serving instance is visible.
- `/api/whoami` reports the real client IP.
- `/api/fail` returns HTTP 500, so failure tests have a controlled error source.

## Shared files identical on both hosts (AC-2)

Command, run in `/opt/ha-gateway/backend` on each host:

```bash
sha256sum compose.yaml web/default.conf.template api/main.py api/Dockerfile
```

app01:

```text
db86bec1631de3c6c2818856f8b68fe8b4ceeb1b15517812500e2fdb9a34c4a0  compose.yaml
e26a99575f477e90af3143d9309f9cf8bdf41df94826bc4f829bf389b4dd0c34  web/default.conf.template
f9a67d6069ae549cce56c93b0be733cff90b384dac0b39ec3522dbfce67baec3  api/main.py
923c02b681ec7cedc88d53df24aeae28ed59b309700aaee9cc02f0027279507b  api/Dockerfile
```

app02:

```text
db86bec1631de3c6c2818856f8b68fe8b4ceeb1b15517812500e2fdb9a34c4a0  compose.yaml
e26a99575f477e90af3143d9309f9cf8bdf41df94826bc4f829bf389b4dd0c34  web/default.conf.template
f9a67d6069ae549cce56c93b0be733cff90b384dac0b39ec3522dbfce67baec3  api/main.py
923c02b681ec7cedc88d53df24aeae28ed59b309700aaee9cc02f0027279507b  api/Dockerfile
```

All four hashes are identical on app01 and app02 and are the content of
`backend/SHA256SUMS`. Only the env file differs between the hosts.