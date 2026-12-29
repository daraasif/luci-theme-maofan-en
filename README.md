# MaoFan (OpenWrt Theme & Home Network Dashboard)

A modern, minimalist theme and home network dashboard built for **OpenWrt / ImmortalWrt / iStoreOS (23.05 / 24.10 / 25.12+ ucode LuCI)**.  
Design goals: **restraint, clarity, honest telemetry, low flash writes, and full responsiveness** — delivering a flagship-router management experience without modifying your existing network, firewall, wireless, or acceleration settings.

---

## Screenshots

### Minimalist Login Page (Bing 4K daily wallpapers + centered frosted-glass card)
![MaoFan Login](docs/images/login.jpg)

### Home Network Dashboard (Light Mode)
![MaoFan Dashboard Light](docs/images/dashboard-light.jpg)

### Home Network Dashboard (Dark Mode + collapsed 68px icon sidebar)
![MaoFan Dashboard Dark](docs/images/dashboard-dark.jpg)

### Zero-Dependency SVG Live Connection Graph (directional flow, click-to-focus drilldown)
![MaoFan SVG Connection Graph](docs/images/connections-graph.jpg)

### Live Connections Modal (grouped by client, protocol & state filters)
![MaoFan Live Connections](docs/images/connections-modal.jpg)

### Client Detail Drawer & Inline Static IP Assignment / Mobile Layout
| Client Details & Inline Static IP (integrates with Device Gateway) | Mobile Responsive Layout |
| :---: | :---: |
| <img src="docs/images/drawer-static-ip.jpg" alt="Client details and static IP assignment" width="580"> | <img src="docs/images/mobile.jpg" alt="Mobile layout" width="240"> |

---

## One-Line Install / Upgrade (Recommended)

Run a **single command** over SSH on your router to detect the latest release, verify SHA-256 checksums, install any missing core dependencies, install the package suite, and enable the MaoFan theme (upgrades preserve your existing settings):

### Option 1: Official CDN (`mao.fan`, Tencent EdgeOne)

```sh
sh -c "$(curl -fsSL https://mao.fan/openwrt/theme/install.sh || wget -qO- https://mao.fan/openwrt/theme/install.sh)"
```

### Option 2: Direct from GitHub

```sh
sh -c "$(curl -fsSL https://raw.githubusercontent.com/huladabang/luci-theme-maofan/main/install.sh || wget -qO- https://raw.githubusercontent.com/huladabang/luci-theme-maofan/main/install.sh)"
```

### Common Options

```sh
# Install/upgrade only, without switching the active theme
curl -fsSL https://mao.fan/openwrt/theme/install.sh | sh -s -- --no-enable

# Install a specific version
curl -fsSL https://mao.fan/openwrt/theme/install.sh | sh -s -- --version 1.3.1

# Use a custom GitHub mirror prefix (defaults to mao.fan CDN, falls back to GitHub direct)
MIRROR="https://your-mirror.example.com/" sh -c "$(curl -fsSL https://mao.fan/openwrt/theme/install.sh)"

# Safe uninstall (restores Argon / Bootstrap, leaves all network config untouched)
curl -fsSL https://mao.fan/openwrt/theme/install.sh | sh -s -- --uninstall
```

---

## Compatibility

| Firmware / Version | Package Manager | Status | Notes |
| --- | :---: | :---: | --- |
| **OpenWrt 24.10** | `opkg` | Fully Supported | Recommended, native `opkg` install |
| **ImmortalWrt 24.10 / SNAPSHOT** | `opkg` | Fully Supported | Primary hardware verification target |
| **OpenWrt / ImmortalWrt 23.05** | `opkg` | Supported | Requires ucode LuCI (default on 23.05) |
| **OpenWrt 25.12+ / Main** | `apk` | Compatible | Installer automatically uses `apk` compatibility mode and manifest tracking |
| **iStoreOS (based on 23.05 / 24.10)** | `opkg` | Supported | Preserves iStore sidebar entry and native menus |
| OpenWrt 21.02 / 22.03 / legacy Lua LEDE | `opkg` | Unsupported | Requires modern ucode template LuCI |

> **Zero extra dependencies out of the box**: Total footprint is under 0.5 MB. Includes a ~60 KB static pure-C `maofan-stun` binary (zero shared library dependencies across architectures, avoiding `ucode-mod-socket` conflicts). Without `nlbwmon`, it automatically uses kernel `nf_conntrack_acct` for per-device live speeds and Today / 7-Day totals (when `nlbwmon` is installed, it prefers `nlbwmon` with monthly totals).

---

## Manual Installation & Source Build

