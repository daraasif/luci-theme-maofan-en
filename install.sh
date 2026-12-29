#!/bin/sh
# MaoFan OpenWrt / ImmortalWrt one-line install, upgrade, and uninstall script
# Compatible with OpenWrt / ImmortalWrt / iStoreOS 23.05 / 24.10 (opkg) and 25.12+ (apk)
# Project home: https://github.com/daraasif/luci-theme-maofan-en

set -eu

REPO="daraasif/luci-theme-maofan-en"
DEFAULT_VER="1.3.5"
DEFAULT_REL="r1"
META_URL=""
API_URL="https://api.github.com/repos/${REPO}/releases/latest"
MANIFEST_FILE="/etc/maofan/installed-files.list"

ACTION="install"
REQ_VER=""
CUSTOM_MIRROR="${MIRROR:-}"
AUTO_ENABLE=1
TMP_DIR=""

log()  { printf '[MaoFan] %s\n' "$*"; }
warn() { printf '[MaoFan] Warning: %s\n' "$*" >&2; }
die()  { printf '[MaoFan] Error: %s\n' "$*" >&2; exit 1; }

cleanup() {
	[ -n "${TMP_DIR:-}" ] && [ -d "$TMP_DIR" ] && rm -rf "$TMP_DIR"
	return 0
}
trap cleanup EXIT INT TERM

usage() {
	cat <<'EOF'
MaoFan OpenWrt Theme & Dashboard Installer

Usage:
  sh install.sh [options]

Options:
  --version <ver>    Install a specific version (e.g. 1.1.0; defaults to latest)
  --mirror <prefix>  Custom GitHub download mirror prefix (defaults to ghproxy, then direct)
  --no-enable        Install/upgrade only without switching the active LuCI theme
  --uninstall        Uninstall MaoFan packages and restore default theme (keeps network config)
  -h, --help         Show this help message
EOF
}

while [ "$#" -gt 0 ]; do
	case "$1" in
		--version)
			[ "$#" -ge 2 ] || die "--version requires a value"
			REQ_VER="$2"
			shift 2
			;;
		--mirror)
			[ "$#" -ge 2 ] || die "--mirror requires a value"
			CUSTOM_MIRROR="$2"
			shift 2
			;;
		--no-enable)
			AUTO_ENABLE=0
			shift
			;;
		--uninstall)
			ACTION="uninstall"
			shift
			;;
		-h|--help)
			usage
			exit 0
			;;
		*)
			die "Unknown option: $1 (use --help for usage)"
			;;
	esac
done

# Basic environment checks
[ "$(id -u)" -eq 0 ] || die "Please run this script as root on an OpenWrt router"
[ -f /etc/openwrt_release ] || [ -d /usr/lib/lua/luci ] || [ -d /usr/share/ucode/luci ] || \
	die "OpenWrt / ImmortalWrt environment not detected; run this via router SSH"

# Pick download tool
FETCH_TOOL=""
if command -v curl >/dev/null 2>&1; then
	FETCH_TOOL="curl"
elif command -v uclient-fetch >/dev/null 2>&1; then
	FETCH_TOOL="uclient-fetch"
elif command -v wget >/dev/null 2>&1; then
	FETCH_TOOL="wget"
fi

fetch_to_file() {
	url="$1"
	dest="$2"
	timeout="${3:-15}"
	case "$FETCH_TOOL" in
		curl)
			curl -fsSL --connect-timeout 5 --max-time "$timeout" -o "$dest" "$url" >/dev/null 2>&1
			;;
		uclient-fetch)
			uclient-fetch -q -T "$timeout" -O "$dest" "$url" >/dev/null 2>&1
			;;
		wget)
			wget -q -T "$timeout" -O "$dest" "$url" >/dev/null 2>&1
			;;
		*)
			return 1
			;;
	esac
}

fetch_text() {
	url="$1"
	timeout="${2:-8}"
	case "$FETCH_TOOL" in
		curl)
			curl -fsSL --connect-timeout 5 --max-time "$timeout" "$url" 2>/dev/null
			;;
		uclient-fetch)
			uclient-fetch -q -T "$timeout" -O - "$url" 2>/dev/null
			;;
		wget)
			wget -q -T "$timeout" -O - "$url" 2>/dev/null
			;;
		*)
			return 1
			;;
	esac
}

