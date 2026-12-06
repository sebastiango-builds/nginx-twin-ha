# Troubleshooting: network and backends

Known issues for the backend pools, each as symptom, cause and fix.
"Reproduced" means the behavior was seen in this lab. "Check only" means the
cause is known, but the failure was not triggered here.

## HTTP 000 right after `docker compose up`

- **Status:** reproduced.
- **Symptom:** `curl` prints nothing and reports `000` (no connection) when run immediately after `sudo docker compose up -d`.
- **Cause:** the container has started, but uvicorn is not listening yet. The test ran less than a second after start.
- **Check:** `sudo docker compose logs --tail 10 api` shows `Uvicorn running on http://0.0.0.0:8000` once it is ready.
- **Fix:** wait a few seconds (`sleep 3` to `sleep 5`) before testing, then retest.

## Download hangs before it starts (IPv6 attempt)

- **Status:** check only. Not observed in the current build.
- **Symptom:** `curl` or `apt` hangs for a while before the download begins, although IPv4 connectivity works.
- **Cause:** DNS can return IPv6 addresses first, while the VMs have no global IPv6. Programs normally fall back to IPv4 after a delay.
- **Check:** `getent ahostsv4 deb.debian.org` returns an IPv4 address, and `curl -4 -sS -o /dev/null -w "%{http_code}\n" https://deb.debian.org/debian/` returns `200`.
- **Fix:** use `curl -4` to rule out the IPv6 attempt. Configs in this repo use IPv4 literals, so they are not affected.