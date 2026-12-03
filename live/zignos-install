#!/bin/bash
# ZIGNOS installer — copy the RUNNING system onto a target disk and make
# it bootable (UEFI + GPT, or BIOS + MBR, via GRUB). Run INSIDE the running
# ZIGNOS as root.
#
# Usage:
#   zignos-install [--yes] [--online] /dev/sdX|/dev/nvme0n1|/dev/mmcblk0
#
# With --online, download the stage3 described by /etc/zignos-online.conf,
# verify its SHA-256, extract it to the target and build ZIGNOS_PACKAGES
# with the stage3's bundled stable recipes. No partition is touched until
# the download and checksum succeed.
#
# The target may be SATA/USB (sd*), virtio (vd*), NVMe (nvme*n*) or
# eMMC/SD (mmcblk*). The partition name separator ("p" for nvme/mmcblk)
# is derived from the device name.
#
# The target disk is partitioned and every byte on it is destroyed. When
# run from the desktop Live ISO the live-only bits (the "live" user, the
# SDDM autologin, nopass doas, the serial root autologin and the Live
# identity files) are removed from the target; a regular installed system
# is produced.
#
# A non-root user is created so the system can be used without logging in
# as root. In interactive mode the username/password are asked for; with
# --yes they come from ZIGNOS_USER / ZIGNOS_PASSWORD (defaults: zignos /
# zignos). An SSH public key for that user is taken from the running
# root's /root/.ssh/authorized_keys when present (interactive mode also
# accepts a key pasted at the prompt).
#
# Environment overrides (used by the whiptail front-end):
#   ZIGNOS_FIRMWARE=auto|uefi|bios   target firmware (default: detect)
#   ZIGNOS_HOSTNAME                  hostname (default: zignos)
#   ZIGNOS_LOCALE                    LANG (default: en_US.UTF-8)
#   ZIGNOS_KEYMAP                    console keymap (default: us)
#   ZIGNOS_TIMEZONE                  zoneinfo name (default: UTC)
# Online overrides:
#   ZIGNOS_ONLINE=1                  take the online path without --online
#   ZIGNOS_PACKAGES="linux grub ..." packages to build in the target
#   ZIGNOS_VIDEO_CARDS="iris"        Mesa VIDEO_CARDS for the target
#   ZIGNOS_MIN_GIB=20                minimum target disk size
#   ZIGNOS_SSH=1                     enable sshd in the target
#   ZIGNOS_JAPANESE=1                install fcitx5/Mozc and IM variables
#   ZIGNOS_ONLINE_CONF=/etc/zignos-online.conf

set -euo pipefail

YES=0
ONLINE=${ZIGNOS_ONLINE:-0}
DISK=""

log() { printf '\n== %s\n' "$*"; }
die() { echo "zignos-install: $*" >&2; exit 1; }
# Progress marker for the GUI helper (/run/zignos-gui/status).
phase() { printf '%s\n' "$1" > /run/zignos-install.phase; }

ONLINE_CONF=${ZIGNOS_ONLINE_CONF:-/etc/zignos-online.conf}
STAGE3_CACHE=${ZIGNOS_STAGE3_CACHE:-/var/tmp/zignos-stage3.tar.xz}
PROGRESS_FILE=/run/zignos-install.progress
INSTALL_LOG=${ZIGNOS_INSTALL_LOG:-/var/log/zignos-install.log}

# Mount state is global so the EXIT trap can always clean up, even when a
# long package build fails halfway through an online install.
MNT=""
TARGET_MOUNTED=0
DEV_MOUNTED=0
PROC_MOUNTED=0
SYS_MOUNTED=0
RUN_MOUNTED=0
ESP_MOUNTED=0

cleanup() {
	rc=$?
	trap - EXIT INT TERM
	set +e
	[ "$DEV_MOUNTED" = 1 ] && umount -R "$MNT/dev" 2>/dev/null
	[ "$PROC_MOUNTED" = 1 ] && umount "$MNT/proc" 2>/dev/null
	[ "$SYS_MOUNTED" = 1 ] && umount -R "$MNT/sys" 2>/dev/null
	[ "$RUN_MOUNTED" = 1 ] && umount -R "$MNT/run" 2>/dev/null
	[ "$ESP_MOUNTED" = 1 ] && umount "$MNT/boot/efi" 2>/dev/null
	[ "$TARGET_MOUNTED" = 1 ] && umount "$MNT" 2>/dev/null
	[ -n "$MNT" ] && rmdir "$MNT" 2>/dev/null
	exit "$rc"
}
trap cleanup EXIT INT TERM

# progress <percent> <message>. The GUI helper copies percent/copied/total and
# message into /run/zignos-gui/status. Keep the file readable by the live user.
PROGRESS_COPIED=0
PROGRESS_TOTAL=0
progress() {
	pct=$1
	shift
	msg=$*
	tmp="$PROGRESS_FILE.tmp.$$"
	{
		printf 'percent=%s\n' "$pct"
		printf 'copied=%s\n' "$PROGRESS_COPIED"
		printf 'total=%s\n' "$PROGRESS_TOTAL"
		printf 'message=%s\n' "$msg"
	} >"$tmp" 2>/dev/null || return 0
	chmod 0644 "$tmp" 2>/dev/null || true
	mv "$tmp" "$PROGRESS_FILE" 2>/dev/null || true
}

while [ "$#" -gt 0 ]; do
	case "$1" in
		--yes) YES=1; shift ;;
		--online) ONLINE=1; shift ;;
		-h|--help)
			cat <<'EOF'
usage: zignos-install [--yes] [--online] /dev/sdX|/dev/nvme0n1|/dev/mmcblk0

  --yes     do not ask for confirmation
  --online  download the release stage3 and build the selected packages
            (uses /etc/zignos-online.conf and ZIGNOS_PACKAGES)
EOF
			exit 0
			;;
		-*) die "unknown option: $1" ;;
		*)
			[ -z "$DISK" ] || die "unexpected argument: $1"
			DISK=$1
			shift
			;;
	esac
done


