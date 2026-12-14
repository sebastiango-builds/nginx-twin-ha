# Evidence: VRRP and Keepalived

Shows how Keepalived on gw01 and gw02 shares the VIP: unicast VRRP, a health check on the local Nginx, and configs that match the files in this repo.

## Claims covered

| ID | claim |
|---|---|
| CL-01 | Both gateways run the same Nginx config, equal to `gateway/nginx/ha-gateway.conf` |
| CL-14 | VRRP v2 unicast gw01 → gw02, IP proto 112, vrid 20, prio 150/100, advert 1 s |
| CL-15 | Keepalived tracks the Nginx health endpoint `/gateway-health` |
| CL-16 | `ip_nonlocal_bind` is 0; binding the VIP fails on the gateway that does not hold it |
| CL-17 | `gateway/SHA256SUMS` matches the live configs on the gateways |
| CL-18 | Either gateway may hold the VIP (no fixed master) |

## Setup

| part | host | date | how | rights |
|---|---|---|---|---|
| Keepalived start, VRRP capture, bind test | gw02 | 2026-12-02 (run 2) | `keepalived -t`, `systemctl restart keepalived`, `tcpdump` on IP proto 112, `sysctl` and a Python bind test | root |
| config hashes | gw01, gw02 | 2026-12-02 (run 2) | `sha256sum` of the live files and of the gw01 config repo copies | root |

All times are host times in UTC.

## Result

PASS for CL-01, CL-14, CL-15, CL-16 and CL-18; CL-17 is proven for two of the three files, the third by its copy step only.

## Explanation of the output

### Keepalived on gw02: [outputs/vrrp-keepalived-output.txt](outputs/vrrp-keepalived-output.txt)

- Lines 1-9: the config passes `keepalived -t`, the service is `active`, the health script `chk_nginx` succeeds and gw02 enters BACKUP at 07:01:18. eth0 holds only gw02's own address `10.71.1.22`, no VIP (CL-15).
- Lines 10-18: `tcpdump` sees 3 VRRPv2 advertisements in 3 s from 10.71.1.21 (gw01) straight to 10.71.1.22: unicast, `vrid 20`, `prio 150`, `intvl 1s` (CL-14).
- Lines 19-25: `net.ipv4.ip_nonlocal_bind = 0`; binding the VIP 10.71.1.20 fails with `Cannot assign requested address` (CL-16).
- Lines 26-29: only with the setting at 1 does the bind work, and it is set back to 0 at once. The Nginx config (`listen 80 default_server`) listens on port 80 on all addresses, so it does not need to bind the VIP; the listening socket itself was not shown in run 2.
- Lines 30-33: gw02 enters MASTER at 07:06:39, during the gateway failover test (CL-18; see the gateway-failover evidence).

### Config hashes: [outputs/gateway-config-hashes-output.txt](outputs/gateway-config-hashes-output.txt)

- Lines 3-4, 6-8 and 10-14: the Nginx config has the hash `9df60cfe…` in the gw01 config repo, live on gw01 and live on gw02, so both gateways run the same file. gw02 also passes `nginx -t` and answers `gateway ok` on `/gateway-health` (CL-01, CL-15).
- Lines 16-17 and 19-20: the repo copy `keepalived/gw02.conf` and the live `/etc/keepalived/keepalived.conf` on gw02 have the same hash `4ab5c556…` (CL-17). The same hash is in vrrp-keepalived-output line 35.
- These hashes are the ones in `gateway/SHA256SUMS`.
- Lines 21-23: run 2 has no hash line for gw01's Keepalived config. The repo file `keepalived/gw01.conf` was made by copying the live file (line 23).

### Either gateway may hold the VIP (CL-18)

Both Keepalived configs start as `state BACKUP` with `nopreempt`. In run 2, gw01 held the VIP first ([outputs/gateway-failover-trigger-output.txt](outputs/gateway-failover-trigger-output.txt) line 5), gw02 after the failover (line 33 above), and gw01 did not take it back. The owner depends on the history, not on a fixed role.

## Limitations

- No hash of gw01's live Keepalived config in run 2; the `gateway/SHA256SUMS` line for `keepalived/gw01.conf` rests on the copy step, not on a measured hash.
- The VRRP capture was taken on gw02 only and shows gw01 advertising; the reverse direction (gw02 as master) was not captured.
- The current `ip_nonlocal_bind` value after run 2 is not verified; the evidence is the run 2 value.
- The gateway firewall was not part of this release (`nft` is not installed on the gateways).
