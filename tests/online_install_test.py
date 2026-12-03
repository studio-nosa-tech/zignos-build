#!/usr/bin/env python3
"""Minimal end-to-end test for the ZIGNOS online installer.

This boots a Live ISO in QEMU, serves a stage3 tarball over HTTP to the
guest, runs the root helper in ``mode=online`` and checks the installed
target. It is intended for a Linux build host with KVM and internet access
(the target's zpkg build downloads kernel/GRUB sources from upstream).

Example:
  sudo python3 zignos-build/tests/online_install_test.py \
    --iso /var/tmp/zignos-live-usb.iso \
    --stage3 /path/to/zignos-stage3-20261129-r22-x86_64.tar.xz \
    --target /var/tmp/online-target.raw \
    --firmware uefi

The test uses the stage3's bundled stable recipes (no zpkg sync). It builds
only linux, grub and doas by default so it can finish in a reasonable time;
Plasma/Tessa builds are intentionally not part of this smoke test.
"""
import argparse
import hashlib
import http.server
import os
import pathlib
import re
import socket
import subprocess
import sys
import threading
import time

ANSI = re.compile(rb"\x1b\[[0-9;?]*[A-Za-z]|\x1b\][^\x07]*\x07|\r")


class Serial:
    def __init__(self, port):
        self.sock = socket.create_connection(("127.0.0.1", port), timeout=20)
        self.sock.settimeout(0.5)
        self.text = ""

    def drain(self, seconds):
        end = time.time() + seconds
        while time.time() < end:
            try:
                chunk = self.sock.recv(8192)
            except socket.timeout:
                continue
            if not chunk:
                break
            sys.stdout.buffer.write(chunk)
            sys.stdout.buffer.flush()
            self.text += ANSI.sub(b"", chunk).decode("utf-8", "replace")
            if len(self.text) > 300000:
                self.text = self.text[-150000:]

    def wait_for(self, needle, timeout):
        end = time.time() + timeout
        while time.time() < end:
            if needle in self.text:
                return True
            self.drain(0.5)
        return needle in self.text

    def send(self, line):
        self.text = ""
        self.sock.sendall(line.encode() + b"\r")
        time.sleep(0.4)
        self.drain(0.4)


class QuietHandler(http.server.SimpleHTTPRequestHandler):
    def log_message(self, *_args):
        pass


def sha256_file(path):
    h = hashlib.sha256()
    with open(path, "rb") as fh:
        for chunk in iter(lambda: fh.read(1024 * 1024), b""):
            h.update(chunk)
    return h.hexdigest()


def serve(directory, port):
    handler = lambda *a, **kw: QuietHandler(*a, directory=str(directory), **kw)
    server = http.server.ThreadingHTTPServer(("0.0.0.0", port), handler)
    thread = threading.Thread(target=server.serve_forever, daemon=True)
    thread.start()
    return server


def qemu_command(args, root_part):
    qemu = args.qemu
    cmd = [
        qemu,
        "-machine", "q35,accel=%s,hpet=off" % args.accel,
        "-m", str(args.memory),
        "-smp", str(args.cpus),
        "-device", "qemu-xhci,id=xhci",
        "-drive", "if=none,id=usb,file=%s,format=raw,readonly=on" % args.iso,
        "-device", "usb-storage,drive=usb,bus=xhci.0",
        "-netdev", "user,id=net0",
        "-device", "virtio-net-pci,netdev=net0",
        "-drive", "file=%s,if=none,id=nvme0,format=raw" % args.target,
        "-device", "nvme,serial=deadbeef,drive=nvme0",
        "-serial", "tcp:127.0.0.1:%d,server=on,wait=on" % args.port,
        "-display", "none",
        "-no-reboot",
    ]
    if args.firmware == "uefi":
        cmd += ["-drive", "if=pflash,format=raw,readonly=on,file=%s" % args.ovmf]
    return cmd


