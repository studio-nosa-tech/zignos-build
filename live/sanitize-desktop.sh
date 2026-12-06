#!/bin/sh
# Sanitize the staged desktop Live root (idempotent; run as root).
set -e

ROOT=/var/tmp/desktop-live/root
# Host account to strip from the image (set SOURCE_USER for your build host).
SOURCE_USER=${SOURCE_USER:-zignos}
# Release identity shown by the Live session and used by the GUI fallback.
LIVE_RELEASE=${LIVE_RELEASE:-2026.12.06}
# The release manifest that describes the stage3 to download in online mode.
# Point this at zignos-stage3-*.release.json when building a new ISO.
ONLINE_RELEASE_JSON=${ONLINE_RELEASE_JSON:-}
# Build the WiFi UI/firmware payload. WITH_WIFI=0 produces a wired-only ISO.
WITH_WIFI=${WITH_WIFI:-1}
# Extra strings to scan for (username, hostname, IP prefix, secrets).
# Set this in the environment; do not commit local values.
LIVE_SANITIZE_PATTERNS=${LIVE_SANITIZE_PATTERNS:-}
log() { printf '\n== %s\n' "$*"; }
die() { echo "sanitize-desktop: $*" >&2; exit 1; }

[ "$(id -u)" = 0 ] || die "run as root"
[ -x "$ROOT/usr/bin/plasmashell" ] || die "no staged Plasma root"

log "sanitizing the live root"
mkdir -p "$ROOT"/{proc,sys,dev,run,tmp,var/tmp,var/log,var/spool/cron,var/mail,var/backups,root,home/live,mnt,media,srv}
chmod 1777 "$ROOT/tmp" "$ROOT/var/tmp"
chmod 700 "$ROOT/root"
rm -rf "$ROOT/usr/lib/llvm-23" "$ROOT/usr/lib/rustlib" \
	"$ROOT/usr/local" "$ROOT/usr/share/doc" "$ROOT/usr/share/man" \
	"$ROOT/usr/share/info" "$ROOT/boot/grub" "$ROOT/boot/EFI"