# merge_dir <src> <dst>: copy entries that are missing from dst (usr
# wins on duplicates; this also avoids cp's "same file" error on identical
# symlinks).
merge_dir() {
	local f base
	for f in "$1"/*; do
		[ -e "$f" ] || [ -L "$f" ] || continue
		base=${f##*/}
		if [ -e "$2/$base" ] || [ -L "$2/$base" ]; then
			continue
		fi
		cp -a "$f" "$2/"
	done
}

load_online_conf() {
	[ -f "$ONLINE_CONF" ] || die "missing online release metadata: $ONLINE_CONF"
	# The file is generated at ISO build time and contains only KEY=value
	# lines. Source it so URLs with '=' in a query string still work.
	# shellcheck disable=SC1090
	. "$ONLINE_CONF"
	ONLINE_RELEASE=${ONLINE_RELEASE:-}
	ONLINE_CHANNEL=${ONLINE_CHANNEL:-stable}
	STAGE3_URL=${ZIGNOS_STAGE3_URL:-${STAGE3_URL:-}}
	STAGE3_SHA256=${ZIGNOS_STAGE3_SHA256:-${STAGE3_SHA256:-}}
	STAGE3_SIZE=${ZIGNOS_STAGE3_SIZE:-${STAGE3_SIZE:-0}}
	[ -n "$ONLINE_RELEASE" ] || die "online metadata has no ONLINE_RELEASE"
	[ -n "$STAGE3_URL" ] || die "online metadata has no STAGE3_URL"
	[ -n "$STAGE3_SHA256" ] || die "online metadata has no STAGE3_SHA256"
}

download_stage3() {
	command -v curl >/dev/null 2>&1 || die "curl is required for online install"
	command -v sha256sum >/dev/null 2>&1 || die "sha256sum is required for online install"

	if [ -f "$STAGE3_CACHE" ]; then
		sum=$(sha256sum "$STAGE3_CACHE" | awk '{print $1}')
		if [ "$sum" = "$STAGE3_SHA256" ]; then
			PROGRESS_COPIED=$(stat -c %s "$STAGE3_CACHE" 2>/dev/null || echo 0)
			PROGRESS_TOTAL=$PROGRESS_COPIED
			progress 14 "stage3 はダウンロード済みです"
			return 0
		fi
		log "discarding a cached stage3 with a wrong checksum"
		rm -f "$STAGE3_CACHE"
	fi

	total=$STAGE3_SIZE
	case "$total" in ''|*[!0-9]*) total=0 ;; esac
	if [ "$total" -le 0 ]; then
		total=$(curl -fsIL --max-time 20 "$STAGE3_URL" 2>/dev/null |
			awk 'tolower($1) == "content-length:" { v = $2 } END { print v + 0 }')
	fi

	# The Live root has an 8 GB RAM requirement and stage3 is ~1.1 GB;
	# keeping the download in /var/tmp (tmpfs) is acceptable and means the
	# target disk is not touched when the network fails.
	avail=$(df -B1 /var/tmp | tail -n1 | awk '{print $4}')
	case "$avail" in ''|*[!0-9]*) avail=0 ;; esac
	if [ "$avail" -gt 0 ] && [ "$total" -gt 0 ]; then
		[ "$avail" -gt $((total + 134217728)) ] ||
			die "not enough memory-backed space for the stage3 download (need about $((total / 1048576)) MiB)"
	fi

	PROGRESS_COPIED=0
	PROGRESS_TOTAL=$total
	progress 2 "stage3 をダウンロードしています…"
	log "downloading $STAGE3_URL"

	curl -fsSL --retry 3 --connect-timeout 20 -o "$STAGE3_CACHE" "$STAGE3_URL" &
	dlpid=$!
	while kill -0 "$dlpid" 2>/dev/null; do
		size=0
		[ -f "$STAGE3_CACHE" ] && size=$(stat -c %s "$STAGE3_CACHE" 2>/dev/null || echo 0)
		PROGRESS_COPIED=$size
		if [ "$total" -gt 0 ]; then
			pct=$((2 + size * 12 / total))
			[ "$pct" -gt 14 ] && pct=14
			progress "$pct" "stage3 をダウンロード中… ($((size / 1048576)) / $((total / 1048576)) MB)"
		else
			progress 6 "stage3 をダウンロード中… ($((size / 1048576)) MB)"
		fi
		sleep 1
	done
	if ! wait "$dlpid"; then
		rm -f "$STAGE3_CACHE"
		die "stage3 のダウンロードに失敗しました"
	fi

	size=$(stat -c %s "$STAGE3_CACHE" 2>/dev/null || echo 0)
	sum=$(sha256sum "$STAGE3_CACHE" | awk '{print $1}')
	if [ "$sum" != "$STAGE3_SHA256" ]; then
		rm -f "$STAGE3_CACHE"
		die "stage3 の SHA-256 が一致しません (expected $STAGE3_SHA256, got $sum)"
	fi
	PROGRESS_COPIED=$size
	PROGRESS_TOTAL=$size
	progress 14 "stage3 の検証が完了しました"
	log "stage3 verified ($((size / 1048576)) MiB)"
}

mount_target_vfs() {
	[ "$DEV_MOUNTED" = 1 ] && return 0
	mkdir -p "$mnt"/{dev,proc,sys,run}
	mount --rbind /dev "$mnt/dev"
	mount --make-rslave "$mnt/dev"
	DEV_MOUNTED=1
	mount -t proc proc "$mnt/proc"
	PROC_MOUNTED=1
	mount --rbind /sys "$mnt/sys"
	mount --make-rslave "$mnt/sys"
	SYS_MOUNTED=1
	mount --rbind /run "$mnt/run"
	mount --make-rslave "$mnt/run"
	RUN_MOUNTED=1
}

umount_target_vfs() {
	set +e
	[ "$RUN_MOUNTED" = 1 ] && umount -R "$mnt/run" 2>/dev/null
	[ "$SYS_MOUNTED" = 1 ] && umount -R "$mnt/sys" 2>/dev/null
	[ "$PROC_MOUNTED" = 1 ] && umount "$mnt/proc" 2>/dev/null
	[ "$DEV_MOUNTED" = 1 ] && umount -R "$mnt/dev" 2>/dev/null
	set -e
	RUN_MOUNTED=0
	SYS_MOUNTED=0
	PROC_MOUNTED=0
	DEV_MOUNTED=0
}

