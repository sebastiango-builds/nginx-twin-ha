# Evidence: backend loss

Shows that losing the API on one backend causes no failed request for the client, only a short delay, and that the backend returns to the pool after it recovers.

## Claims covered

| ID | claim |
|---|---|
| CL-07 | Connect timeout 2 s and retry on the other backend (`proxy_next_upstream`, 2 tries) |
| CL-08 | AC-4: losing the API on one backend gives no client-visible failure beyond a short delay |
| CL-09 | A failed backend returns to the pool after recovery (passive health, `max_fails 3`, `fail_timeout 10s`) |

## Setup

| part | host | date | how | rights |
|---|---|---|---|---|
| client requests | lab01-client, through gw01 (10.71.1.21) | 2026-12-02 (run 2) | inline `curl` loops, 6 requests each (4 in the last loop), to `/api/` | normal user |
| failures | app01 | 2026-12-02 (run 2) | `docker compose stop api` / `start api`; temporary `nft` rule dropping gw01 → app01:8000, removed afterwards | root |
| gateway view | gw01 | 2026-12-02 (run 2) | Nginx error log | root |

## Result

PASS: all 22 requests answered `200`; the only effect of a lost backend is a 2 s delay while the backend silently drops packets.

## Explanation of the output

Client side: [outputs/backend-loss-output.txt](outputs/backend-loss-output.txt). Failures and gateway view: [outputs/backend-loss-triggers-output.txt](outputs/backend-loss-triggers-output.txt).

1. API stopped on app01 (triggers lines 3-9): the container `api` is stopped, only `web` is left. gw01 logs three `connect() failed (111: Connection refused)` for app01:8000 at 06:44:59 UTC (lines 11-13). The client loop (output lines 1-7) gets `200` six times, all from `app02`, each in about 3 ms: a refused connection is retried at once on the other backend (CL-07, CL-08).
2. API started again (triggers lines 15-21): `api` is up. The next loop (output lines 8-14) alternates `app01` / `app02`: app01 is back in the pool (CL-09).
3. Packets from gw01 to app01:8000 dropped (triggers lines 23-29): gw01 logs three `upstream timed out ... while connecting` at 06:51:01, 06:51:03 and 06:51:05 UTC (lines 32-34), 2 s apart. The client loop (output lines 15-21) gets `200` six times from `app02`; every second answer takes 2.0 s. That is `proxy_connect_timeout 2s` followed by the retry on app02 (CL-07, CL-08).
4. Drop rule removed (triggers lines 36-41), then `sleep 10` (output line 22, the `fail_timeout 10s`): the last loop (output lines 23-26) alternates `app01` / `app02` again (CL-09).

## Limitations

- The client requests went to gw01 directly (10.71.1.21), not to the VIP. The VIP path uses the same Nginx config, but this run does not show it.
- Only the API pool (`/api/`) was tested; the web pool was not.
- The client output has no timestamps. Steps 1-4 are matched by their order and by the gateway log times and counts (three errors each), not by client times.
- Each phase has 6 requests (4 in the last one); the exact switch-over moment and the number of slow requests in a longer outage are not measured.