### Manual `.ipk` Installation

Download the three architecture-independent packages from [Releases](https://github.com/huladabang/luci-theme-maofan/releases) and upload them to `/tmp/` on your router:

```sh
opkg install /tmp/maofan-data_*.ipk /tmp/luci-app-maofan_*.ipk /tmp/luci-theme-maofan_*.ipk
uci set luci.main.mediaurlbase='/luci-static/maofan'
uci commit luci
```

> **Upgrade Note**: Run `opkg install` directly to upgrade. Do **not** use `--force-reinstall` on `luci-theme-maofan` (it triggers the uninstall script and resets the default theme back to Bootstrap).

### Firmware Source Integration

Copy the directories under `packages/` into `package/maofan/` in your OpenWrt source tree, then select in `make menuconfig`:

```text
CONFIG_PACKAGE_maofan-data=y
CONFIG_PACKAGE_maofan-stun=y
CONFIG_PACKAGE_luci-app-maofan=y
CONFIG_PACKAGE_luci-theme-maofan=y
CONFIG_PACKAGE_nlbwmon=y
```

### Local Packaging & Tests

```sh
python3 scripts/build-ipk.py
python3 scripts/check-js.py
node --test tests/core.test.mjs
python3 tests/check_packages.py
```

---

## Key Features

- **Minimalist Theme Shell (`luci-theme-maofan`)**
  - **Follows system light/dark preference by default**, with a clean two-button toggle (clicking the side matching your system restores Auto mode). Supports a **collapsed 68px desktop icon sidebar** and unifies native LuCI pages (pill tabs, rounded cards, borderless tables, iOS-style toggle switches, and responsive mobile stacking).
  - Full-screen wallpaper login page with a centered frosted-glass card: local custom directory → in-memory cached Bing daily 4K wallpapers (1080p fallback) → 4 built-in zero-size fluid gradients so it opens instantly offline.
  - Pure SVG wordmark and cat badge; automatically reads your firmware distro name or supports a custom UCI `brand_title`.

- **Home Network Dashboard (`luci-app-maofan`)**
  - **Live KPIs**: Download (warm orange) / Upload (cyan-blue) live speeds, connections bar (click to open the **Live Connections Monitor** with both a **zero-dependency SVG connection flow graph** and **connections list**, directional flow animation, click-to-focus drilldown, per-client grouping, and protocol/state filters), and **RFC 5780 dual-socket STUN NAT detection** (via bundled static C `maofan-stun`, Fake-IP bypass, color-coded Public IP / NAT1–NAT4 tiers, and a quick link to `mao.fan/mynat`).
  - **Traffic Trends & Internet Info**: Switch inline between **15-minute live curve / Today 24h / Last 7 days** smooth charts. Displays PPPoE/DHCP status, WAN/public IPv4, default gateway, ICMP gateway latency pill, DNS server pills, and **WAN public IPv6 address & PD prefix (click to copy)** while automatically hiding unplugged hot-swap USB backup WANs.
  - **Automatic Bypass Router Support**: When no WAN link is up (single-arm / bypass router), automatically falls back to the `lan` uplink for live speeds, connections, internet info, gateway latency, and NAT checks instead of falsely reporting "WAN Disconnected".
  - **Clients & Client Detail Drawer**: Clearly separates **Online / Offline** clients (3-second per-device live speeds, debounced sorting, and Wi-Fi band filtering; uses `nlbwmon` when available, otherwise falls back to kernel `conntrack`). Click any device to inspect live speed and 7-day bar charts, Wi-Fi 4/5/6/7 link rate and signal rating, edit name/icon/access type, and **assign/remove static IPs inline** (automatically integrates with [luci-app-device-gateway](https://github.com/huladabang/luci-app-device-gateway) when installed, or native `dhcp` otherwise).
  - **Hardware & Physical Ports**: CPU / Memory / Storage / dual CPU+Wi-Fi temperature gauges (supports ARM / Intel / AMD `k10temp`), offload (SW/HW flow offloading, MediaTek HNAT, SFE, TurboACC) / congestion control / Full Cone status tiles, Wi-Fi overview, and a full-width bottom RJ45 / SFP+ / USB port panel (supports DSA, swconfig, custom `br-lan` remapping, and multi-port soft routers).
  - **Backup/Restore & Online Upgrade**: Settings modal supports **one-click JSON export/restore** (theme settings + custom device records). Checks silently every 24 hours (`https://api.github.com/repos/daraasif/luci-theme-maofan-en/releases/latest` by default, also compatible with GitHub Releases API) and supports **one-click online upgrades** with mandatory `SHA256SUMS.txt` verification, live progress log, and `opkg`/`apk` support, plus SSH command fallback.

- **Low-Overhead Collector (`maofan-data`)**
  - Pure `ucode` `procd` daemon (`maofan-collector`). Live curves and wallpaper caches live in `/tmp` RAM disk; daily totals flush atomically at low frequency (every 6 hours / day rollover / exit) to protect router flash.

---

## Optional Configuration (`/etc/config/maofan`)

```uci
config main 'main'
	option brand_title ''                                       # Leave empty to auto-read firmware name, e.g. 'MaoWrt'
	option nav_layout 'side'                                    # Navigation layout: side (sidebar) / top (top bar)
	option temp_layout 'grid'                                   # Temperature layout: grid (side-by-side) / stack (aligned)
	option stun_host 'stun6.gou.fan'                            # STUN server host
	option stun_port '3478'
	option wan 'auto'                                           # Uplink: auto (single/multi-WAN, falls back to lan on bypass routers), interface name, or CSV like 'wan1,wan2'
	option wifi_query 'auto'                                    # Wireless query mode: auto (switches to CLI on Wi-Fi 7 mld-*) / ubus / cli
	option collector '1'                                        # Enable background RAM collector
	option auto_nat '1'                                         # Auto-test NAT on boot / reconnect / IP change / every 12h
	option interval '3'                                         # Sampling interval (seconds)
	option history_minutes '15'                                 # Live chart retention window (minutes)
	option wallpaper_mode 'bing'                                # Login wallpaper: bing / local / gradient / custom
	option wallpaper_url ''                                     # Image API URL when wallpaper_mode='custom'
	option update_check '1'                                     # Silent 24h update check in browser (0 to disable)
	option update_url 'https://api.github.com/repos/daraasif/luci-theme-maofan-en/releases/latest'
```

- **Local custom login wallpapers**: Drop `.jpg` / `.jpeg` / `.png` / `.webp` files into `/www/luci-static/maofan/background/` on your router and the login page will automatically cycle through them first.

---

## FAQ

- **Why are WAN speeds low or per-device stats inaccurate when hardware flow offloading (`flow_offloading_hw`), SFE, or TurboACC is enabled?**
  - Hardware flow offloading (e.g. MT7986 PPE/WED) and SFE fast paths bypass `pppoe-wan` / distort `nf_conntrack` byte counters at the kernel level. For accurate live speeds and per-device stats, disable hardware offloading (use software offloading or off) and install `nlbwmon`.
- **LuCI disconnects frequently on GL.iNet or other Wi-Fi 7 MLO devices?**
  - Older `rpcd-mod-iwinfo` builds can segfault when querying `mld-*` interfaces. Since `v1.2.0`, `wifi_query='auto'` automatically switches to the standalone `/usr/bin/iwinfo` CLI; if your firmware uses non-standard interface names, run `uci set maofan.main.wifi_query='cli' && uci commit maofan && /etc/init.d/maofan-collector restart`.
- **Client download speed shows 0 on a bypass router running eBPF / tproxy proxies (e.g. dae / honk-core)?**
  - Some eBPF data-plane proxies return traffic directly to clients, bypassing kernel `conntrack` and `netfilter` counters, so per-device download speed may read 0 while top-level NIC live charts remain accurate.

---

## Support

MaoFan is free and open source under Apache-2.0. If you find it useful, please give it a **Star** or buy the author a coffee to support testing on more devices and firmware:

- ☕ **Donate (WeChat / Alipay)**: https://mao.fan/fadian

---

## License & Acknowledgments

- Licensed under [Apache-2.0](LICENSE).
- Retains OpenWrt's `luci-theme-bootstrap` compatibility styles and attribution (from `openwrt/luci`, `openwrt-24.10` branch); see [NOTICE](NOTICE).

---

## Contributors

Thanks to everyone who contributed PRs, hardware testing, and feedback!

<a href="https://github.com/huladabang/luci-theme-maofan/graphs/contributors">
  <img src="https://contrib.rocks/image?repo=huladabang/luci-theme-maofan" alt="Contributors" />
</a>

---

## Star History

<a href="https://www.star-history.com/#huladabang/luci-theme-maofan&Date">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="https://api.star-history.com/svg?repos=huladabang/luci-theme-maofan&type=Date&theme=dark" />
    <source media="(prefers-color-scheme: light)" srcset="https://api.star-history.com/svg?repos=huladabang/luci-theme-maofan&type=Date" />
    <img alt="Star History Chart" src="https://api.star-history.com/svg?repos=huladabang/luci-theme-maofan&type=Date" />
  </picture>
</a>