# extract_stage3 <mountpoint>. The tarball is removed after extraction so a
# failed package build does not need to re-download it on a retry.
extract_stage3() {
	phase extract
	PROGRESS_COPIED=0
	PROGRESS_TOTAL=0
	progress 15 "stage3 を展開しています…"
	log "extracting $STAGE3_CACHE"
	tar -xpf "$STAGE3_CACHE" -C "$mnt" || die "stage3 の展開に失敗しました"
	rm -f "$STAGE3_CACHE"
	[ -x "$mnt/usr/bin/zpkg" ] || die "stage3 does not contain /usr/bin/zpkg"
	[ -d "$mnt/usr/share/zignos/recipes/stable" ] ||
		die "stage3 does not contain the stable recipe tree"
	progress 20 "stage3 を展開しました"
}

# install_online_packages <mountpoint>. Runs the source build inside the
# target chroot. Progress is derived from the plan's "Total: N packages" and
# the ">>> Built" lines in the shared install log.
install_online_packages() {
	packages=${ZIGNOS_PACKAGES:-linux grub doas}
	for p in $packages; do
		case "$p" in
			''|*[!a-zA-Z0-9+_.-]*) die "invalid package name in ZIGNOS_PACKAGES: $p" ;;
		esac
	done
	case " $packages " in *" linux "*) ;; *) packages="linux $packages" ;; esac
	case " $packages " in *" grub "*) ;; *) packages="$packages grub" ;; esac
	case " $packages " in *" doas "*) ;; *) packages="$packages doas" ;; esac

	mkdir -p "$mnt/etc/zpkg"
	cat > "$mnt/etc/zpkg/make.conf" <<EOF
# zpkg build options (written by the ZIGNOS online installer)
CHANNEL=${ONLINE_CHANNEL:-stable}
CFLAGS="-O2 -pipe"
MAKEOPTS="-j$(nproc)"
EOF
	case "${ZIGNOS_VIDEO_CARDS:-}" in
		'') ;;
		*) printf 'VIDEO_CARDS="%s"\n' "$ZIGNOS_VIDEO_CARDS" >> "$mnt/etc/zpkg/make.conf" ;;
	esac
	touch "$mnt/etc/zpkg/package.use"
	sed -i '/^grub[[:space:]]/d' "$mnt/etc/zpkg/package.use"
	printf 'grub %s\n' "$([ "$UEFI" = 1 ] && echo uefi || echo bios)" >> "$mnt/etc/zpkg/package.use"
	if [ "${ZIGNOS_JAPANESE:-0}" = 1 ]; then
		sed -i '/^mozc[[:space:]]/d' "$mnt/etc/zpkg/package.use"
		printf 'mozc fcitx5\n' >> "$mnt/etc/zpkg/package.use"
	fi

	if [ -f /etc/resolv.conf ]; then
		cp /etc/resolv.conf "$mnt/etc/resolv.conf" 2>/dev/null || true
	fi
	[ -s "$mnt/etc/resolv.conf" ] ||
		printf 'nameserver 1.1.1.1\nnameserver 8.8.8.8\n' > "$mnt/etc/resolv.conf"

	mount_target_vfs
	phase packages
	PROGRESS_COPIED=0
	PROGRESS_TOTAL=0
	progress 22 "パッケージの依存関係を解決しています…"
	log "installing packages: $packages"

	plan=/run/zignos-install.plan
	# shellcheck disable=SC2086
	chroot "$mnt" env -u ZPKG_REPOS -u ZPKG_VIDEO_CARDS ZPKG_ROOT=/ \
		ZPKG_CHANNEL="${ONLINE_CHANNEL:-stable}" HOME=/root \
		PATH=/usr/sbin:/usr/bin:/sbin:/bin \
		/usr/bin/zpkg install -p $packages >"$plan" 2>&1 || {
			cat "$plan" >&2
			die "package resolution failed"
		}
	total=$(sed -n 's/^Total: \([0-9][0-9]*\).*/\1/p' "$plan" | tail -n1)
	case "$total" in ''|*[!0-9]*) total=0 ;; esac
	cat "$plan" >>"$INSTALL_LOG"
	rm -f "$plan"
	PROGRESS_TOTAL=$total

	# shellcheck disable=SC2086
	chroot "$mnt" env -u ZPKG_REPOS -u ZPKG_VIDEO_CARDS ZPKG_ROOT=/ \
		ZPKG_CHANNEL="${ONLINE_CHANNEL:-stable}" HOME=/root \
		PATH=/usr/sbin:/usr/bin:/sbin:/bin \
		/usr/bin/zpkg install $packages >>"$INSTALL_LOG" 2>&1 &
	buildpid=$!
	built=0
	while kill -0 "$buildpid" 2>/dev/null; do
		built=$(grep -c '^>>> Built ' "$INSTALL_LOG" 2>/dev/null || true)
		PROGRESS_COPIED=$built
		if [ "$total" -gt 0 ]; then
			pct=$((22 + built * 60 / total))
			[ "$pct" -gt 82 ] && pct=82
		else
			pct=40
		fi
		msg=$(grep '^>>> Building ' "$INSTALL_LOG" 2>/dev/null | tail -n1 |
			sed 's/^>>> Building //')
		[ -n "$msg" ] || msg="パッケージをビルドしています…"
		progress "$pct" "$msg"
		sleep 1
	done
	if ! wait "$buildpid"; then
		die "package installation failed (see $INSTALL_LOG)"
	fi
	PROGRESS_COPIED=$total
	progress 84 "パッケージのインストールが完了しました"

	[ -f "$mnt/boot/vmlinuz" ] || die "linux did not install /boot/vmlinuz"
	[ -f "$mnt/boot/initramfs.img" ] || die "linux did not install /boot/initramfs.img"
	if [ "$UEFI" = 1 ]; then
		[ -d "$mnt/usr/lib/grub/x86_64-efi" ] ||
			die "grub did not install the x86_64-efi platform"
	else
		[ -d "$mnt/usr/lib/grub/i386-pc" ] ||
			die "grub did not install the i386-pc platform"
	fi
}