rm -rf "$ROOT/var/cache/zpkg"
rm -rf "$ROOT"/tmp/* "$ROOT"/var/tmp/*
rm -f "$ROOT/boot/System.map" "$ROOT/boot/config"*

echo zignos-live > "$ROOT/etc/hostname"
cat > "$ROOT/etc/hosts" <<'EOF'
127.0.0.1       localhost
::1             localhost
127.0.1.1       zignos-live
EOF
MID=$(cat /proc/sys/kernel/random/uuid | tr -d '-')
echo "$MID" > "$ROOT/etc/machine-id"
mkdir -p "$ROOT/var/lib/dbus"
echo "$MID" > "$ROOT/var/lib/dbus/machine-id"

cat > "$ROOT/etc/os-release" <<EOF
NAME="ZIGNOS"
PRETTY_NAME="ZIGNOS $LIVE_RELEASE Live"
ID=zignos
VERSION_ID="$LIVE_RELEASE"
VERSION="$LIVE_RELEASE (live)"
VERSION_CODENAME=stable
ANSI_COLOR="38;2;124;92;255"
HOME_URL="https://zignos.studio-nosa.live/"
BUG_REPORT_URL="https://github.com/studio-nosa-tech/zignos/issues"
LOGO=zignos
VARIANT_ID=live
EOF
cat > "$ROOT/etc/zignos-release" <<EOF
NAME="ZIGNOS"
PRETTY_NAME="ZIGNOS $LIVE_RELEASE Live"
ID=zignos
VERSION_ID="$LIVE_RELEASE"
VERSION_CODENAME=stable
VARIANT_ID=live
EOF
cat > "$ROOT/etc/motd" <<EOF
Welcome to ZIGNOS Live ($LIVE_RELEASE)

This is a live desktop environment. The system runs from a read-only
squashfs image with a writable tmpfs overlay; changes are lost on reboot.

  Install ZIGNOS   zignos-installer-gui (or the application menu)
  NetworkManager   network configuration (plasma-nm applet)
  doas             root commands without a password (wheel)
  zpkg             package manager

Documentation: https://zignos.studio-nosa.live/docs/
EOF

# Online-install metadata. The GUI reads this file to decide whether the
# online card is available and to show the stage3 release/size. The engine
# downloads this exact stage3 and uses its bundled stable recipes.
ONLINE_CONF="$ROOT/etc/zignos-online.conf"
if [ -n "$ONLINE_RELEASE_JSON" ] && [ -f "$ONLINE_RELEASE_JSON" ]; then
	command -v python3 >/dev/null 2>&1 ||
		die "python3 is required to read ONLINE_RELEASE_JSON"
	python3 - "$ONLINE_RELEASE_JSON" "$ONLINE_CONF" <<'PY'
import json
import sys

src, dst = sys.argv[1], sys.argv[2]
with open(src, encoding="utf-8") as fh:
    manifest = json.load(fh)
release = manifest["release"]
stage3 = manifest["stage3"]
filename = stage3["filename"]
sha = stage3["sha256"]
size = stage3.get("size", 0)
if len(sha) != 64:
    raise SystemExit("stage3.sha256 is not a SHA-256 hex digest")
url = ("https://github.com/studio-nosa-tech/zignos-recipes/releases/"
       "download/%s/%s" % (release, filename))
with open(dst, "w", encoding="utf-8") as fh:
    fh.write("ONLINE_RELEASE=%s\n" % release)
    fh.write("ONLINE_CHANNEL=stable\n")
    fh.write("STAGE3_URL=%s\n" % url)
    fh.write("STAGE3_SHA256=%s\n" % sha)
    fh.write("STAGE3_SIZE=%s\n" % size)
PY
	chmod 0644 "$ONLINE_CONF"
	log "online install metadata: $(sed -n 's/^ONLINE_RELEASE=//p' "$ONLINE_CONF")"
elif [ "$LIVE_RELEASE" = "2026.11.29" ]; then
	cat > "$ONLINE_CONF" <<'EOF'
ONLINE_RELEASE=2026.11.29
ONLINE_CHANNEL=stable
STAGE3_URL=https://github.com/studio-nosa-tech/zignos-recipes/releases/download/2026.11.29/zignos-stage3-20261129-r22-x86_64.tar.xz
STAGE3_SHA256=92b598f4d65a34ea89ddd2710a13d827b2a9c00a5dbbabb96320373e417a5166
STAGE3_SIZE=1117734792
EOF
	chmod 0644 "$ONLINE_CONF"
	log "online install metadata: built-in 2026.11.29 fallback"
else
	: > "$ONLINE_CONF"
	chmod 0644 "$ONLINE_CONF"
	echo "sanitize-desktop: no ONLINE_RELEASE_JSON; online install is disabled" >&2
fi

cat > "$ROOT/etc/conf.d/hostname" <<'EOF'
hostname="zignos-live"
EOF
rm -f "$ROOT/etc/conf.d/staticroute" "$ROOT/etc/resolv.conf"
cat > "$ROOT/etc/resolv.conf" <<'EOF'
nameserver 1.1.1.1
nameserver 9.9.9.9
EOF
cat > "$ROOT/etc/fstab" <<'EOF'
proc  /proc proc  defaults        0 0
sysfs /sys  sysfs defaults        0 0
tmpfs /tmp  tmpfs mode=1777       0 0
EOF
rm -f "$ROOT/etc/crypttab" "$ROOT/etc/adjtime" "$ROOT/etc/mtab"

# Remove the host's user accounts and add the live account.
for f in passwd shadow group gshadow subuid subgid; do
	[ -f "$ROOT/etc/$f" ] && sed -i "/^\($SOURCE_USER\|zignos\):/d" "$ROOT/etc/$f"
done
awk -F: -v src="$SOURCE_USER" 'BEGIN{OFS=":"} { if (NF>=4) { n=split($4,a,","); out=""; for(i=1;i<=n;i++) if(a[i]!=src && a[i]!="zignos" && a[i]!="") out=out (out ? "," : "") a[i]; $4=out } print }' \
	"$ROOT/etc/group" > "$ROOT/etc/group.new"
mv "$ROOT/etc/group.new" "$ROOT/etc/group"
awk -F: -v src="$SOURCE_USER" 'BEGIN{OFS=":"} { if (NF>=4) { n=split($3,a,","); out=""; for(i=1;i<=n;i++) if(a[i]!=src && a[i]!="zignos" && a[i]!="") out=out (out ? "," : "") a[i]; $3=out; n=split($4,b,","); out=""; for(i=1;i<=n;i++) if(b[i]!=src && b[i]!="zignos" && b[i]!="") out=out (out ? "," : "") b[i]; $4=out } print }' \
	"$ROOT/etc/gshadow" > "$ROOT/etc/gshadow.new"
mv "$ROOT/etc/gshadow.new" "$ROOT/etc/gshadow"
grep -q '^live:' "$ROOT/etc/passwd" ||
	echo 'live:x:1000:1000:ZIGNOS Live:/home/live:/bin/bash' >> "$ROOT/etc/passwd"
grep -q '^live:' "$ROOT/etc/group" || echo 'live:x:1000:' >> "$ROOT/etc/group"
grep -q '^live:' "$ROOT/etc/shadow" || echo 'live::20777:0:99999:7:::' >> "$ROOT/etc/shadow"
grep -q '^live:' "$ROOT/etc/gshadow" || echo 'live:!::' >> "$ROOT/etc/gshadow"
# The package database records the host's build paths and build user.
for f in $(grep -RIl "$SOURCE_USER" "$ROOT/var/lib/zpkg" 2>/dev/null); do
	sed -i "s|/home/$SOURCE_USER|/build|g; s/$SOURCE_USER/builder/g" "$f"
done
for g in wheel audio video render input; do
	awk -F: -v g="$g" 'BEGIN{OFS=":"} $1==g { if ($4=="") $4="live"; else if ($4 !~ /(^|,)live(,|$)/) $4=$4",live" } {print}' \
		"$ROOT/etc/group" > "$ROOT/etc/group.new"
	mv "$ROOT/etc/group.new" "$ROOT/etc/group"
done
sed -i 's/^root:[^:]*:/root::/' "$ROOT/etc/shadow"
cat > "$ROOT/etc/doas.conf" <<'EOF'
permit nopass :wheel
EOF

# Installers: install from the build directory so the live root does not
# depend on the host's older /usr/sbin copy. The GUI is the desktop icon;
# the TUI stays in the application menu as a fallback.
BUILD=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
install -m 0755 "$BUILD/zignos-install" "$ROOT/usr/sbin/zignos-install"
install -m 0755 "$BUILD/zignos-installer" "$ROOT/usr/sbin/zignos-installer"
install -m 0755 "$BUILD/zignos-gui-install" "$ROOT/usr/sbin/zignos-gui-install"
install -Dm 0644 "$BUILD/zignos-installer.desktop" \
	"$ROOT/usr/share/applications/zignos-installer.desktop"
install -Dm 0644 "$BUILD/zignos-installer-gui.desktop" \
	"$ROOT/usr/share/applications/zignos-installer-gui.desktop"
GUI_BIN="$BUILD/gui/build/zignos-installer-gui"
[ -x "$GUI_BIN" ] ||
	die "GUI binary is missing; build it first: $BUILD/gui/build.sh"
install -Dm 0755 "$GUI_BIN" "$ROOT/usr/bin/zignos-installer-gui"
install -Dm 0644 "$BUILD/gui/fonts/OFL.txt" \
	"$ROOT/usr/share/licenses/zignos-installer-gui/OFL.txt"
install -m 0755 "$BUILD/zignos-wifi-connect" \
	"$ROOT/usr/sbin/zignos-wifi-connect"

# Online mode needs nmcli/wpa_supplicant/iw for the in-installer WiFi UI,
# curl/tar/xz for the stage3 download, and the network stack itself. These
# are present on the documented Testing desktop but are not part of a
# package list, so fail early instead of shipping a broken WiFi button.
find_tool() {
	for p in "$@"; do
		[ -x "$ROOT/$p" ] && return 0
	done
	return 1
}
if [ "$WITH_WIFI" = 1 ]; then
	find_tool usr/bin/nmcli usr/sbin/nmcli ||
		die "nmcli is missing; install networkmanager on the build host"
	find_tool usr/sbin/wpa_supplicant usr/bin/wpa_supplicant ||
		die "wpa_supplicant is missing; install networkmanager-wifi on the build host"
	find_tool usr/sbin/iw usr/bin/iw ||
		die "iw is missing; install networkmanager-wifi on the build host"
fi
for p in usr/bin/curl usr/bin/tar usr/bin/xz; do
	[ -x "$ROOT/$p" ] || die "$p is missing on the build host"
done

mkdir -p "$ROOT/home/live/Desktop"
# Older builds put the TUI launcher on the desktop; the GUI replaces it.
rm -f "$ROOT/home/live/Desktop/zignos-installer.desktop"
install -m 0755 "$BUILD/zignos-installer-gui.desktop" \
	"$ROOT/home/live/Desktop/zignos-installer-gui.desktop"

mkdir -p "$ROOT/home/live"
cat > "$ROOT/home/live/.bashrc" <<'EOF'
PS1='\[\e[1;35m\]live@zignos\[\e[0m\]:\w\$ '
export EDITOR=vi
EOF
# The live account is passwordless and PAM has no nullok, so an accidental
# Plasma lock would strand the user at the lock screen. Disable autolock and
# give the live account a documented password for a manual unlock/logout.
mkdir -p "$ROOT/home/live/.config"
cat > "$ROOT/home/live/.config/kscreenlockerrc" <<'EOF'
[Daemon]
Autolock=false
LockOnResume=false
EOF
printf 'live:live\n' | chroot "$ROOT" chpasswd
chown -R 1000:1000 "$ROOT/home/live"

mkdir -p "$ROOT/etc/sddm.conf.d"
cat > "$ROOT/etc/sddm.conf.d/20-live-autologin.conf" <<'EOF'
[Autologin]
User=live
Session=plasma
Relogin=false
EOF
# The old elarun theme can leave the installed SDDM greeter black on
# VirtualBox (the Live autologin hides the greeter). Breeze is the current
# Plasma theme and is what the installed system should show.
cat > "$ROOT/etc/sddm.conf.d/30-theme.conf" <<'EOF'
[Theme]
Current=breeze
EOF

rm -f "$ROOT"/etc/runlevels/default/{plasmalogin,sshd,chronyd,console-vga,netmount}
rm -f "$ROOT"/etc/runlevels/boot/{fsck,root,root-rw,staticroute,network}
ln -sf /etc/init.d/sddm "$ROOT/etc/runlevels/default/sddm"
for s in dbus elogind polkit networkmanager upower local console; do
	[ -x "$ROOT/etc/init.d/$s" ] &&
		ln -sf "/etc/init.d/$s" "$ROOT/etc/runlevels/default/$s"
done
sed -i 's/command_args_foreground="ttyS0 115200 vt100"/command_args_foreground="--autologin root ttyS0 115200 vt100"/' \
	"$ROOT/etc/init.d/console"

mkdir -p "$ROOT/var/lib/flatpak" "$ROOT/var/cache/flatpak" \
	"$ROOT/var/lib/NetworkManager" "$ROOT/var/lib/sddm"
chmod 755 "$ROOT/var/lib/flatpak" "$ROOT/var/cache/flatpak" "$ROOT/var/lib/NetworkManager"
chown sddm:sddm "$ROOT/var/lib/sddm" 2>/dev/null || true
chmod 700 "$ROOT/var/lib/sddm"

sed -i 's/^CFLAGS=.*/CFLAGS="-O2 -pipe"/' "$ROOT/etc/zpkg/make.conf"
rm -f "$ROOT/etc/ld.so.conf.d/llvm-23.conf"
ldconfig -r "$ROOT" 2>/dev/null || true