# Detect package manager: prefer populated database (supports opkg, apk, and dual-manager builds)
PKG_MGR=""
if command -v apk >/dev/null 2>&1 && [ -s /lib/apk/db/installed ]; then
	PKG_MGR="apk"
elif command -v opkg >/dev/null 2>&1 && [ -s /usr/lib/opkg/status ]; then
	PKG_MGR="opkg"
elif command -v apk >/dev/null 2>&1; then
	PKG_MGR="apk"
elif command -v opkg >/dev/null 2>&1; then
	PKG_MGR="opkg"
else
	PKG_MGR="unpack"
fi

# Uninstall
do_uninstall() {
	log "Uninstalling MaoFan theme and dashboard..."
	if command -v uci >/dev/null 2>&1; then
		cur_theme="$(uci -q get luci.main.mediaurlbase || true)"
		if [ "$cur_theme" = "/luci-static/maofan" ]; then
			if [ -d /www/luci-static/argon ]; then
				uci set luci.main.mediaurlbase='/luci-static/argon'
				log "Restored theme to Argon"
			else
				uci set luci.main.mediaurlbase='/luci-static/bootstrap'
				log "Restored theme to Bootstrap"
			fi
		fi
		uci -q delete luci.themes.Maofan || true
		uci commit luci >/dev/null 2>&1 || true
	fi

	[ -x /etc/init.d/maofan-collector ] && /etc/init.d/maofan-collector stop >/dev/null 2>&1 || true
	[ -x /etc/init.d/maofan-collector ] && /etc/init.d/maofan-collector disable >/dev/null 2>&1 || true
	if [ -x /etc/init.d/maofan-screen ]; then
		/etc/init.d/maofan-screen stop >/dev/null 2>&1 || true
		/etc/init.d/maofan-screen disable >/dev/null 2>&1 || true
		log "Stopped the MaoFan secondary screen and restored the stock screen"
	fi

	if command -v opkg >/dev/null 2>&1; then
		opkg remove maofan-screen luci-theme-maofan luci-app-maofan maofan-data >/dev/null 2>&1 || true
	fi

	if [ -f "$MANIFEST_FILE" ]; then
		while IFS= read -r fpath; do
			[ -n "$fpath" ] || continue
			case "$fpath" in
				/etc/config/maofan|/etc/config/maofan_screen) continue ;;
			esac
			rm -f "$fpath" 2>/dev/null || true
		done < "$MANIFEST_FILE"
		rm -f "$MANIFEST_FILE"
	fi

	rm -rf /usr/libexec/maofan-stun /usr/libexec/maofan-screen /etc/init.d/maofan-screen /tmp/maofan-history.json /tmp/maofan-history.json.new /tmp/maofan-nat.json /tmp/maofan-wallpapers.json /tmp/luci-indexcache* /tmp/luci-modulecache
	[ -x /etc/init.d/rpcd ] && /etc/init.d/rpcd reload >/dev/null 2>&1 || true
	log "Uninstall complete (/etc/config/maofan and all network settings were preserved)."
	exit 0
}

[ "$ACTION" = "uninstall" ] && do_uninstall

[ -n "$FETCH_TOOL" ] || die "Neither curl, uclient-fetch, nor wget found; cannot download packages"

# Require ucode LuCI template engine (OpenWrt 23.05+, not legacy 21.02/22.03 Lua LuCI)
if [ ! -d /usr/share/ucode/luci/template ]; then
	die "Legacy Lua LuCI detected (/usr/share/ucode/luci/template not found), such as OpenWrt 21.02/22.03. MaoFan requires ucode LuCI on OpenWrt / ImmortalWrt 23.05 / 24.10 / 25.12+."
fi

# Check free storage (require at least 300 KB)
avail_kb="$(df -k /overlay 2>/dev/null | awk 'NR==2 {print $4}')"
if [ -z "$avail_kb" ]; then
	avail_kb="$(df -k / 2>/dev/null | awk 'NR==2 {print $4}')"
fi
if [ -n "$avail_kb" ] && [ "$avail_kb" -lt 300 ] 2>/dev/null; then
	die "Insufficient free storage (~${avail_kb} KB available, at least 300 KB required)"
fi