main() {
	[ "$(id -u)" = 0 ] || die "run as root"
	[ -n "$DISK" ] || { echo "usage: zignos-install [--yes] /dev/sdX|/dev/nvme0n1|/dev/mmcblk0" >&2; exit 1; }
	[ -b "$DISK" ] || die "$DISK is not a block device"
	# eMMC devices expose boot0/boot1/rpmb partitions next to the user
	# area; only the whole disk (which is what /sys/block lists) may be
	# partitioned. This also rejects passing a partition such as
	# /dev/nvme0n1p1 by mistake.
	case "$DISK" in
		*mmcblk*boot[0-9]*|*mmcblk*rpmb)
			die "$DISK is an eMMC boot/rpmb partition, not a whole disk" ;;
	esac
	[ -d "/sys/block/${DISK##*/}" ] ||
		die "$DISK is not a whole disk (pass /dev/sdX, /dev/nvme0n1 or /dev/mmcblk0)"
	case "$(findmnt -n -o SOURCE /)" in
		"$DISK"|"$DISK"[0-9]*|"$DISK"p[0-9]*) die "refusing: $DISK is the running root disk" ;;
	esac
	# On a Live ISO the running root is an overlay, so the check above does
	# not see the boot medium. Refuse to install over the ISO/USB we booted.
	local LIVE=0
	grep -q '^VARIANT_ID=live' /etc/os-release 2>/dev/null && LIVE=1
	if [ "$LIVE" = 1 ]; then
		local livesrc liveparent
		livesrc=$(findmnt -n -o SOURCE /run/iso 2>/dev/null | head -n1) || true
		if [ -n "$livesrc" ]; then
			liveparent=$(lsblk -no PKNAME "$livesrc" 2>/dev/null | head -n1) || true
			[ -n "$liveparent" ] && livesrc="/dev/$liveparent"
			[ "$DISK" = "$livesrc" ] && die "refusing: $DISK is the live medium"
		fi
	fi
	# Firmware mode decides the disk layout: UEFI -> GPT + ESP,
	# BIOS -> MBR + one partition. Default to the firmware we booted on;
	# the TUI can override it (the tools for the other mode must be
	# installed either way).
	local UEFI=0
	[ -d /sys/firmware/efi ] && UEFI=1
	case "${ZIGNOS_FIRMWARE:-auto}" in
		uefi) UEFI=1 ;;
		bios) UEFI=0 ;;
		auto|"") ;;
		*) die "ZIGNOS_FIRMWARE must be auto, uefi or bios" ;;
	esac
	# Live ISO installs must strip the live-only configuration from the
	# copy; a normal "install the running system" keeps everything.
	local HOSTNAME="${ZIGNOS_HOSTNAME:-}"
	local LOCALE="${ZIGNOS_LOCALE:-}"
	local KEYMAP="${ZIGNOS_KEYMAP:-}"
	local TZ="${ZIGNOS_TIMEZONE:-}"
	if [ "$LIVE" = 1 ] && [ -z "$HOSTNAME" ]; then
		HOSTNAME=zignos
	fi
	for c in sfdisk mkfs.ext4 blkid grub-install; do
		command -v "$c" >/dev/null 2>&1 || die "missing tool: $c"
	done
	if [ "$UEFI" = 1 ]; then
		for c in mkfs.vfat grub-mkstandalone; do
			command -v "$c" >/dev/null 2>&1 || die "missing tool: $c"
		done
		# grub's USE flags select the platforms it was built for.
		[ -d /usr/lib/grub/x86_64-efi ] ||
			die "grub has no x86_64-efi platform (zpkg use --package grub uefi && zpkg install -f grub)"
	else
		[ -d /usr/lib/grub/i386-pc ] ||
			die "grub has no i386-pc platform (zpkg use --package grub bios && zpkg install -f grub)"
	fi

	if [ "$ONLINE" = 1 ]; then
		phase download
		load_online_conf
		command -v curl >/dev/null 2>&1 || die "curl is required for online install"
		command -v tar >/dev/null 2>&1 || die "tar is required for online install"
		disksize=$(blockdev --getsize64 "$DISK" 2>/dev/null ||
			lsblk -b -dno SIZE "$DISK" 2>/dev/null || echo 0)
		case "$disksize" in ''|*[!0-9]*) disksize=0 ;; esac
		mingib=${ZIGNOS_MIN_GIB:-20}
		case "$mingib" in ''|*[!0-9]*) mingib=20 ;; esac
		if [ "$disksize" -gt 0 ]; then
			[ "$disksize" -ge $((mingib * 1073741824)) ] ||
				die "$DISK is too small for the selected software (need at least ${mingib} GiB)"
		fi
		if command -v chronyd >/dev/null 2>&1; then
			timeout 20 chronyd -q >/dev/null 2>&1 || true
		fi
		curl -fsIL --max-time 20 "$STAGE3_URL" >/dev/null 2>&1 ||
			die "cannot reach $STAGE3_URL (connect to the network first)"
		# Download and verify before touching the target disk: a network or
		# checksum failure must not leave the user with a wiped machine.
		download_stage3
	fi

	rm -f /run/zignos-install.phase
	phase disk
	log "Installing ZIGNOS onto $DISK — ALL DATA ON IT WILL BE DESTROYED"
	if [ "$YES" != 1 ]; then
		read -r -p "Type YES to continue: " answer
		[ "$answer" = YES ] || die "aborted"
	fi

	# NVMe and eMMC devices use a "p" separator (nvme0n1p1), SATA/virtio
	# do not (sda1, vda1).
	local psep=""
	case "$DISK" in
		*[0-9]) psep="p" ;;
	esac
	local part esp=""
	if [ "$UEFI" = 1 ]; then
		log "partitioning $DISK (GPT: 512MiB ESP + ext4 root) — ALL DATA IS DESTROYED"
		sfdisk "$DISK" <<'SFDISK'
label: gpt
start=2048, size=1048576, type=C12A7328-F81F-11D2-BA4B-00A0C93EC93B, name="ZIGNOS ESP"
start=1050624, type=0FC63DAF-8483-4772-8E79-3D69D8477DE4, name="zignos-root"
SFDISK
		partx -u "$DISK" 2>/dev/null || true
		sleep 1
		esp="${DISK}${psep}1"
		part="${DISK}${psep}2"
		log "creating the EFI system partition (FAT32)"
		mkfs.vfat -F32 -n ZIGNOSESP "$esp"
	else
		log "partitioning $DISK (MBR, one bootable ext4 partition) — ALL DATA IS DESTROYED"
		sfdisk "$DISK" <<'SFDISK'
