# Troubleshooting: gateways and VIP

Known issues for the Nginx gateways and the Keepalived VIP, each as symptom,
cause and fix. "Reproduced" means the behavior was seen in this lab. "Check
only" means the cause is known, but the failure was not triggered here.

## API answers 404 through the gateway

- **Status:** reproduced (run 2, gw01, while building the config).
- **Symptom:** the API answers `{"detail":"Not Found"}` with HTTP 404, although the same request directly to the backend works.
- **Cause:** the API serves its routes with the `/api/` prefix (`/api/whoami`). A request without that prefix gets 404. A `proxy_pass` that rewrites the path removes the prefix.
- **Check:** directly on a backend, `curl -s -o /dev/null -w "%{http_code}\n" http://10.71.1.31:8000/api/whoami` returns `200`; through the gateway, `tests/check-routing.sh` reports "/api/whoami returns 200 (prefix kept)".
- **Fix:** keep `proxy_pass http://api_pool;` without a path after the pool name, as in `gateway/nginx/ha-gateway.conf`, so the path is passed unchanged.

## `connect() failed (111: Connection refused)` or `upstream timed out ... while connecting` in the error log

- **Status:** reproduced (run 2, API stopped and packets dropped on app01).
- **Symptom:** `/var/log/nginx/error.log` on the gateway shows one of these lines for a backend address. Clients still get `200`, but with a drop the affected requests take about 2 s.
- **Cause:** `Connection refused`: the API container on that backend is stopped. `timed out ... while connecting`: packets to the backend are dropped, so Nginx waits for the 2 s connect timeout before it retries on the other backend.
- **Check:** `grep "while connecting to upstream" /var/log/nginx/error.log | tail -n 3` on the gateway; on the backend, `sudo docker compose ps` and `sudo nft list ruleset`.
- **Fix:** start the container (`sudo docker compose start api`) or remove the drop rule. Nginx tries the backend again after 10 s (`fail_timeout`).

## Nginx cannot bind the VIP

- **Status:** reproduced as a test (run 2, gw02).
- **Symptom:** a service that binds `10.71.1.20` on the gateway without the VIP fails with `Cannot assign requested address`.
- **Cause:** `net.ipv4.ip_nonlocal_bind` is 0, so only addresses present on the host can be bound.
- **Check:** `sysctl net.ipv4.ip_nonlocal_bind` shows `0`; `ip -br addr show eth0` shows whether the VIP is present.
- **Fix:** none needed for this setup: Nginx listens on port 80 on all addresses and does not bind the VIP. Do not change the sysctl.

## Both gateways claim the VIP, or the VIP does not move

- **Status:** check only. The healthy case was verified in run 2.
- **Symptom:** after a failure the VIP stays on the failed gateway, or both gateways show `10.71.1.20` on eth0.
- **Cause:** the VRRP advertisements (IP protocol 112) between the gateways do not arrive.
- **Check:** on the gateway without the VIP, `timeout 5 tcpdump -ni eth0 -c 3 ip proto 112` shows one advertisement per second from the peer (`vrid 20`); `journalctl -u keepalived --no-pager -n 5` shows the states.
- **Fix:** make sure IP protocol 112 is allowed between 10.71.1.21 and 10.71.1.22 and that `unicast_src_ip` and `unicast_peer` match the address plan.

## Client still sends to the old gateway after a failover

- **Status:** check only. In run 2 the client switched without help.
- **Symptom:** requests to the VIP fail for longer than a few seconds after the VIP moved.
- **Cause:** the client's ARP entry for the VIP still points to the MAC of the gateway that lost the VIP.
- **Check:** on the client, `ip neigh show 10.71.1.20`; compare the MAC with the MAC address shown by `ip -br link show eth0` on the gateway that holds the VIP. In run 2 the entry changed to gw02's MAC during the failover.
- **Fix:** wait a few seconds for the update from the new owner; if it stays wrong, clear the entry with `sudo ip neigh flush 10.71.1.20` on the client.