# Resolve version
detect_latest_version() {
	raw="$(fetch_text "$META_URL" 5 || true)"
	ver="$(printf '%s' "$raw" | sed -n 's/.*"version"[[:space:]]*:[[:space:]]*"v\{0,1\}\([0-9][0-9.]*\)".*/\1/p' | head -n 1)"
	if [ -n "$ver" ]; then
		printf '%s\n' "$ver"
		return 0
	fi
	raw="$(fetch_text "$API_URL" 6 || true)"
	ver="$(printf '%s' "$raw" | sed -n 's/.*"tag_name"[[:space:]]*:[[:space:]]*"v\{0,1\}\([0-9][0-9.]*\)".*/\1/p' | head -n 1)"
	if [ -n "$ver" ]; then
		printf '%s\n' "$ver"
		return 0
	fi
	printf '%s\n' "$DEFAULT_VER"
}

if [ -n "$REQ_VER" ]; then
	VERSION="$(printf '%s' "$REQ_VER" | sed 's/^[vV]//')"
else
	log "Checking latest version..."
	VERSION="$(detect_latest_version)"
fi

case "$VERSION" in
	*-r*)
		PKG_VER="$VERSION"
		TAG_VER="v$(printf '%s' "$VERSION" | sed 's/-r[0-9]*$//')"
		;;
	*)
		PKG_VER="${VERSION}-${DEFAULT_REL}"
		TAG_VER="v${VERSION}"
		;;
esac

log "Installing MaoFan ${PKG_VER} (package manager: ${PKG_MGR}, downloader: ${FETCH_TOOL})"

TMP_DIR="$(mktemp -d /tmp/maofan-install.XXXXXX)"
BASE_URL="https://github.com/${REPO}/releases/download/${TAG_VER}"
CDN_BASE="https://mao.fan/openwrt/theme/releases/${TAG_VER}"
PREFERRED_CHANNEL=""

channel_url() {
	ch="$1"
	fname="$2"
	case "$ch" in
		custom)
			m_prefix="$(printf '%s' "$CUSTOM_MIRROR" | sed 's:/*$::')"
			printf '%s/%s/%s' "$m_prefix" "$BASE_URL" "$fname"
			;;
		maofan)  printf '%s/%s' "$CDN_BASE" "$fname" ;;
		ghproxy) printf 'https://gh-proxy.com/%s/%s' "$BASE_URL" "$fname" ;;
		direct)  printf '%s/%s' "$BASE_URL" "$fname" ;;
		*)       return 1 ;;
	esac
}

channel_label() {
	case "$1" in
		custom)  printf '%s' "$CUSTOM_MIRROR" ;;
		maofan)  printf 'mao.fan CDN' ;;
		ghproxy) printf 'gh-proxy.com mirror' ;;
		direct)  printf 'GitHub direct' ;;
		*)       printf '%s' "$1" ;;
	esac
}

download_asset() {
	fname="$1"
	dest="$TMP_DIR/$fname"
	if [ -n "$CUSTOM_MIRROR" ]; then
		base_order="custom ghproxy direct"
	else
		base_order="ghproxy direct"
	fi
	order="$base_order"
	if [ -n "$PREFERRED_CHANNEL" ]; then
		order="$PREFERRED_CHANNEL $base_order"
	fi
	tried=""
	for ch in $order; do
		case " $tried " in
			*" $ch "*) continue ;;
		esac
		tried="$tried $ch"
		try_url="$(channel_url "$ch" "$fname")" || continue
		rm -f "$dest"
		if fetch_to_file "$try_url" "$dest" 15 && [ -s "$dest" ]; then
			if [ "$PREFERRED_CHANNEL" != "$ch" ]; then
				PREFERRED_CHANNEL="$ch"
				log "Using download source: $(channel_label "$ch")"
			fi
			return 0
		fi
	done
	return 1
}

PKG1="maofan-data_${PKG_VER}_all.ipk"
PKG2="luci-app-maofan_${PKG_VER}_all.ipk"
PKG3="luci-theme-maofan_${PKG_VER}_all.ipk"
PKG_SCREEN="maofan-screen_${PKG_VER}_aarch64.ipk"

detect_screen_support() {
	case "$(uname -m 2>/dev/null || true)" in
		aarch64|arm64) ;;
		*) return 1 ;;
	esac
	[ -c /dev/fb0 ] || return 1
	[ "$(cat /sys/class/graphics/fb0/virtual_size 2>/dev/null || true)" = "172,320" ] || return 1
	[ "$(cat /sys/class/graphics/fb0/bits_per_pixel 2>/dev/null || true)" = "16" ] || return 1
	return 0
}