rm -f "$ROOT/usr/bin/discord" "$ROOT/usr/share/applications/discord.desktop"
rm -f "$ROOT/usr/bin/go"
# The hybrid ISO needs a squashfs below the 4 GiB ISO9660 file limit.
# Drop the optional browser and translations other than Japanese/English.
rm -rf "$ROOT/opt/firefox" "$ROOT/opt/discord"
rm -f "$ROOT/usr/share/applications/firefox.desktop"
find "$ROOT/usr/share/locale" -mindepth 1 -maxdepth 1 -type d 	! -name 'ja*' ! -name 'en*' -exec rm -rf {} + 2>/dev/null || true
rm -rf "$ROOT/etc/NetworkManager/system-connections"
mkdir -p "$ROOT/etc/NetworkManager/system-connections"
chmod 700 "$ROOT/etc/NetworkManager/system-connections"

log "checking for personal data"
found=0
# Upstream example values are not build-host data: openssl.cnf documents a
# proxy URL and OpenRC's conf.d/network shows interface examples, both in
# comments. Skip those two files so a coarse pattern like "192.168.1." does
# not block every build.
skip_re="$ROOT/etc/ssl/openssl\\.cnf(\\.dist)?\$|$ROOT/etc/conf\\.d/network\$"
for pat in ${LIVE_SANITIZE_PATTERNS:-}; do
	hits=$(grep -RIl "$pat" "$ROOT/etc" "$ROOT/var/lib/zpkg" \
		"$ROOT/usr/share/zignos" 2>/dev/null | grep -Ev "$skip_re" | head -5)
	if [ -n "$hits" ]; then
		echo "sanitize-desktop: found '$pat' in:" >&2
		echo "$hits" >&2
		found=1
	fi
done
[ "$found" = 0 ] || die "personal data remains"
echo "sanitize-desktop: no personal data found in /etc, /var/lib/zpkg, /usr/share/zignos"
du -sh "$ROOT"
