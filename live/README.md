# ZIGNOS Live ISO build

デスクトップ Live ISO を組み立てるスクリプト一式。実行中の ZIGNOS デスクトップを
`/var/tmp/desktop-live/root` にステージし、squashfs・initramfs・BIOS/UEFI の
El Torito イメージ・ハイブリッド ISO を作る。すべて root で実行する。

## ファイル

| ファイル | 内容 |
|---|---|
| `stage-desktop.sh` | 実行中のデスクトップを `/var/tmp/desktop-live/root` にコピー |
| `sanitize-desktop.sh` | ステージした root からホスト固有の情報を除去(冪等) |
| `build-desktop-iso.sh` | initramfs・squashfs(gzip)・EFI イメージ・ISO ツリーを `/var/tmp/desktop-live/iso` に作成 |
| `make-iso.py` | ISO9660 + BIOS/UEFI El Torito の ISO を pycdlib で作成 |
| `build-root.sh` | 旧来のオールインワン build スクリプト(参考) |
| `init` | initramfs の `/init`。`LABEL="ZIGNOSLIVE"` を探して squashfs を overlay でマウント |
| `grub.cfg` | BIOS / UEFI 共通の GRUB メニュー |
| `zignos-install` / `zignos-installer` | Live root に導入するインストーラー。リポジトリ直下の `zignos-install.sh` / `zignos-installer.sh` と同期する |
| `zignos-gui-install` | GUI から `doas` で呼ばれる root ヘルパー(設定検証・進捗公開) |
| `zignos-installer-gui.desktop` | Live セッションのデスクトップ/メニュー用 GUI ランチャー |
| `zignos-installer.desktop` | アプリケーションメニュー用の TUI ランチャー(フォールバック) |
| `gui/` | Qt 6 / QML の GUI インストーラ。`gui/build.sh` でビルドする |

## 前提

- ZIGNOS の testing デスクトップ(Plasma / GRUB / zpkg が入っていること)
- Qt 6 の開発ファイル(`Core` / `Gui` / `Qml` / `Quick` / `QuickControls2`)、CMake、Ninja
- `grub-mkimage` / `grub-mkstandalone`、`mkfs.vfat`、`mount`、`mksquashfs`
- `pycdlib`(ISO 作成)、`xorriso`(ハイブリッド ISO)
- `/var/tmp/desktop-live/root`(ステージ先)と `/var/tmp/desktop-live/iso`(出力)
- eMMC へインストールする場合は MMC/SDHCI を組み込んだカーネルが必要
  (`zignos-recipes` の `core/linux/x86_64-generic.config` に含まれる)

`build-desktop-iso.sh` の `KVER` は実行中のカーネル(`uname -r`)が既定で、
環境変数で上書きできる。`MKSQUASHFS` はビルドホストのパスに合わせて
`MKSQUASHFS=...` で指定する。ホストにインストールせず `zpkg build linux` の
destroot を使う場合は `KVER` に加えて `VMLINUZ=<destroot>/boot/vmlinuz` と
`MODDIR=<destroot>/lib/modules/<ver>` を指定する。

## ビルド

```sh
# 0. GUI インストーラをビルド(ホストの Qt 6 を使う)
./gui/build.sh
# 1. 実行中のデスクトップをステージ
sudo ./stage-desktop.sh
# 2. ホスト固有の情報を除去 + GUI / TUI を導入
sudo ./sanitize-desktop.sh
# 3. squashfs / initramfs / EFI / ISO ツリー
sudo ./build-desktop-iso.sh
# 4. ISO9660 + El Torito(CD/DVD 用)
TREE=/var/tmp/desktop-live/iso python3 make-iso.py /var/tmp/zignos-live.iso
# 5. USB 起動用ハイブリッド ISO(MBR/GPT/ESP)。rootfs は 4 GiB 未満必須
grub-mkrescue --volid=ZIGNOSLIVE -o /var/tmp/zignos-live-usb.iso \
  /var/tmp/desktop-live/iso
```

`sanitize-desktop.sh` は `gui/build/zignos-installer-gui` が無いと停止する。
GUI はデスクトップのアイコンとアプリケーションメニューに、TUI はメニューの
フォールバックとして入る。GUI は `live` ユーザーで動き、インストール開始時だけ
`doas -n /usr/sbin/zignos-gui-install` を使う。USB ハイブリッド ISO のため、
sanitize は任意の Firefox と日本語/英語以外の翻訳を削除し、rootfs を 4 GiB
未満に保つ。オンラインインストールは Phase B で、GUI では「準備中」表示。

### 環境変数

| 変数 | 既定 | 内容 |
|---|---|---|
| `SOURCE_USER` | `zignos` | Live root から削除するホストのユーザー名。ビルドホストのアカウントを指定する |
| `LIVE_SANITIZE_PATTERNS` | 空 | `/etc` などを走査する追加パターン(ユーザー名・ホスト名・IP 前置・秘密情報)。**ローカルの値はコミットしない** |
| `TREE` | `/var/tmp/live-iso` | `make-iso.py` が読む ISO ツリー |
| `BUILD` | スクリプトのディレクトリ | `build-desktop-iso.sh` / `build-root.sh` が使う |

例:

```sh
sudo SOURCE_USER=youruser \
  LIVE_SANITIZE_PATTERNS="youruser yourhost 10.0.0. your-secret" \
  ./stage-desktop.sh
```

## ハイブリッド ISO(USB 起動)

`make-iso.py` が作る ISO は **CD/DVD 用**(ISO9660 + El Torito)で、MBR/GPT を
持たないため USB に `dd` しても起動しない。USB 起動には xorriso で MBR と
GPT/ESP を追加する:

```sh
xorriso -as mkisofs -o /var/tmp/zignos-live-hybrid.iso \
  -volid ZIGNOSLIVE -iso-level 3 -J -joliet-long \
  -b boot/grub/i386-pc/eltorito.img -no-emul-boot -boot-load-size 4 \
  -boot-info-table --grub2-boot-info \
  -eltorito-alt-boot -eltorito-platform efi -e efi.img -no-emul-boot \
  -isohybrid-mbr /usr/lib/grub/i386-pc/boot_hybrid.img \
  -isohybrid-gpt-basdat \
  /var/tmp/desktop-live/iso
```

- **`-isohybrid-gpt-basdat` は `-isohybrid-mbr` と組み合わせないと GPT が作られない**
  (`--grub2-mbr` では GPT が付かない)
- ボリュームラベルは `ZIGNOSLIVE` にする。initramfs の `init` が
  `blkid` の `LABEL="ZIGNOSLIVE"` で起動メディアを探すため
- USB は 8 GB 以上を推奨(ISO は約 4.4 GB)

## 検証

`-cdrom` だけでは El Torito 経由の確認にしかならず、USB 起動の欠陥を見逃す。
QEMU では **USB ストレージとして**接続し、BIOS(SeaBIOS)と UEFI(OVMF)の
両方で GRUB から起動することを確認する:

```sh
qemu-system-x86_64 -machine q35,accel=tcg,hpet=off -m 3072 -smp 4 \
  -device qemu-xhci,id=xhci \
  -drive if=none,id=usb,file=zignos-live-hybrid.iso,format=raw,readonly=on \
  -device usb-storage,drive=usb,bus=xhci.0 \
  -serial tcp:127.0.0.1:5555,server=on,wait=on -display none
```

UEFI は `-drive if=pflash,format=raw,readonly=on,file=edk2-x86_64-code.fd` を足す。
起動後、シリアルに `ZIGNOS Live: medium /dev/sda` が出ればメディアを認識している。
