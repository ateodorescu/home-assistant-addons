# IPMItool server

This add-on runs [`ipmitool`](https://linux.die.net/man/1/ipmitool) inside Home Assistant and exposes it as a small HTTP service. Use it to monitor sensors and control power on IPMI-capable machines (BMCs), including when the host OS is offline.

It is designed to work with the companion [**ipmi** integration](https://github.com/ateodorescu/home-assistant-ipmi), and also includes a built-in web UI.

## About IPMI

IPMI (Intelligent Platform Management Interface) is a hardware management standard found on many servers and NAS boards (Dell iDRAC, HP iLO, Super Micro, etc.). Traffic usually uses **UDP port 623**. The add-on runs `ipmitool` as a client to your BMC IP; outbound UDP from the container reaches BMCs on the same LAN as Home Assistant.

## Installation

1. Install the add-on from this repository.
2. Start it.
3. Optional: install the [ipmi integration](https://github.com/ateodorescu/home-assistant-ipmi) for entities and automations in Home Assistant.

There is no required add-on configuration for basic use. The only option is `log_level`.

## Web UI

Open the add-on page and choose **Open Web UI** (Ingress entry `/ui`).

From the UI you can:

- Save named BMC profiles (stored on the add-on in `/data/ipmi-servers.json`)
- Fetch sensors
- Run power on / off / cycle / reset / soft shutdown
- Run a custom `ipmitool` command (connection options are filled from the form)

### Connection tips

| Setting        | Recommendation                                                                                                                                      |
| -------------- | --------------------------------------------------------------------------------------------------------------------------------------------------- |
| Interface      | Prefer **`lanplus`** (IPMI 2.0). Auto detect tries several interfaces and can be slower.                                                            |
| Privilege      | Use **ADMINISTRATOR** if your BMC user requires it.                                                                                                 |
| Extra params   | Additional `ipmitool` flags, saved with the profile. Some BMCs need an explicit cipher suite (common on Super Micro and some Intel boards: `-C 3`). |
| Firewall / ACL | Allow the **Home Assistant host IP** on the BMC’s IP access list. Your laptop IP is not enough.                                                     |

Passwords are only sent to this add-on. They are anonymized as `####` in logs and error/debug output.

### Sensor discovery (`sdr list full` fallback)

By default the add-on still runs `ipmitool … sdr list full` (same as older releases). On some BMCs — notably certain Intel M50CYP boards with ipmitool 1.8.19 — that command can segfault (signal 11), including when iterating Memory SDR records.

When `ipmitool` crashes during `sdr list full` (or it succeeds with no output), the add-on falls back to safer per-type queries (`sdr type Temperature`, `Fan`, `Voltage`, `Current`, `Power Supply`), plus `sdr type Other`, whose readings are sorted by unit (for example Intel PSU input power reported in Watts goes to power; units such as CFM are skipped). It does **not** query `sdr type Memory`. Ordinary connection failures (wrong interface, credentials or host) do not trigger the fallback. Responses keep the same `sensors` / `states` / `statuses` JSON shape; the additive capability `sdr_fallback_by_type` is advertised when present.

Optional BMC-side workaround reported for M50CYP: enable Channel 3 / cipher suite 3 under RMCP+ settings, and/or set Extra params to `-C 3` on the connection profile.

## HTTP API

The service is published on host port **9595** (`80/tcp → 9595` inside the container). Ingress uses the standard add-on port 8099.

| Path                                                                    | Purpose                  |
| ----------------------------------------------------------------------- | ------------------------ |
| `/ui`                                                                   | Web UI                   |
| `/`                                                                     | Device info + sensors    |
| `/sensors`                                                              | Sensors only             |
| `/command?params=…`                                                     | Raw `ipmitool` arguments |
| `/power_on` `/power_off` `/power_cycle` `/power_reset` `/soft_shutdown` | Chassis power helpers    |

Common query parameters: `host`, `port` (default `623`), `user`, `password`, `interface`, `kg_key`, `privilege_level`, `extra`.

You can also pass secrets with headers: `X-Ipmi-Password`, `X-Ipmi-Kg-Key`. Prefer the headers: query parameters are part of the URL, so a reverse proxy or other web server in front of the add-on may write them to its access log. The headers take precedence when both are sent. The Home Assistant IPMI integration uses the headers automatically.

### Example custom command

```text
http://HOME_ASSISTANT_IP:9595/command?params=-I%20lanplus%20-H%20BMC_IP%20-U%20ADMIN%20-P%20PASSWORD%20bmc%20info
```

That runs:

```bash
ipmitool -I lanplus -H BMC_IP -U ADMIN -P PASSWORD bmc info
```

URL-encode spaces and special characters in `params`. Responses are JSON (`success`, `output`, and related fields).

## Troubleshooting

- **Integration falls back to RMCP / connection refused on `:9595`**: confirm the add-on is **started**. From Core, use `http://localhost` or the HA host LAN IP with port **9595** (not `172.30.0.x` Core container IPs, and not port 80). Prefer **Open Web UI** (Ingress) for browser access.
- **Web UI in browser at `:9595`**: use **`http://`**, not `https://` (the add-on serves plain HTTP). Open **`/ui`** for the sensor form (browsers hitting **`/`** without BMC params are redirected there). **`/`** with `?host=...` remains the JSON API.
- **Standalone image**: same URLs — `http://HOST:9595/ui` for the Web UI. Port mapping should be `9595:80`.
- **`bind() to 0.0.0.0:8099 failed (Address in use)`** in the log (add-on **2.5.0–2.7.4** with `host_network`): host port 8099 collided with another service; update to **2.7.5+**, which uses bridge networking and keeps Ingress on container port 8099 only.
- **504 Gateway Timeout** under Ingress: the BMC call took too long (wrong interface, unreachable host, or auto-detect trying many types). Prefer a fixed `lanplus` interface.
- **Unable to establish IPMI v2 / RMCP+ session**: check username/password, privilege, cipher suite (`-C 3` / `-C 17`), and that the BMC allows the Home Assistant host IP.
- **`sdr list full` / signal 11 on Intel M50CYP**: the add-on falls back to per-type SDR queries automatically. You can also enable Channel 3 / cipher suite 3 in the BMC RMCP+ settings and set Extra params to `-C 3` ([home-assistant-ipmi#96](https://github.com/ateodorescu/home-assistant-ipmi/issues/96)).
- **Works from a laptop but not the add-on**: almost always BMC IP access control or firewall — allow the HA host address.
- **`unable to bind listening socket for address '127.0.0.1:9000'`** (older builds): host-network PHP-FPM collided with another service on TCP 9000 (often Portainer). Current builds use a Unix socket for PHP-FPM instead.

## Support

- Add-on repository: [home-assistant-addons](https://github.com/ateodorescu/home-assistant-addons)
- Companion integration: [home-assistant-ipmi](https://github.com/ateodorescu/home-assistant-ipmi)
