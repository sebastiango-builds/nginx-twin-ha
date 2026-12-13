# Evidence: gateway failover

Shows what the client sees when Nginx stops on the gateway that holds the VIP, and that the returning gateway does not take the VIP back.

## Claims covered

| ID | claim |
|---|---|
| CL-10 | AC-5: Nginx stop on the active gateway, 7 of 40 requests fail (07:06:36.289-07:06:39.357 UTC, 2026-12-02), gw02 becomes MASTER at 07:06:39 |
| CL-11 | The trigger was `systemctl stop nginx` on gw01, and gw01 went to FAULT |
| CL-12 | The client's ARP entry for the VIP moves from gw01 to gw02's MAC |
| CL-13 | nopreempt: the returning gateway does not take the VIP back |
| CL-29 | Failed requests span 3.1 s; the client got no answer for at most 5.1 s |
| CL-19 | VM power-off failover (not measured, limitation) |
| CL-23 | `tests/failover-loop.sh` backs the script part of AC-5 |

## Setup

| part | host | date | how | rights |
|---|---|---|---|---|
| request loop | lab01-client | 2026-12-02 (run 2) | inline `curl` loop to `http://10.71.1.20/api/`, 40 requests, 0.5 s apart, 1 s timeout | normal user |
| failure and return | gw01 | 2026-12-02 (run 2) | `systemctl stop nginx`, later `systemctl start nginx`; Keepalived journal | root |
| repeat with script | lab01-client | 2026-12-06 | `tests/failover-loop.sh` (identical to the repo file), log shown by a read-only evidence script | normal user |

All times are host times in UTC.

## Result

PASS for the Nginx-stop failover: the VIP moved to gw02, 7 of 40 requests failed and the service came back without help. The VM power-off case was not tested.

## Explanation of the output

### Before the test: [outputs/gateway-failover-trigger-output.txt](outputs/gateway-failover-trigger-output.txt) lines 3-5

gw01 holds the VIP (`10.71.1.20/24` on eth0). Its link-local address `fe80::be24:11ff:fe48:4a1a` carries the MAC `bc:24:11:48:4a:1a`, the MAC the client had for the VIP before the test ([outputs/gateway-routing-output.txt](outputs/gateway-routing-output.txt) line 17).

### The failover: [outputs/gateway-failover-output.txt](outputs/gateway-failover-output.txt)

- Trigger (trigger output line 7): `systemctl stop nginx` on gw01 (CL-11).
- Lines 4-9: requests until 07:06:35.776 answer `200`.
- Lines 10-16: 7 requests fail with `000` (no answer) from 07:06:36.289 to 07:06:39.357 (CL-10).
- Trigger output lines 10-12: gw01's health check `chk_nginx` fails at 07:06:37, fails for good at 07:06:39 and gw01 enters FAULT at 07:06:39 (CL-11). gw02 enters MASTER at the same second ([outputs/vrrp-keepalived-output.txt](outputs/vrrp-keepalived-output.txt) line 33).
- Lines 17-43: from 07:06:40.870 every request answers `200` again; 33 of 40 succeeded.
- Line 44: the client now has `bc:24:11:84:d2:48` for the VIP, gw02's MAC (gw02's link-local address in vrrp-keepalived-output line 3 carries it) (CL-12).

Duration (CL-29): the failed requests span 3.1 s (07:06:36.289 to 07:06:39.357). The last failed request waited up to its 1 s timeout, so the client had no answer from the last `200` at 07:06:35.776 to the next at 07:06:40.870: at most 5.1 s.

### Return of gw01: [outputs/gateway-failover-trigger-output.txt](outputs/gateway-failover-trigger-output.txt) lines 9-22

- Lines 13-15: after `systemctl start nginx` the health check succeeds again at 07:11:35 and gw01 enters BACKUP, not MASTER.
- Line 16: gw01's eth0 has no VIP any more.
- Lines 18-22: a client loop from 07:13:28 to 07:14:30 answers `200` (first and last line shown; the comment in line 17 gives the count), and the VIP still has gw02's MAC. The returning gateway did not take the VIP back (CL-13).

### Repeat on 2026-12-06: [outputs/client-scripts-output.txt](outputs/client-scripts-output.txt) lines 34-49

The client's `failover-loop.sh` (identical to `tests/failover-loop.sh`, lines 12-16) recorded a second Nginx-stop test: 6 of 120 requests failed from 18:18:17.487 to 18:18:20.056, and the script reports an interruption of at most 4.6 s (line 48). Lines 84-94: the script also runs cleanly today (6 of 6 answered, no failure triggered).

## Limitations

- Powering off a gateway VM (gw02) was not tested in this release; no value is given and the AC for it stays "planned".
- One measured run in run 2 (and one repeat on 2026-12-06). The times are single samples with 0.5 s request spacing, not an average.
- Only the ARP entry change on the client is shown; the gratuitous ARP packet itself was not captured.
- The 2026-12-06 log does not show which gateway was stopped.
