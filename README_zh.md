# GBL Root Hawi

[English](README.md)

`gbl_root_hawi` 为**骁龙 8 Elite Gen 6 / 骁龙 8 Elite Extreme Gen 6** 芯片平台提供**伪回锁模块**及 Windows、Linux、Android 工具包。项目基于 [gbl_root_canoe](https://github.com/cvhhji/gbl_root_canoe)，沿用 BDS 菜单、EFI 工具、主题、语言切换和 WebUI。

模块修补原机 UefiSecApp 和 LinuxLoader，启动路径为：

```text
原厂 UEFI + 修补后的 UefiSecApp
  -> qmcs:/EFI/Boot/bds.efi
  -> persist:/efisp/boot.efi
  -> Android
```

`bds.efi` 位于已挂载的 qmcs 文件系统，Android 启动文件、菜单入口、工具和设置放在 `persist/efisp`。模块正常安装通过文件系统更新，不覆盖 qmcs 中的其他文件。

## 构建指南

### 构建环境

使用 Linux，安装 GCC、Clang、LLD、LLVM、Make、ZIP、Python 3、`uuid-dev` 和 `liblzma-dev`。Windows 工具需要 MinGW-w64 交叉编译，Android 工具和模块需要 Android NDK：

```sh
export NDK_PATH=/path/to/android-ndk
python3 -m pip install tree-sitter-language-pack==1.29.0
make -C submodules/uefi build tools
```

构建可分发工具包和模块不需要提供设备镜像。

### 构建目标

| 命令 | 产物 |
| --- | --- |
| `make target_toolkit_windows` | `targets/toolkit_windows/build/toolkit_windows.zip` |
| `make target_toolkit_linux` | `targets/toolkit_linux/build/toolkit_linux.zip` |
| `make target_toolkit_android` | `targets/toolkit_android/build/toolkit_android.zip` |
| `make target_magisk_module` | `targets/magisk_module/build/module_android.zip` |

[GitHub Actions](https://github.com/cvhhji/gbl_root_hawi/actions/workflows/build.yml) 分别提供 `toolkit_windows`、`toolkit_linux`、`toolkit_android` 和 `magisk_module` 四个附件。解压后直接得到运行文件，BDS 和原生工具随对应平台打包。

## 使用指南

### 1. 安装模块

设备需要 root，请使用没有 Baseband Guard 的内核，并尽量解锁设备 BL 使用。安装和模块操作按芯片平台识别，不限制设备型号：

| 芯片平台 | SoC 标识 |
| --- | --- |
| [骁龙 8 Elite Gen 6](https://www.qualcomm.com/smartphones/products/8-series/snapdragon-8-elite-gen-6-mobile-platform) | `SM8950` |
| [骁龙 8 Elite Extreme Gen 6](https://www.qualcomm.com/smartphones/products/8-series/snapdragon-8-elite-extreme-gen-6-mobile-platform) | `SM8975` |

设备仍需具备兼容的 UefiSecApp、Android 加载器、已挂载的 `qmcs` 文件系统及 `persist/efisp` 布局。写入前继续核对这些条件和镜像兼容性；同一芯片平台不代表所有固件均兼容，未知或损坏输入会停止处理。

通过 KernelSU、Magisk 或 APatch 安装 `magisk_module.zip`，按音量键完成选择：

1. **语言：**音量上中文，音量下英文；十秒未选择则保留当前语言。
2. **额外分区修补：**分别选择是否修补当前槽位的 first-stage（`init_boot`）与 `vendor_boot`。
3. **是否首次安装：**音量上处理当前槽位入口并布置启动文件；音量下只安装 OTA 更新管理模块。

更新已有 `boot.efi` 前会把旧内容保留为 `persist/efisp/boot_backup.efi`。日志和临时文件放在模块自身的 `tmp` 目录。

first-stage 按 ARM64 函数特征识别原版 `init` 或 root 引导保存的 `init.real`，覆盖官方 fstab 使用的独立密钥校验路径。旧版模块修补过的镜像可重新执行以补齐修复。保留其余 ramdisk 成员和 root 文件；未知或歧义布局会被拒绝。调试模式只生成 `tmp/first_stage_a.img` 或 `tmp/first_stage_b.img`。实际写入前，完整原镜像保存在模块 `backup/`，写后校验失败会尝试恢复。卸载模块或格式化 Data 前请另存备份；卸载不会恢复已修补分区。

### 2. 使用工具包

解压对应平台的工具包，把同一设备、同一固件的镜像放入包内 `images` 文件夹：

```text
images/
  uefisecapp.img
  android_esp.img
  qmcs.img
```

Windows 双击 `build.bat`；Linux 在文件管理器中选择“在终端运行” `build.sh`；Android 使用支持脚本的文件管理器打开 `build.sh` 并选择“执行”。均无需填写路径参数。逐个自动识别：有对应镜像就修补，没有就跳过，可以只放其中任意几个文件。没有 `android_esp.img` 时，也接受同目录的 `abl.img`，其次是已提取的 `LinuxLoader.efi`。

加载器结果与 Canoe 一样，直接生成在工具包内的 `efisp/boot.efi`，原始加载器和日志放在根目录的 `ABL_original.efi`、`patch_log.txt`。`uefisecapp.img` 和 `qmcs.img` 的修补结果均放在工具包根目录，只生成有对应输入的结果。重复运行会更新这些结果，保留已有菜单设置。Windows 完成或失败后窗口都会保留，便于查看结果。

需要指定其他路径时，仍可使用原有参数方式：

```sh
sh build.sh /path/to/uefisecapp.img /path/to/android_esp.img - /path/to/new-output
```

Windows 使用：

```bat
build.bat C:\images\uefisecapp.img C:\images\android_esp.img - C:\images\new-output
```

第三个参数可指定原始或已修补的 `qmcs.img`；填写 `-` 时只生成 qmcs 文件树。通过参数指定的输出目录必须是新目录。已识别的原厂和已修补输入均可处理，规范输出一致。

输出包括 `uefisecapp.img`、`qmcs/EFI/Boot/bds.efi`，以及含 `boot.efi`、入口、设置和 EFI 工具的 `efisp/`。工具包负责生成文件，设备安装需要手动完成；自动更新已挂载文件系统请使用模块。

### 3. OTA 更新

OTA 完成、重启前，打开模块 WebUI **BL Flasher**：

| 控件 | 操作 |
| --- | --- |
| 刷写到另一槽位 | 读取目标槽位自身的 UefiSecApp，修补并写回。 |
| 更新 qmcs | 同时更新 BDS 和启动文件，默认开启。 |
| 仅更新BDS和工具 | 更新 BDS 与 EFI 工具，保留 Android 启动文件和菜单设置。 |
| 修补 first-stage（init_boot） | 同时处理所选槽位自身的 first-stage 镜像；OTA 后需要在新固件保留该补丁时重新勾选。 |
| 修补当前槽位 | 开启“更新 qmcs”时，处理当前槽位 UefiSecApp、qmcs 和 `persist/efisp` 启动文件，可同时修补 first-stage 与 `vendor_boot`；关闭时只处理勾选的镜像。 |
| 调试模式 | 只在模块 `tmp` 生成文件，不写入分区。 |

目标槽位使用自己的 TA 和启动容器，不使用当前槽位的固件代替。启动文件需要更新时，保持“更新 qmcs”开启。

### 4. 启动菜单与工具

BDS 沿用 Canoe 的音量键菜单和 EFI 程序加载方式。Superfastboot 中选择 **返回** 即可直接回到启动菜单，无需重启。`Android Tools` 下提供 **Reboot Tools、BL Tools、ARB Tools**，正常更新会保留菜单语言和默认启动项。

### 5. 文件说明

| 文件 | 位置或用途 |
| --- | --- |
| `bds.efi` | `qmcs:/EFI/Boot/`，BDS 启动菜单。 |
| `boot.efi` | `persist:/efisp/`，修补后的 Android 启动文件。 |
| `boot_backup.efi` | 替换内容不同时保留的旧启动文件。 |
| `BOOTENTRIES` | 启动项列表，路径相对于 `persist/efisp`。 |
| `tools/ENTRIES` 和 `*Tools.efi` | EFI 工具子菜单。 |
| `settings.fat` | `persist/efisp` 下的菜单设置。 |
| `bin/` | 对应平台的提取和修补工具。 |

卸载模块会移除管理文件，已经写入 qmcs、persist 和 UefiSecApp 的启动内容仍保留。

## 来源

[更新日志](CHANGELOG.md) · [贡献者](Contributors.md) · [来源说明](NOTICE.md) · [许可证](LICENSE)
