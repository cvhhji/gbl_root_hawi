# GBL Root Hawi

[中文版](README_zh.md)

`gbl_root_hawi` builds the **伪回锁** module and Windows, Linux and Android toolkits for the **Snapdragon 8 Elite Gen 6 / Snapdragon 8 Elite Extreme Gen 6** chipset platforms. It is based on [gbl_root_canoe](https://github.com/cvhhji/gbl_root_canoe), retaining its BDS menu, EFI tools, themes, language selection and WebUI.

The module patches the device's UefiSecApp and LinuxLoader. The boot path is:

```text
Stock UEFI + patched UefiSecApp
  -> qmcs:/EFI/Boot/bds.efi
  -> persist:/efisp/boot.efi
  -> Android
```

The mounted `qmcs` filesystem holds `bds.efi`; `persist/efisp` holds the Android loader, boot entries, tools and menu settings. Normal module installation updates files on the mounted filesystem and preserves the other qmcs files.

## Builder Guide

### Prerequisites

Build on Linux with GCC, Clang, LLD, LLVM, Make, ZIP, Python 3, `uuid-dev` and `liblzma-dev`. Windows cross-compilation also needs MinGW-w64. Android builds need an Android NDK:

```sh
export NDK_PATH=/path/to/android-ndk
python3 -m pip install tree-sitter-language-pack==1.29.0
make -C submodules/uefi build tools
```

Device images are not required to build the distributable packages.

### Build Targets

| Command | Output |
| --- | --- |
| `make target_toolkit_windows` | `targets/toolkit_windows/build/toolkit_windows.zip` |
| `make target_toolkit_linux` | `targets/toolkit_linux/build/toolkit_linux.zip` |
| `make target_toolkit_android` | `targets/toolkit_android/build/toolkit_android.zip` |
| `make target_magisk_module` | `targets/magisk_module/build/module_android.zip` |

[GitHub Actions](https://github.com/cvhhji/gbl_root_hawi/actions/workflows/build.yml) provides the same four packages as `toolkit_windows`, `toolkit_linux`, `toolkit_android` and `magisk_module`. Each artifact ZIP contains its files directly. BDS and the native patching tools are included in these packages.

## User Guide

### 1. Using the Module

The module requires root. Use a kernel without Baseband Guard and an unlocked bootloader whenever possible. Installation and module operations identify the chipset platform without restricting the device model:

| Chipset platform | SoC identifier |
| --- | --- |
| [Snapdragon 8 Elite Gen 6](https://www.qualcomm.com/smartphones/products/8-series/snapdragon-8-elite-gen-6-mobile-platform) | `SM8950` |
| [Snapdragon 8 Elite Extreme Gen 6](https://www.qualcomm.com/smartphones/products/8-series/snapdragon-8-elite-extreme-gen-6-mobile-platform) | `SM8975` |

The device must have a compatible UefiSecApp and Android loader, a mounted `qmcs` filesystem and the `persist/efisp` layout. These checks remain active; sharing a chipset does not establish firmware compatibility. Unknown or damaged images stop the operation before writing.

Install `magisk_module.zip` through KernelSU, Magisk or APatch. Use the volume keys to select:

1. **Language:** volume up for Chinese, volume down for English. After ten seconds the current language is retained.
2. **Optional partition patches:** independently enable or skip first-stage (`init_boot`) and `vendor_boot`. These choices apply to the current slot.
3. **First installation:** volume up prepares the current-slot entry and places the boot files; volume down installs the OTA management module only.

Replacing an existing `boot.efi` saves its previous contents as `persist/efisp/boot_backup.efi`. Logs and temporary files use the module's own `tmp` directory.

First-stage patching identifies supported ARM64 functions in stock `init` or an `init.real` preserved by a root wrapper, including the separate key verification path used by stock fstab entries. Reapply it to upgrade images patched by an older module. Other ramdisk entries and root files remain unchanged; unknown or ambiguous layouts are rejected. Debug mode saves `tmp/first_stage_a.img` or `tmp/first_stage_b.img` without writing a partition. Before a changed image is written, the full original is retained in the module's `backup/` directory; failed readback triggers restoration. Keep that backup before uninstalling or formatting Data. Uninstalling does not restore patched partitions.

### 2. Using the Toolkits

Extract the package for your platform and put the same device and firmware's images in its `images` folder:

```text
images/
  uefisecapp.img
  android_esp.img
  qmcs.img
```

Double-click `build.bat` on Windows. On Linux, run `build.sh` with your file manager's **Run in Terminal** action. On Android, open `build.sh` with a script-capable file manager and choose **Execute**. No path arguments are needed. Each image is detected independently: present images are patched and missing images are skipped. You can supply any subset. If `android_esp.img` is absent, the launcher also accepts `abl.img`, then `LinuxLoader.efi`, in that order.

Like Canoe, the loader result is `efisp/boot.efi` directly under the extracted toolkit, with `ABL_original.efi` and `patch_log.txt` at its root. UefiSecApp and qmcs results are `uefisecapp.img` and `qmcs.img` at the toolkit root. Each result is generated only when its corresponding input is present. Existing menu settings are retained. The Windows window remains open to show the result.

For custom input paths, the original command-line form remains available:

```sh
sh build.sh /path/to/uefisecapp.img /path/to/android_esp.img - /path/to/new-output
```

On Windows:

```bat
build.bat C:\images\uefisecapp.img C:\images\android_esp.img - C:\images\new-output
```

The third argument is optional `qmcs.img` input; `-` generates the qmcs file tree without rebuilding an image. A directory explicitly supplied through arguments must be new. Known stock and already-patched inputs are accepted and produce the same canonical patched files.

Outputs include `uefisecapp.img`, `qmcs/EFI/Boot/bds.efi` and `efisp/` with `boot.efi`, entries, settings and EFI tools. The toolkit generates files; installation on the device is manual. Use the module for the automated mounted-filesystem installation flow.

### 3. OTA Upgrade

After an OTA completes and before rebooting, open **BL Flasher** in the module WebUI:

| Control | Operation |
| --- | --- |
| Flash To Other Slot | Patch and write the target slot's own UefiSecApp. |
| Update qmcs | Also update BDS and the boot files. Enabled by default. |
| Update BDS & Tools Only | Update BDS and EFI tools while retaining Android's loader and saved settings. |
| Patch first-stage (init_boot) | Include the selected slot's own first-stage image. Reapply after an OTA to retain the patch on new firmware. |
| Patch Current Slot | With Update qmcs enabled, update the current slot's UefiSecApp, qmcs and `persist/efisp` boot files, optionally including first-stage and `vendor_boot`. With it disabled, patch only the selected images. |
| Debug Mode | Generate files in module `tmp` without writing partitions. |

The inactive slot uses its own TA and loader container. Files from the active slot are not copied over as a substitute. Keep **Update qmcs** enabled when the boot files need refreshing.

### 4. Boot Menu and Tools

BDS retains Canoe's volume-key menu and EFI application loading. In Superfastboot, select **Back** to return to the boot menu without rebooting. `Android Tools` contains **Reboot Tools**, **BL Tools** and **ARB Tools**. Language and default-entry settings are retained across normal updates.

### 5. File Reference

| File | Location / purpose |
| --- | --- |
| `bds.efi` | `qmcs:/EFI/Boot/`, the BDS menu. |
| `boot.efi` | `persist:/efisp/`, the patched Android loader. |
| `boot_backup.efi` | The previous loader, retained when its replacement differs. |
| `BOOTENTRIES` | Boot entry list, with paths relative to `persist/efisp`. |
| `tools/ENTRIES` and `*Tools.efi` | The EFI tools submenu. |
| `settings.fat` | Menu settings under `persist/efisp`. |
| `bin/` | Platform-native extraction and patching tools. |

Uninstalling the module removes its management files. Boot files already written to qmcs, persist and UefiSecApp remain in place.

## Sources

[Changelog](CHANGELOG.md) · [Contributors](Contributors.md) · [Source notices](NOTICE.md) · [License](LICENSE)
