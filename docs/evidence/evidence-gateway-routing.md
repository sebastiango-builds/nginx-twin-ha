# Evidence: gateway routing

Shows that the gateways route `/` to the web pool and `/api/` to the API pool, use both backends, pass the real client address and end slow API requests after 15 s.

## Claims covered

| ID | claim |
|---|---|
| CL-02 | `/` goes to the web pool, `/api/` to the API pool, both backends are used (via each gateway) |
| CL-03 | Through the VIP 10.71.1.20 the client reaches web and API |
| CL-04 | Backends see the real client IP; a client-sent X-Forwarded-For is replaced |
| CL-05 | The gateway sets X-Real-IP and X-Forwarded-Proto |
| CL-06 | A slow API request ends with 504 after 15 s |
| CL-30 | `/api/fail` (HTTP 500 from the app) is passed through, not retried |
| CL-23 | `tests/check-routing.sh` backs the script part of AC-3 |

## Setup

| part | host | date | how | rights |
|---|---|---|---|---|
| A: manual checks | lab01-client | 2026-12-02 (run 2) | inline `curl` through gw01 (10.71.1.21), gw02 (10.71.1.22) and the VIP | normal user |
| B: slow request | gw01, against its own address | 2026-12-02 (run 2) | inline `curl` to `/api/slow` and `/api/fail`, then `tail` of the Nginx error log | root |
| C: test script | lab01-client | logs of 2026-12-06, live run 2026-12-10 09:04 UTC | `tests/check-routing.sh` (identical to the repo file), shown by a read-only evidence script | normal user |

## Result

PASS: every routing, header and timeout check passed, through each gateway and through the VIP.

## Explanation of the output

### A. Pools and headers through each gateway: [outputs/gateway-routing-output.txt](outputs/gateway-routing-output.txt)

- Lines 1-13: for gw01 and gw02, two requests to `/` and two to `/api/`. The answers alternate between `backend=app01` and `backend=app02`, so both pools are used through each gateway (CL-02).
- Lines 7 and 13: the client sends a fake `X-Forwarded-For: 1.2.3.4`; the backend reports `"x-forwarded-for":"10.71.1.42"`, the client's real address. The fake value is replaced, not appended (CL-04).
- Lines 14-17: one request each to `/` and `/api/` through the VIP 10.71.1.20, both answered (CL-03). Line 17 shows the VIP's MAC at that time (gw01, see the gateway-failover evidence).

### B. Slow request and error handling: [outputs/gateway-slow-request-output.txt](outputs/gateway-slow-request-output.txt)

- Lines 4-5: a 3 s request returns `200` after 3.0 s; a 20 s request returns `504` after 15.0 s (`slow20 504 15.011731s`). This matches `proxy_read_timeout 15s` for `/api/` in `gateway/nginx/ha-gateway.conf` (CL-06).
- Line 6: `/api/fail` returns the backend's `500` with its body, so an application error is passed through, not retried (CL-30).
- Line 9: the Nginx error log records the same request as `upstream timed out ... while reading response header` at 06:42:29 UTC.

### C. Test script: [outputs/client-scripts-output.txt](outputs/client-scripts-output.txt)

- Lines 12-16: the client's `check-routing.sh` is identical to `tests/check-routing.sh` in this repo (hash compare, `RESULT: PASS`).
- Lines 18-32 (log of 2026-12-06) and 67-82 (live run 2026-12-10): all 11 checks pass against the VIP, among them "web pool uses both backends", "api pool uses both backends" (CL-03), "x-real-ip is the client", "x-forwarded-proto is http" (CL-05), "fake client header 1.2.3.4 is replaced" (CL-04) and "/api/fail returns 500 (not retried)".

## Limitations

- The 504 test (part B) ran on gw01 against its own address, not from the client and not through the VIP.
- Part A sends only one request per pool through the VIP; the "both backends through the VIP" result comes from the script (part C), which runs after run 2 (2026-12-06 and 2026-12-10).
- Only HTTP on port 80 was tested; no TLS.