label: dos
start=2048, type=83, bootable
SFDISK
		partx -u "$DISK" 2>/dev/null || true
		sleep 1
		part="${DISK}${psep}1"
	fi

	log "creating filesystem (label zignos-root)"
	# GRUB 2.14 can't read ext4 with orphan_file/metadata_csum_seed.
	mkfs.ext4 -F -q -O ^orphan_file,^metadata_csum_seed -L zignos-root "$part"
	# The initramfs resolves root=UUID= with busybox blkid.
	local rootuuid espuuid=""
	rootuuid=$(blkid -s UUID -o value "$part" || true)
	[ -n "$rootuuid" ] || die "cannot read the root filesystem UUID"
	if [ "$UEFI" = 1 ]; then
		espuuid=$(blkid -s UUID -o value "$esp" || true)
		[ -n "$espuuid" ] || die "cannot read the ESP filesystem UUID"
	fi

	local mnt
	mnt=$(mktemp -d)
	MNT=$mnt
	mount "$part" "$mnt"
	TARGET_MOUNTED=1
	if [ "$UEFI" = 1 ]; then
		mkdir -p "$mnt/boot/efi"
		mount "$esp" "$mnt/boot/efi"
		ESP_MOUNTED=1
	fi

	if [ "$ONLINE" = 1 ]; then
		extract_stage3
		install_online_packages
	else
		phase copy
		log "copying the running system"
		# Progress files for the TUI gauge: the target mount point and an
		# estimate of the number of bytes to copy. The estimate uses the same
		# exclusions as the tar below (du takes paths, tar takes ./paths).
		printf '%s\n' "$mnt" > /run/zignos-install.mnt
		local -a du_excludes=(
			--exclude=/proc
			--exclude=/sys
			--exclude=/dev
			--exclude=/run
			--exclude=/tmp
			--exclude=/var/cache/zpkg
			--exclude=/var/lib/seedrng
			--exclude=/sources
		)
		if [ "$LIVE" = 1 ]; then
			du_excludes+=(
				--exclude=/home/live
				--exclude=/root/.ssh
				--exclude=/etc/sddm.conf.d/20-live-autologin.conf
				--exclude=/var/lib/NetworkManager
				--exclude=/var/lib/sddm
				--exclude=/var/log
			)
		fi
		local total
		total=$(du -sb "${du_excludes[@]}" / 2>/dev/null | tail -n1 | awk '{print $1}')
		printf '%s\n' "${total:-0}" > /run/zignos-install.total
		# Same copy profile as make-image.sh: keep the system, drop runtime
		# mounts' contents, caches and seed state (recreated below). A Live ISO
		# additionally drops its session state so the target gets a clean
		# installed system.
		local -a excludes=(
			--exclude='./dev/*'
			--exclude='./proc/*'
			--exclude='./sys/*'
			--exclude='./run/*'
			--exclude='./tmp/*'
			--exclude='./var/cache/zpkg/*'
			--exclude='./var/lib/seedrng/*'
			--exclude='./sources'
		)
		if [ "$LIVE" = 1 ]; then
			excludes+=(
				--exclude='./home/live'
				--exclude='./root/.ssh'
				--exclude='./etc/sddm.conf.d/20-live-autologin.conf'
				--exclude='./var/lib/NetworkManager/*'
				--exclude='./var/lib/sddm/*'
				--exclude='./var/log/*'
			)
		fi
		# -v on the extraction side gives the TUI a moving "last file" line;
		# the first tar's stdout is the archive itself.
		tar -C / "${excludes[@]}" -cf - . | tar -C "$mnt" -xvf -
	fi

	phase configure
	log "fixing the usr-merge layout and mount points"
	mkdir -pv "$mnt"/usr/{bin,lib,sbin} "$mnt"/{dev,proc,sys,run,tmp} "$mnt/var/tmp" "$mnt/var/lib/seedrng"
	for s in bin lib sbin; do
		if [ -L "$mnt/$s" ]; then
			ln -sfn "usr/$s" "$mnt/$s"
		elif [ -d "$mnt/$s" ]; then
			# Merge instead of dropping: packages may install into /sbin.
			merge_dir "$mnt/$s" "$mnt/usr/$s"
			rm -rf "${mnt:?}/$s"
			ln -s "usr/$s" "${mnt:?}/$s"
		else
			ln -s "usr/$s" "${mnt:?}/$s"
		fi
	done
	if [ -d "$mnt/lib64" ] && [ ! -L "$mnt/lib64" ]; then
		merge_dir "$mnt/lib64" "$mnt/lib"
		rm -rf "${mnt:?}/lib64"
	fi
	ln -sfn lib "$mnt/lib64"
	chmod 1777 "$mnt/tmp" "$mnt/var/tmp"
	rm -f "$mnt/sbin/sbin" "$mnt/usr/sbin/sbin"

	if [ "$LIVE" = 1 ] || [ "$ONLINE" = 1 ]; then
		if [ "$ONLINE" = 1 ]; then
			log "preparing the installed system"
		else
			log "removing live-only configuration from the target"
		fi
		# Drop the live account and its group memberships before useradd
		# allocates UID 1000 for the real user. Field-preserving awk is
		# required: a plain sed ':live$' would turn gshadow's
		#   wheel:!::live
		# into wheel:!: (3 fields, invalid) and useradd would then report
		# that the wheel group does not exist.
		local f
		for f in passwd shadow subuid subgid; do
			[ -f "$mnt/etc/$f" ] || continue
			sed -i '/^live:/d' "$mnt/etc/$f"
		done
		if [ -f "$mnt/etc/group" ]; then
			awk -F: 'BEGIN{OFS=":"}
				$1=="live" { next }
				{
					if (NF>=4) {
						n=split($4,a,","); out=""
						for(i=1;i<=n;i++)
							if(a[i]!="live" && a[i]!="")
								out=out (out?",":"") a[i]
						$4=out
					}
					print
				}' "$mnt/etc/group" > "$mnt/etc/group.new"
			mv "$mnt/etc/group.new" "$mnt/etc/group"
		fi
		if [ -f "$mnt/etc/gshadow" ]; then
			awk -F: 'BEGIN{OFS=":"}
				$1=="live" { next }
				{
					if (NF>=3) {
						n=split($3,a,","); out=""
						for(i=1;i<=n;i++)
							if(a[i]!="live" && a[i]!="")
								out=out (out?",":"") a[i]
						$3=out
					}
					if (NF>=4) {
						n=split($4,b,","); out=""
						for(i=1;i<=n;i++)
							if(b[i]!="live" && b[i]!="")
								out=out (out?",":"") b[i]
						$4=out
					}
					print
				}' "$mnt/etc/gshadow" > "$mnt/etc/gshadow.new"
			mv "$mnt/etc/gshadow.new" "$mnt/etc/gshadow"
		fi
		rm -rf "$mnt/home/live"
		# Stale backups would still name the live account / empty root.
		rm -f "$mnt/etc/passwd-" "$mnt/etc/shadow-" "$mnt/etc/group-" \
			"$mnt/etc/gshadow-"
		rm -f "$mnt/etc/sddm.conf.d/20-live-autologin.conf"
		rm -f "$mnt/usr/bin/zignos-installer-gui" \
			"$mnt/usr/sbin/zignos-gui-install" \
			"$mnt/usr/share/applications/zignos-installer-gui.desktop" \
			"$mnt/usr/sbin/zignos-installer" \
			"$mnt/usr/share/applications/zignos-installer.desktop"
		rm -rf "$mnt/usr/share/licenses/zignos-installer-gui"
		rm -f "$mnt/var/spool/mail/live" "$mnt/var/mail/live"
		# The live medium logs root in without a password on the serial
		# console; the installed system uses a normal login instead.
		sed -i 's/--autologin root //' "$mnt/etc/init.d/console"
		# The live root does not need to mount/fsck its own root, so the
		# sanitizer removed these from the boot runlevel. An installed
		# system does need them, or / stays read-only.
		local s
		mkdir -p "$mnt/etc/runlevels/boot"
		for s in root root-rw fsck; do
			if [ -x "$mnt/etc/init.d/$s" ]; then
				ln -sfn "/etc/init.d/$s" "$mnt/etc/runlevels/boot/$s"
			fi
		done
		# The Live image uses SDDM with autologin. An installed system uses
		# the native Plasma Login Manager (the build host's login manager);
		# the SDDM Wayland greeter is not reliable on VirtualBox.
		if [ -x "$mnt/etc/init.d/plasmalogin" ]; then
			rm -f "$mnt/etc/runlevels/default/sddm"
			ln -sfn /etc/init.d/plasmalogin \
				"$mnt/etc/runlevels/default/plasmalogin"
		fi
		printf 'permit persist :wheel\n' > "$mnt/etc/doas.conf"
		# Empty root password (live default) must not survive the install:
		# root is locked and administration goes through doas/wheel.
		sed -i 's/^root:[^:]*:/root:!:/' "$mnt/etc/shadow"
		# A new machine-id and a non-live identity.
		local mid
		mid=$(cat /proc/sys/kernel/random/uuid | tr -d '-')
		printf '%s\n' "$mid" > "$mnt/etc/machine-id"
		mkdir -p "$mnt/var/lib/dbus"
		printf '%s\n' "$mid" > "$mnt/var/lib/dbus/machine-id"
		local ver channel pretty
		if [ "$ONLINE" = 1 ]; then
			ver=$ONLINE_RELEASE
			channel=$ONLINE_CHANNEL
		else
			ver=$(sed -n 's/^VERSION_ID=["]\{0,1\}\([^"]*\)["]\{0,1\}$/\1/p' /etc/os-release | head -n1)
			channel=$(sed -n 's/^CHANNEL=["]\{0,1\}\([^"]*\)["]\{0,1\}$/\1/p' /etc/zpkg/make.conf 2>/dev/null | head -n1)
		fi
		[ -n "$ver" ] || ver=unknown
		[ -n "$channel" ] || channel=stable
		if [ "$channel" = stable ]; then pretty="ZIGNOS $ver"; else pretty="ZIGNOS $ver ($channel)"; fi
		cat > "$mnt/etc/os-release" <<EOF