def send_heredoc(ser, path, lines):
    ser.send("cat > %s <<'EOF'" % path)
    for line in lines:
        ser.send(line)
    ser.send("EOF")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--iso", required=True)
    parser.add_argument("--stage3", required=True)
    parser.add_argument("--target", required=True)
    parser.add_argument("--firmware", choices=["uefi", "bios"], default="uefi")
    parser.add_argument("--ovmf", default="/usr/share/OVMF/OVMF_CODE.fd")
    parser.add_argument("--qemu", default="qemu-system-x86_64")
    parser.add_argument("--accel", choices=["kvm", "tcg"], default="kvm")
    parser.add_argument("--memory", type=int, default=8192)
    parser.add_argument("--cpus", type=int, default=4)
    parser.add_argument("--port", type=int, default=5555)
    parser.add_argument("--http-port", type=int, default=8000)
    parser.add_argument("--stage3-name", default=None,
                        help="URL filename (default: the stage3 basename)")
    parser.add_argument("--timeout", type=int, default=5400)
    args = parser.parse_args()

    stage3 = pathlib.Path(args.stage3).resolve()
    if not stage3.is_file():
        parser.error("stage3 not found: %s" % stage3)
    target = pathlib.Path(args.target).resolve()
    if not target.exists():
        target.parent.mkdir(parents=True, exist_ok=True)
        with open(target, "wb") as fh:
            fh.truncate(20 * 1024 * 1024 * 1024)
    if not pathlib.Path(args.iso).is_file():
        parser.error("ISO not found: %s" % args.iso)
    if args.firmware == "uefi" and not pathlib.Path(args.ovmf).is_file():
        parser.error("OVMF not found: %s (use --ovmf PATH)" % args.ovmf)
    if args.accel == "tcg":
        print("warning: TCG makes a kernel source build very slow", file=sys.stderr)

    name = args.stage3_name or stage3.name
    size = stage3.stat().st_size
    sha = sha256_file(stage3)
    httpd = serve(stage3.parent, args.http_port)
    qemu = None
    try:
        cmd = qemu_command(args, 2 if args.firmware == "uefi" else 1)
        print("+ " + " ".join(cmd), file=sys.stderr)
        qemu = subprocess.Popen(cmd)
        ser = Serial(args.port)
        if not ser.wait_for("root@zignos-live", 300):
            print("live root prompt not found", file=sys.stderr)
            return 1

        send_heredoc(ser, "/etc/zignos-online.conf", [
            "ONLINE_RELEASE=test",
            "ONLINE_CHANNEL=stable",
            "STAGE3_URL=http://10.0.2.2:%d/%s" % (args.http_port, name),
            "STAGE3_SHA256=%s" % sha,
            "STAGE3_SIZE=%d" % size,
        ])
        send_heredoc(ser, "/tmp/online.conf", [
            "run=test-online",
            "mode=online",
            "firmware=%s" % args.firmware,
            "hostname=onlinetest",
            "user=test",
            "password=testpass",
            "locale=en_US.UTF-8",
            "keymap=us",
            "timezone=UTC",
            "plasma=0",
            "kde_apps=0",
            "tessa=0",
            "flatpak=0",
            "ssh=0",
            "network=0",
        ])
        # QEMU user networking provides DNS at 10.0.2.3. The engine copies
        # the Live resolv.conf into the target before zpkg downloads sources.
        ser.send("printf 'nameserver 10.0.2.3\\n' > /etc/resolv.conf")
        ser.send("/usr/sbin/zignos-gui-install --disk /dev/nvme0n1 "
                 "--run test-online < /tmp/online.conf > /tmp/online.out 2>&1 &")
        ser.send("sh -c 'while ! grep -q ZIGNOS-INSTALL-COMPLETE "
                 "/var/log/zignos-install.log 2>/dev/null; do sleep 5; done; "
                 "echo ONLINE-DONE' &")
        if not ser.wait_for("ONLINE-DONE", args.timeout):
            print("online install did not finish", file=sys.stderr)
            ser.send("tail -60 /var/log/zignos-install.log 2>/dev/null; "
                     "cat /run/zignos-gui/status 2>/dev/null")
            ser.drain(5)
            return 1

        part = "/dev/nvme0n1p%d" % (2 if args.firmware == "uefi" else 1)
        grub = "x86_64-efi" if args.firmware == "uefi" else "i386-pc"
        ser.send(
            "mkdir -p /mnt/target && mount %s /mnt/target && "
            "test -f /mnt/target/boot/vmlinuz && "
            "test -f /mnt/target/boot/initramfs.img && "
            "test -d /mnt/target/usr/lib/grub/%s && "
            "grep -q onlinetest /mnt/target/etc/hostname && "
            "grep -q ZIGNOS /mnt/target/etc/os-release && "
            "test -f /mnt/target/etc/doas.conf && echo TARGET-OK || "
            "echo TARGET-FAIL; umount /mnt/target 2>/dev/null || true" % (part, grub)
        )
        if not ser.wait_for("TARGET-OK", 60):
            print("target verification failed", file=sys.stderr)
            return 1
        print("online install test OK", file=sys.stderr)
        return 0
    finally:
        httpd.shutdown()
        if qemu is not None and qemu.poll() is None:
            qemu.terminate()
            try:
                qemu.wait(timeout=20)
            except subprocess.TimeoutExpired:
                qemu.kill()


if __name__ == "__main__":
    sys.exit(main())