detect_stun_arch() {
	m="$(uname -m 2>/dev/null || true)"
	darch="$(sed -n "s/^DISTRIB_ARCH=['\"]*\\([^'\"]*\\)['\"]*/\\1/p" /etc/openwrt_release 2>/dev/null | head -n 1 || true)"
	case "$m" in
		aarch64|arm64) echo "linux-arm64" ;;
		x86_64|amd64)  echo "linux-amd64" ;;
		i386|i686)     echo "linux-386" ;;
		armv7*|armv6*) echo "linux-armv7" ;;
		riscv64)       echo "linux-riscv64" ;;
		mips*)
			case "$darch" in
				mipsel*) echo "linux-mipsel" ;;
				mips_*)  echo "linux-mips" ;;
				*)
					ei="$(dd if=/bin/sh bs=1 skip=5 count=1 2>/dev/null | od -An -tx1 2>/dev/null | tr -d ' \n' || true)"
					if [ "$ei" = "01" ]; then echo "linux-mipsel"; else echo "linux-mips"; fi
					;;
			esac
			;;
		*) echo "" ;;
	esac
}

STUN_ARCH="$(detect_stun_arch)"
STUN_ASSET=""
if [ -n "$STUN_ARCH" ]; then
	STUN_ASSET="maofan-stun-${STUN_ARCH}"
fi

for f in "$PKG1" "$PKG2" "$PKG3"; do
	log "Downloading ${f}..."
	download_asset "$f" || die "Failed to download ${f}; check network connectivity or set MIRROR"
done

STUN_DOWNLOADED=0
if [ -n "$STUN_ASSET" ]; then
	log "Downloading bundled STUN probe ${STUN_ASSET} (~60 KB, zero dependencies)..."
	if download_asset "$STUN_ASSET"; then
		STUN_DOWNLOADED=1
	else
		warn "Failed to download ${STUN_ASSET}; will fall back to system ucode-mod-socket if present"
	fi
fi

SCREEN_SUPPORTED=0
SCREEN_DOWNLOADED=0
if detect_screen_support; then
	SCREEN_SUPPORTED=1
	log "Detected 172x320 1.47-inch secondary screen hardware, downloading ${PKG_SCREEN} (~155 KB)..."
	if download_asset "$PKG_SCREEN"; then
		SCREEN_DOWNLOADED=1
	else
		warn "Failed to download ${PKG_SCREEN}, skipping secondary-screen component (you can install it later from Settings)"
	fi
fi

# Optional SHA-256 verification (only for files downloaded in this run)
if command -v sha256sum >/dev/null 2>&1 && download_asset "SHA256SUMS.txt"; then
	log "Verifying package SHA-256 checksums..."
	: > "$TMP_DIR/verify.sums"
	for f in "$PKG1" "$PKG2" "$PKG3"; do
		grep "  ${f}\$" "$TMP_DIR/SHA256SUMS.txt" >> "$TMP_DIR/verify.sums" || true
	done
	if [ "$STUN_DOWNLOADED" -eq 1 ]; then
		grep "  ${STUN_ASSET}\$" "$TMP_DIR/SHA256SUMS.txt" >> "$TMP_DIR/verify.sums" || true
	fi
	if [ "$SCREEN_DOWNLOADED" -eq 1 ]; then
		if grep "  ${PKG_SCREEN}\$" "$TMP_DIR/SHA256SUMS.txt" >> "$TMP_DIR/verify.sums" 2>/dev/null; then
			:
		else
			warn "SHA256SUMS.txt has no entry for ${PKG_SCREEN}; skipped secondary-screen install"
			SCREEN_DOWNLOADED=0
		fi
	fi
	if [ -s "$TMP_DIR/verify.sums" ]; then
		(cd "$TMP_DIR" && sha256sum -c verify.sums >/dev/null 2>&1) || \
			die "Package SHA-256 verification failed; aborting"
	fi
elif [ "$SCREEN_DOWNLOADED" -eq 1 ]; then
	warn "Cannot verify the secondary-screen component SHA256; skipping it, retry later from Settings"
	SCREEN_DOWNLOADED=0
fi