NAME="ZIGNOS"
PRETTY_NAME="$pretty"
ID=zignos
VERSION_ID="$ver"
VERSION="$pretty"
VERSION_CODENAME=$channel
ANSI_COLOR="38;2;124;92;255"
HOME_URL="https://studio-nosa-tech.github.io/"
BUG_REPORT_URL="https://github.com/studio-nosa-tech/zignos/issues"
LOGO=zignos
EOF
		cat > "$mnt/etc/zignos-release" <<EOF
NAME="ZIGNOS"
PRETTY_NAME="$pretty"
ID=zignos
VERSION_ID="$ver"
VERSION_CODENAME=$channel
EOF
		cat > "$mnt/etc/motd" <<EOF
Welcome to $pretty

  zpkg        package manager (channel in /etc/zpkg/make.conf)
  doas        root commands (wheel)
  rc-service  OpenRC services

Documentation: https://studio-nosa-tech.github.io/docs/
EOF
		# NetworkManager owns resolv.conf on the installed system.
		printf '# Managed by NetworkManager\n' > "$mnt/etc/resolv.conf"
	fi

	if [ "$ONLINE" = 1 ]; then
		log "enabling installed-system services"
		mkdir -p "$mnt/etc/runlevels/default" "$mnt/etc/runlevels/boot"
		for s in dbus elogind polkit upower networkmanager; do
			if [ -x "$mnt/etc/init.d/$s" ]; then
				ln -sfn "/etc/init.d/$s" "$mnt/etc/runlevels/default/$s"
			fi
		done
		if [ -x "$mnt/etc/init.d/keymaps" ]; then
			ln -sfn /etc/init.d/keymaps "$mnt/etc/runlevels/boot/keymaps"
		fi
		if [ -x "$mnt/etc/init.d/plasmalogin" ]; then
			rm -f "$mnt/etc/runlevels/default/sddm"
			ln -sfn /etc/init.d/plasmalogin \
				"$mnt/etc/runlevels/default/plasmalogin"
		elif [ -x "$mnt/etc/init.d/sddm" ]; then
			ln -sfn /etc/init.d/sddm "$mnt/etc/runlevels/default/sddm"
		fi
		if [ "${ZIGNOS_SSH:-0}" = 1 ] && [ -x "$mnt/etc/init.d/sshd" ]; then
			ln -sfn /etc/init.d/sshd "$mnt/etc/runlevels/default/sshd"
		fi
		if [ "${ZIGNOS_JAPANESE:-0}" = 1 ]; then
			touch "$mnt/etc/environment"
			for line in GTK_IM_MODULE=fcitx5 QT_IM_MODULE=fcitx5 XMODIFIERS=@im=fcitx5; do
				grep -qxF "$line" "$mnt/etc/environment" 2>/dev/null ||
					printf '%s\n' "$line" >> "$mnt/etc/environment"
			done
		fi
	fi

	if [ -n "$HOSTNAME" ]; then
		log "setting hostname to $HOSTNAME"
		printf '%s\n' "$HOSTNAME" > "$mnt/etc/hostname"
		mkdir -p "$mnt/etc/conf.d"
		printf 'hostname="%s"\n' "$HOSTNAME" > "$mnt/etc/conf.d/hostname"
		cat > "$mnt/etc/hosts" <<EOF
