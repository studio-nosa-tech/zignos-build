#!/usr/bin/env python3
"""Assemble the ZIGNOS Live ISO (BIOS El Torito + UEFI El Torito)."""
import os
import sys

import pycdlib
from pycdlib import isohybrid

TREE = os.environ.get("TREE", "/var/tmp/live-iso")
OUT = sys.argv[1] if len(sys.argv) > 1 else "/var/tmp/zignos-live.iso"
# A USB-bootable ISO needs an MBR (BIOS) and a GPT/ESP (UEFI) in addition to
# El Torito. GRUB's boot_hybrid.img is the same MBR xorriso uses with
# -isohybrid-mbr; pycdlib writes the MBR/GPT around the ISO.
BOOT_HYBRID = os.environ.get(
    "BOOT_HYBRID", "/usr/lib/grub/i386-pc/boot_hybrid.img"
)
HYBRID = os.environ.get("HYBRID", "0") == "1"


def add_hybrid(iso):
    if not HYBRID:
        return
    if not os.path.isfile(BOOT_HYBRID):
        print("make-iso: %s not found; writing a CD-only ISO" % BOOT_HYBRID,
              file=sys.stderr)
        return
    hybrid = isohybrid.IsoHybrid()
    hybrid.new(
        efi=True,          # GPT + ESP for UEFI USB boot
        mac=False,
        part_entry=1,
        mbr_id=None,
        part_offset=0,
        geometry_sectors=32,
        geometry_heads=64,
        part_type=0,
    )
    with open(BOOT_HYBRID, "rb") as f:
        hybrid.mbr = f.read(512)
    iso.isohybrid_mbr = hybrid


def add_i386_pc(iso):
    """Add boot/grub/{grub.cfg,i386-pc/*} for the BIOS El Torito entry."""
    grub_dir = os.path.join(TREE, "boot/grub")
    pc_dir = os.path.join(grub_dir, "i386-pc")
    iso.add_directory("/BOOT/GRUB", rr_name="grub", joliet_path="/boot/grub")
    iso.add_directory(
        "/BOOT/GRUB/I386_PC", rr_name="i386-pc", joliet_path="/boot/grub/i386-pc"
    )
    iso.add_file(
        os.path.join(grub_dir, "grub.cfg"),
        "/BOOT/GRUB/GRUB.CFG;1",
        rr_name="grub.cfg",
        joliet_path="/boot/grub/grub.cfg",
    )
    font = os.path.join(grub_dir, "zignos-jp.pf2")
    if os.path.isfile(font):
        iso.add_file(
            font,
            "/BOOT/GRUB/ZIGNOS_JP.PF2;1",
            rr_name="zignos-jp.pf2",
            joliet_path="/boot/grub/zignos-jp.pf2",
        )
    for name in sorted(os.listdir(pc_dir)):
        path = os.path.join(pc_dir, name)
        if not os.path.isfile(path):
            continue
        iso.add_file(
            path,
            "/BOOT/GRUB/I386_PC/%s;1" % name.upper().replace("-", "_"),
            rr_name=name,
            joliet_path="/boot/grub/i386-pc/%s" % name,
        )


def main():
    iso = pycdlib.PyCdlib()
    iso.new(interchange_level=3, joliet=3, rock_ridge="1.09", vol_ident="ZIGNOSLIVE")
    add_hybrid(iso)
    iso.add_directory("/BOOT", rr_name="boot", joliet_path="/boot")
    iso.add_directory("/LIVE", rr_name="live", joliet_path="/live")

    iso.add_file(
        os.path.join(TREE, "boot/vmlinuz"),
        "/BOOT/VMLINUZ.;1",
        rr_name="vmlinuz",
        joliet_path="/boot/vmlinuz",
    )
    iso.add_file(
        os.path.join(TREE, "boot/initramfs.img"),
        "/BOOT/INITRAM.IMG;1",
        rr_name="initramfs.img",
        joliet_path="/boot/initramfs.img",
    )
    iso.add_file(
        os.path.join(TREE, "live/rootfs.squashfs"),
        "/LIVE/ROOTFS.SQU;1",
        rr_name="rootfs.squashfs",
        joliet_path="/live/rootfs.squashfs",
    )
    firmware = os.path.join(TREE, "live/firmware.squashfs")
    if os.path.isfile(firmware):
        iso.add_file(
            firmware,
            "/LIVE/FIRMWAR.SQU;1",
            rr_name="firmware.squashfs",
            joliet_path="/live/firmware.squashfs",
        )
    iso.add_file(
        os.path.join(TREE, "efi.img"),
        "/EFI.IMG;1",
        rr_name="efi.img",
        joliet_path="/efi.img",
    )

    # BIOS first (default entry), UEFI second. The firmware picks the
    # entry that matches its platform id.
    add_i386_pc(iso)
    iso.add_eltorito(
        "/BOOT/GRUB/I386_PC/ELTORITO.IMG;1",
        platform_id=0,
        media_name="noemul",
        boot_load_size=4,
        boot_info_table=True,
    )
    iso.add_eltorito("/EFI.IMG;1", efi=True, platform_id=0xEF)

    iso.write(OUT)
    iso.close()
    print("wrote %s (%d bytes)" % (OUT, os.path.getsize(OUT)))


if __name__ == "__main__":
    main()