# Probe runtime core dependencies (ucode + fs/ubus/uci + rpcd, bundled with LuCI)
MISSING_DEPS=""
check_runtime_deps() {
	MISSING_DEPS=""
	if ! command -v ucode >/dev/null 2>&1; then
		MISSING_DEPS="ucode ucode-mod-fs ucode-mod-ubus ucode-mod-uci"
	else
		ucode -e "require('fs')" >/dev/null 2>&1 || MISSING_DEPS="$MISSING_DEPS ucode-mod-fs"
		ucode -e "require('ubus')" >/dev/null 2>&1 || MISSING_DEPS="$MISSING_DEPS ucode-mod-ubus"
		ucode -e "require('uci')" >/dev/null 2>&1 || MISSING_DEPS="$MISSING_DEPS ucode-mod-uci"
	fi
	if ! command -v rpcd >/dev/null 2>&1 && [ ! -x /sbin/rpcd ] && [ ! -x /etc/init.d/rpcd ]; then
		MISSING_DEPS="$MISSING_DEPS rpcd"
	fi
	MISSING_DEPS="$(printf '%s' "$MISSING_DEPS" | sed 's/^ *//')"
}

ensure_deps() {
	check_runtime_deps

	# Remove broken/mismatched ucode-mod-socket leftover (common on SNAPSHOT builds)
	if [ -f /usr/lib/ucode/socket.so ] && ! ucode -e "require('socket')" >/dev/null 2>&1; then
		warn "Detected incompatible ucode-mod-socket package; removing it..."
		if [ "$PKG_MGR" = "apk" ]; then
			apk del ucode-mod-socket >/dev/null 2>&1 || true
		elif [ "$PKG_MGR" = "opkg" ]; then
			opkg remove ucode-mod-socket >/dev/null 2>&1 || true
		fi
	fi

	[ -z "$MISSING_DEPS" ] && return 0

	case "$PKG_MGR" in
		opkg)
			opkg update >/dev/null 2>&1 || warn "opkg update failed; trying direct dependency install"
			log "Installing missing core dependencies via opkg: ${MISSING_DEPS}..."
			# shellcheck disable=SC2086
			opkg install $MISSING_DEPS || die "Failed to install required dependencies: ${MISSING_DEPS} (check feeds or install manually)"
			;;
		apk)
			apk update >/dev/null 2>&1 || warn "apk update failed; trying direct dependency install"
			log "Installing missing core dependencies via apk: ${MISSING_DEPS}..."
			# shellcheck disable=SC2086
			apk add $MISSING_DEPS || die "Failed to install required dependencies: ${MISSING_DEPS} (check feeds or install manually)"
			;;
		*)
			die "Missing required runtime packages: ${MISSING_DEPS}, and no package manager was found"
			;;
	esac
}

install_stun_bin() {
	[ "$STUN_DOWNLOADED" -eq 1 ] || return 0
	chmod 0755 "$TMP_DIR/$STUN_ASSET" 2>/dev/null || return 0
	if "$TMP_DIR/$STUN_ASSET" -V >/dev/null 2>&1; then
		mkdir -p /usr/libexec
		cp -f "$TMP_DIR/$STUN_ASSET" /usr/libexec/maofan-stun.new
		chmod 0755 /usr/libexec/maofan-stun.new
		mv -f /usr/libexec/maofan-stun.new /usr/libexec/maofan-stun
		log "Installed bundled STUN tool (/usr/libexec/maofan-stun, ${STUN_ARCH})"
	else
		warn "${STUN_ASSET} is incompatible with this CPU architecture; skipping"
	fi
}