127.0.0.1	localhost
::1		localhost
127.0.1.1	$HOSTNAME
EOF
	fi
	if [ -n "$LOCALE" ]; then
		# locale -a prints ja_JP.utf8; compare base names case- and
		# hyphen-insensitively against the requested ja_JP.UTF-8.
		if ! chroot "$mnt" locale -a 2>/dev/null | tr '[:upper:]' '[:lower:]' | tr -d '-' |
			grep -qx "$(printf '%s' "$LOCALE" | tr '[:upper:]' '[:lower:]' | tr -d '-')"; then
			die "locale $LOCALE is not installed in the target"
		fi
		log "setting locale to $LOCALE"
		printf 'LANG=%s\n' "$LOCALE" > "$mnt/etc/locale.conf"
	fi
	if [ -n "$TZ" ]; then
		[ -e "$mnt/usr/share/zoneinfo/$TZ" ] || die "unknown timezone: $TZ"
		log "setting timezone to $TZ"
		ln -sfn "/usr/share/zoneinfo/$TZ" "$mnt/etc/localtime"
		printf '%s\n' "$TZ" > "$mnt/etc/timezone"
	fi
	if [ -n "$KEYMAP" ]; then
		log "setting console keymap to $KEYMAP"
		mkdir -p "$mnt/etc/conf.d"
		if [ -f "$mnt/etc/conf.d/keymaps" ]; then
			sed -i "s/^keymap=.*/keymap=\"$KEYMAP\"/" "$mnt/etc/conf.d/keymaps"
		else
			printf 'keymap="%s"\n' "$KEYMAP" > "$mnt/etc/conf.d/keymaps"
		fi
		printf 'KEYMAP=%s\n' "$KEYMAP" > "$mnt/etc/vconsole.conf"
	fi

	log "creating the user account"
	local user pass
	user="${ZIGNOS_USER:-}"
	pass="${ZIGNOS_PASSWORD:-}"
	if [ "$YES" = 1 ]; then
		user="${user:-zignos}"
		pass="${pass:-zignos}"
		echo "zignos-install: creating user '$user' (ZIGNOS_USER/ZIGNOS_PASSWORD override)"
	else
		[ -n "$user" ] || read -r -p "Username [zignos]: " user
		[ -n "$user" ] || user=zignos
		if [ -z "$pass" ]; then
			local p1 p2
			while :; do
				read -r -s -p "Password for $user: " p1; echo
				read -r -s -p "Repeat password: " p2; echo
				[ -n "$p1" ] && [ "$p1" = "$p2" ] && break
				echo "empty or mismatched password, try again" >&2
			done
			pass="$p1"
		fi
	fi
	# chpasswd splits on ':', and a newline would end the record early.
	case "$pass" in
		*:*|*$'\n'*) die "password must not contain ':' or a newline" ;;
	esac
	# The single-quoted script runs inside the target chroot, so $1 is
	# expanded there (not by this shell).
	# shellcheck disable=SC2016
	chroot "$mnt" /bin/bash -c '
		set -e
		command -v useradd >/dev/null 2>&1
		getent group wheel >/dev/null || groupadd -g 10 wheel
		groups=wheel
		for g in audio video render input; do
			getent group "$g" >/dev/null 2>&1 && groups="$groups,$g"
		done
		id -u "$1" >/dev/null 2>&1 || useradd -m -G "$groups" -s /bin/bash "$1"
	' _ "$user"
	printf '%s:%s\n' "$user" "$pass" | chroot "$mnt" chpasswd

	# SSH key for the new user: reuse root's authorized_keys (the usual
	# "install from the machine you administer" flow); interactive mode
	# also allows pasting one when root has no keys.
	log "installing SSH authorized_keys for $user"
	local keys=""
	if [ -s /root/.ssh/authorized_keys ]; then
		keys=/root/.ssh/authorized_keys
	elif [ "$YES" != 1 ]; then
		local key=""
		echo "Paste an SSH public key for $user (empty to skip):"
		read -r key || key=""
		if [ -n "$key" ]; then
			mkdir -p /tmp/zignos-install-key
			printf '%s\n' "$key" > /tmp/zignos-install-key/authorized_keys
			keys=/tmp/zignos-install-key/authorized_keys
		fi
	fi
	if [ -n "$keys" ]; then
		local uid gid
		uid=$(chroot "$mnt" id -u "$user")
		gid=$(chroot "$mnt" id -g "$user")
		install -d -m 700 -o "$uid" -g "$gid" "$mnt/home/$user/.ssh"
		install -m 600 -o "$uid" -g "$gid" "$keys" "$mnt/home/$user/.ssh/authorized_keys"
		echo "installed authorized_keys for $user"
	else
		echo "no SSH key installed for $user (password login only)"
	fi

	log "writing /etc/fstab (UUID-based)"
	# The initramfs mounts / read-only; OpenRC remounts it rw. A boot-time
	# fsck cannot run on a busy root, so pass 0 keeps the fsck service away.
	printf 'UUID=%s / ext4 defaults 0 0\n' "$rootuuid" > "$mnt/etc/fstab"
	if [ "$UEFI" = 1 ]; then
		printf 'UUID=%s /boot/efi vfat defaults 0 2\n' "$espuuid" >> "$mnt/etc/fstab"
	fi
	printf 'proc /proc proc defaults 0 0\n' >> "$mnt/etc/fstab"
	printf 'sysfs /sys sysfs defaults 0 0\n' >> "$mnt/etc/fstab"

	phase boot
	if [ "$ONLINE" = 1 ]; then
		log "using the kernel and initramfs built in the target"
		PROGRESS_COPIED=0
		PROGRESS_TOTAL=0
		progress 86 "カーネルと initramfs を確認しています…"
		[ -f "$mnt/boot/vmlinuz" ] ||
			die "the target has no /boot/vmlinuz - linux did not finish"
		[ -f "$mnt/boot/initramfs.img" ] ||
			die "the target has no /boot/initramfs.img - initramfs did not run"
	else
		log "copying the kernel and initramfs into the target /boot"
		mkdir -pv "$mnt/boot"
		cp -a /boot/vmlinuz* "$mnt/boot/" 2>/dev/null || true
		cp -a /boot/initramfs.img "$mnt/boot/initramfs.img"
		[ -f "$mnt/boot/initramfs.img" ] ||
			die "the running system has no /boot/initramfs.img - rebuild the linux recipe"
	fi

	# grub.cfg shared by both firmwares: BIOS reads it from /boot/grub,
	# UEFI has the same text embedded in BOOTX64.EFI by grub-mkstandalone.
	local grubcfg="$mnt/tmp/zignos-grub.cfg"
	cat > "$grubcfg" <<GRUBCFG
