# GBL Root Hawi

[中文](README_zh.md) · [Downloads](https://github.com/cvhhji/gbl_root_hawi/releases/latest) · [Wiki](https://github.com/cvhhji/gbl_root_hawi/wiki) · [Android app](https://github.com/cvhhji/gbl_root_manager)

Bootloader patches, a BDS boot menu, and image tools for Hawi. Adapted from [Canoe](https://github.com/cvhhji/gbl_root_canoe), using the device's own UefiSecApp and Android loader while preserving existing qmcs files. Maintained by zaomi.

```text
Stock UEFI + patched current-slot UefiSecApp
  -> qmcs:/EFI/Boot/bds.efi
  -> persist:/efisp/boot.efi
  -> Android
```

On Hawi, **BDS is a file in qmcs**. The Android loader is extracted from `android_esp`, patched, and installed as `persist/efisp/boot.efi`. Hawi does not downgrade ABL or copy UefiSecApp between slots.

## Compatibility

Platform detection accepts `SM8950` and `SM8975`, without a model whitelist. Root, compatible UefiSecApp and loader images, and mounted `qmcs` and `persist` filesystems are required. An unlocked bootloader is recommended. Baseband Guard in the kernel can block writes.

A matching SoC alone does not establish firmware compatibility. Image features, partitions, and qmcs geometry are checked before writes. OnePlus-specific warning patches are optional on other brands, including Xiaomi. The vendor_boot patch remains OnePlus-only.

## Downloads and installation

| Asset | Use |
| --- | --- |
| `magisk_module.zip` | Module and WebUI for KernelSU, Magisk, or APatch |
| `toolkit_windows.zip` | Windows image tools |
| `toolkit_linux.zip` | Linux image tools |
| `toolkit_android.zip` | Standalone Android arm64 tools |

Download from [Releases](https://github.com/cvhhji/gbl_root_hawi/releases/latest). [EFI Manager](https://github.com/cvhhji/gbl_root_manager/releases/latest) can deploy and manage components with root; no module is required first.

The module asks for a language, optional first-stage and vendor_boot patches, then an installation mode. First deployment patches the **current slot's own UefiSecApp**, writes BDS into qmcs, and builds `boot.efi` from that slot's android_esp. Module-only updates keep existing boot files. See [Installation](https://github.com/cvhhji/gbl_root_hawi/wiki/Installation).

## Image tools

Put images from the same device and firmware in the toolkit's `images/` directory:

```text
images/
  uefisecapp.img
  android_esp.img
  qmcs.img
```

Double-click `build.bat` on Windows, run `bash build.sh` on Linux, or execute `build.sh` in an Android file manager. Each available input is processed; missing inputs are skipped. Loader inputs are tried in this order: `android_esp.img`, `abl.img`, `LinuxLoader.efi`.

Patched `uefisecapp.img` and `qmcs.img` go to the toolkit root; `boot.efi` goes to `efisp/`. The root also contains `ABL_original.efi` and `patch_log.txt`. Repeated runs preserve existing menu settings. Toolkits generate files for manual installation; use the module or app to update mounted phone filesystems. See [Toolkits](https://github.com/cvhhji/gbl_root_hawi/wiki/Toolkits).

## Partition patches and OTA

The first-stage patch changes initial mount verification in `init_boot`, allowing modified checked partitions to be mounted. It supports stock `init` and root's saved `init.real`, preserving the rest of the ramdisk. The vendor_boot patch changes how `oplus_secure_guard_new` is loaded and is **for OnePlus devices only**. Both patches are optional.

After an OTA and before rebooting, patch the other slot's own UefiSecApp and refresh `boot.efi` from its android_esp. Slot A targets B; B targets A. Update qmcs is enabled by default. Select first-stage and vendor_boot if needed for the new firmware. Both the module and app can repeat the operation and verify each write by readback. See [OTA](https://github.com/cvhhji/gbl_root_hawi/wiki/OTA).

The module does not retain partition-image backups. EFI Manager can export backups to Downloads when its optional switch is enabled; it is off by default.

## Boot menu and files

BDS clears the input queue after partition discovery and checks Volume Up for two seconds. Earlier queued keys are discarded. Normal UFS discovery uses a single BlockIo scan, with legacy UFS queries retained for unresolved LUNs. Unknown physical mappings are not guessed.

Use volume keys to select and the power key to confirm. Android Tools includes Reboot Tools, BL Tools, and ARB Tools. Return, at the bottom of Superfastboot, goes back to the boot menu without rebooting.

| File | Location |
| --- | --- |
| BDS | `/mnt/vendor/qmcs/EFI/Boot/bds.efi` |
| Android loader | `/mnt/vendor/persist/efisp/boot.efi` |
| Previous-loader entry | `persist/efisp/boot_backup.efi`, retained when replacing different content |
| Entries and tools | `persist/efisp/BOOTENTRIES`, `persist/efisp/tools/` |
| Menu settings | `persist/efisp/settings.fat` |
| Module log | `tmp/flash.log` inside the module |

Normal deployment updates qmcs through its filesystem. Uninstalling the module leaves the deployed firmware and boot files in place.

## Building

Use Linux with GCC, Clang, LLD, LLVM, Make, ZIP, Python 3, `uuid-dev`, `liblzma-dev`, and `libssl-dev`. Windows targets require MinGW-w64; Android targets require the NDK. Device images are not needed to build packages.

```sh
export NDK_PATH=/path/to/android-ndk
python3 -m pip install tree-sitter-language-pack==0.11.0 tree-sitter==0.25.2
make -C submodules/uefi build tools
make target_magisk_module
```

Other targets: `target_toolkit_windows`, `target_toolkit_linux`, `target_toolkit_android`, and `target_android_app_payload`. See [Building](https://github.com/cvhhji/gbl_root_hawi/wiki/Building).

[Changelog](CHANGELOG.md) · [Contributors](Contributors.md) · [Source notices](NOTICE.md) · [License](LICENSE)