install_via_unpack() {
	log "Installing packages via compatibility unpack mode (${PKG_MGR})..."
	mkdir -p /etc/maofan "$TMP_DIR/unpack"
	had_cfg=0
	[ -f /etc/config/maofan ] && had_cfg=1
	[ "$had_cfg" -eq 1 ] && cp -p /etc/config/maofan "$TMP_DIR/maofan.cfg.bak"

	: > "$TMP_DIR/manifest.raw"
	for pkgfile in "$PKG1" "$PKG2" "$PKG3"; do
		pdir="$TMP_DIR/unpack/${pkgfile%.ipk}"
		mkdir -p "$pdir"
		tar -xzf "$TMP_DIR/$pkgfile" -C "$pdir" || die "Failed to extract ${pkgfile}"
		[ -f "$pdir/data.tar.gz" ] || die "Invalid package ${pkgfile} (missing data.tar.gz)"
		tar -tzf "$pdir/data.tar.gz" | sed -n 's:^\./:/:p' >> "$TMP_DIR/manifest.raw" || true
		tar -xzf "$pdir/data.tar.gz" -C / || die "Failed to unpack ${pkgfile} files"
	done

	if [ "$had_cfg" -eq 1 ]; then
		mv -f "$TMP_DIR/maofan.cfg.bak" /etc/config/maofan
	fi

	: > "$TMP_DIR/manifest.new"
	while IFS= read -r fpath; do
		[ -n "$fpath" ] || continue
		if [ -f "$fpath" ] || [ -L "$fpath" ]; then
			printf '%s\n' "$fpath" >> "$TMP_DIR/manifest.new"
		fi
	done < "$TMP_DIR/manifest.raw"
	sort -u "$TMP_DIR/manifest.new" > "$MANIFEST_FILE"

	[ -x /etc/uci-defaults/30-luci-theme-maofan ] && /etc/uci-defaults/30-luci-theme-maofan || true
	[ -x /etc/init.d/maofan-collector ] && /etc/init.d/maofan-collector enable >/dev/null 2>&1 || true
	[ -x /etc/init.d/maofan-collector ] && /etc/init.d/maofan-collector restart >/dev/null 2>&1 || true
	# Touch package database timestamp so LuCI refreshes static asset ?v= cache busting
	[ -f /lib/apk/db/installed ] && touch /lib/apk/db/installed 2>/dev/null || true
	[ -f /usr/lib/opkg/status ] && touch /usr/lib/opkg/status 2>/dev/null || true
}

install_via_opkg() {
	log "Installing packages via opkg..."
	# Never use --force-reinstall; it triggers the old theme postrm and resets the active theme
	if opkg install "$TMP_DIR/$PKG1" "$TMP_DIR/$PKG2" "$TMP_DIR/$PKG3"; then
		return 0
	fi
	warn "Standard opkg install failed (common on SNAPSHOT/custom feeds); runtime deps verified, retrying with --nodeps..."
	if opkg install --nodeps "$TMP_DIR/$PKG1" "$TMP_DIR/$PKG2" "$TMP_DIR/$PKG3"; then
		return 0
	fi
	warn "opkg --nodeps failed; falling back to compatibility unpack mode..."
	install_via_unpack
}

install_screen_unpack() {
	log "Installing secondary-screen component via compatibility unpack mode (${PKG_SCREEN})..."
	mkdir -p /etc/maofan "$TMP_DIR/unpack_screen"
	had_sc_cfg=0
	[ -f /etc/config/maofan_screen ] && had_sc_cfg=1
	[ "$had_sc_cfg" -eq 1 ] && cp -p /etc/config/maofan_screen "$TMP_DIR/maofan_screen.cfg.bak"

	# Stop running daemon before overwriting ELF binary to avoid ETXTBSY
	if [ -x /etc/init.d/maofan-screen ]; then
		MAOFAN_SCREEN_RESTARTING=1 /etc/init.d/maofan-screen stop >/dev/null 2>&1 || true
	fi

	tar -xzf "$TMP_DIR/$PKG_SCREEN" -C "$TMP_DIR/unpack_screen" || return 1
	[ -f "$TMP_DIR/unpack_screen/data.tar.gz" ] || return 1
	: > "$TMP_DIR/screen_manifest.raw"
	tar -tzf "$TMP_DIR/unpack_screen/data.tar.gz" | sed -n 's:^\./:/:p' >> "$TMP_DIR/screen_manifest.raw" || true
	tar -xzf "$TMP_DIR/unpack_screen/data.tar.gz" -C / || return 1

	if [ "$had_sc_cfg" -eq 1 ]; then
		mv -f "$TMP_DIR/maofan_screen.cfg.bak" /etc/config/maofan_screen
	fi

	if [ -f "$MANIFEST_FILE" ] && [ -s "$TMP_DIR/screen_manifest.raw" ]; then
		: > "$TMP_DIR/screen_manifest.files"
		while IFS= read -r fpath; do
			[ -n "$fpath" ] || continue
			if [ -f "$fpath" ] || [ -L "$fpath" ]; then
				printf '%s\n' "$fpath" >> "$TMP_DIR/screen_manifest.files"
			fi
		done < "$TMP_DIR/screen_manifest.raw"
		cat "$MANIFEST_FILE" "$TMP_DIR/screen_manifest.files" | sort -u > "$TMP_DIR/manifest.merged"
		mv -f "$TMP_DIR/manifest.merged" "$MANIFEST_FILE"
	fi
	return 0
}