serial --unit=0 --speed=115200
terminal_input serial console
terminal_output serial console
set timeout=5
set default=0
search --no-floppy --fs-uuid --set=root $rootuuid
menuentry "ZIGNOS" {
	linux /boot/vmlinuz root=UUID=$rootuuid console=tty0 console=ttyS0
	initrd /boot/initramfs.img
}
GRUBCFG
	mkdir -pv "$mnt/boot/grub"
	cp "$grubcfg" "$mnt/boot/grub/grub.cfg"

	phase grub
	PROGRESS_COPIED=0
	PROGRESS_TOTAL=0
	progress 92 "GRUB をインストールしています…"
	log "installing GRUB ($([ "$UEFI" = 1 ] && echo UEFI || echo BIOS))"
	mount_target_vfs
	if [ "$UEFI" = 1 ]; then
		# Removable path (/EFI/BOOT/BOOTX64.EFI): firmware on any machine
		# finds this file, so booting does not depend on NVRAM.
		mkdir -p "$mnt/boot/efi/EFI/BOOT"
		chroot "$mnt" grub-mkstandalone -O x86_64-efi \
			-o /boot/efi/EFI/BOOT/BOOTX64.EFI \
			--modules="part_gpt part_msdos fat ext2 normal search search_fs_uuid linux echo serial terminal" \
			"boot/grub/grub.cfg=/tmp/zignos-grub.cfg"
		echo "UEFI: wrote /boot/efi/EFI/BOOT/BOOTX64.EFI (firmware fallback path)"
		# The UEFI install pulls efibootmgr through grub's conditional
		# dependency, so use the target's copy. The removable path above
		# keeps the install bootable even when NVRAM is read-only.
		if chroot "$mnt" sh -c 'command -v efibootmgr >/dev/null 2>&1' &&
			[ -d /sys/firmware/efi/efivars ]; then
			if chroot "$mnt" efibootmgr --create --disk "$DISK" --part 1 \
				--label ZIGNOS --loader '\EFI\BOOT\BOOTX64.EFI' >/dev/null 2>&1; then
				echo "UEFI: registered a ZIGNOS boot entry (efibootmgr)"
			else
				echo "UEFI: efibootmgr could not add an entry (firmware may be read-only)"
			fi
		fi
	else
		# The chroot IS the target partition, so grub-install probes the
		# target /boot directly and embeds its search (no loop ambiguity).
		chroot "$mnt" grub-install --target=i386-pc --boot-directory=/boot "$DISK"
	fi
	umount_target_vfs
	rm -f "$grubcfg"

	phase finish
	progress 98 "仕上げています…"
	log "recreating runtime mount points in the image"
	mkdir -pv "$mnt"/{dev,proc,sys,run,tmp} "$mnt/var/tmp" "$mnt/var/lib/seedrng"
	chmod 1777 "$mnt/tmp" "$mnt/var/tmp"

	if [ "$ONLINE" = 1 ]; then
		# Do not leave source/build caches in the installed system.
		rm -rf "$mnt/var/cache/zpkg"
		find "$mnt/var/tmp" -mindepth 1 -maxdepth 1 -exec rm -rf {} + 2>/dev/null || true
	fi

	if [ "$UEFI" = 1 ]; then
		umount "$mnt/boot/efi"
		ESP_MOUNTED=0
	fi
	local has_sshd=0
	[ -x "$mnt/usr/sbin/sshd" ] && has_sshd=1
	umount "$mnt"
	TARGET_MOUNTED=0
	MNT=""
	rmdir "$mnt" 2>/dev/null || true

	phase done
	PROGRESS_COPIED=100
	PROGRESS_TOTAL=100
	progress 100 "完了しました"
	rm -f /run/zignos-install.mnt /run/zignos-install.total
	rm -f /run/zignos-install.plan
	log "done — ZIGNOS-INSTALL-COMPLETE"
	echo "Boot from $DISK and log in as $user."
	if [ "$LIVE" = 1 ] || [ "$ONLINE" = 1 ]; then
		echo "root is locked; use 'doas' (wheel) for administrative commands."
	fi
	if [ "$has_sshd" = 1 ]; then
		echo "SSH: ssh $user@<host>  (root SSH login is disabled)"
	else
		echo "SSH is not part of the minimal base: zpkg install openssh && rc-update add sshd default"
	fi
}

main "$@"