ensure_screen_service() {
	[ -x /etc/init.d/maofan-screen ] || return 0
	sc_en="$(uci -q get maofan_screen.main.enabled 2>/dev/null || echo 1)"
	if [ "$sc_en" != "0" ]; then
		/etc/init.d/maofan-screen enable >/dev/null 2>&1 || true
		/etc/init.d/maofan-screen restart >/dev/null 2>&1 || true
	fi
}

install_screen_pkg() {
	[ "$SCREEN_DOWNLOADED" -eq 1 ] || return 0
	if [ "$PKG_MGR" = "opkg" ]; then
		if [ -x /etc/init.d/maofan-screen ]; then
			MAOFAN_SCREEN_RESTARTING=1 /etc/init.d/maofan-screen stop >/dev/null 2>&1 || true
		fi
		if opkg install "$TMP_DIR/$PKG_SCREEN"; then
			ensure_screen_service
			log "Installed and started the MaoFan secondary-screen component via opkg"
			return 0
		fi
		if opkg install --nodeps "$TMP_DIR/$PKG_SCREEN"; then
			ensure_screen_service
			log "Installed and started the MaoFan secondary-screen component via opkg (--nodeps)"
			return 0
		fi
		warn "opkg could not install the secondary-screen package; falling back to compatibility unpack mode..."
	fi
	if install_screen_unpack; then
		ensure_screen_service
		log "Installed and started the MaoFan secondary-screen component (toggle it or restore the stock screen in Settings)"
	else
		warn "Secondary-screen component install failed (theme and dashboard are unaffected)"
	fi
}

ensure_deps
if [ "$PKG_MGR" = "opkg" ]; then
	install_via_opkg
else
	install_via_unpack
fi
install_stun_bin
install_screen_pkg

# Clear LuCI cache and reload rpcd (restart if new ubus object is not registered)
rm -rf /tmp/luci-indexcache* /tmp/luci-modulecache
if [ -x /etc/init.d/rpcd ]; then
	/etc/init.d/rpcd reload >/dev/null 2>&1 || true
	if command -v ubus >/dev/null 2>&1 && ! ubus list maofan >/dev/null 2>&1; then
		/etc/init.d/rpcd restart >/dev/null 2>&1 || true
	fi
fi

# Enable MaoFan theme by default (preserve existing settings)
if [ "$AUTO_ENABLE" -eq 1 ] && command -v uci >/dev/null 2>&1; then
	uci set luci.themes.Maofan='/luci-static/maofan'
	uci set luci.main.mediaurlbase='/luci-static/maofan'
	uci commit luci
	log "MaoFan theme enabled"
fi

# Clear stale NAT cache so the upgraded probe runs immediately
rm -f /tmp/maofan-nat.json

# Note per-device traffic accounting engine
if ! command -v nlbw >/dev/null 2>&1; then
	if [ -r /proc/net/nf_conntrack ]; then
		log "nlbwmon not found; built-in conntrack per-device traffic accounting enabled automatically"
	elif [ "$PKG_MGR" = "apk" ]; then
		warn "Neither nlbwmon nor conntrack found; per-device traffic stats disabled (optional: apk add nlbwmon luci-app-nlbwmon)"
	else
		warn "Neither nlbwmon nor conntrack found; per-device traffic stats disabled (optional: opkg install nlbwmon luci-app-nlbwmon)"
	fi
fi

lan_ip="$(uci -q get network.lan.ipaddr 2>/dev/null | awk '{print $1}' | cut -d/ -f1 || true)"
log "=============================================="
log "MaoFan ${PKG_VER} installation complete!"
if [ -n "$lan_ip" ]; then
	log "Refresh or sign back into LuCI: http://${lan_ip}/"
else
	log "Refresh or sign back into your router's LuCI web interface"
fi
log "Tip: if you see a permission error after upgrading, log out and sign back in."
log "=============================================="
