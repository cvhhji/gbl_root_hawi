# GBL Root Hawi

[English](README.md) · [下载](https://github.com/cvhhji/gbl_root_hawi/releases/latest) · [使用文档](https://github.com/cvhhji/gbl_root_hawi/wiki) · [Android 应用](https://github.com/cvhhji/gbl_root_manager)

Hawi 平台的伪回锁模块、BDS 启动菜单和镜像修补工具。项目从 [Canoe](https://github.com/cvhhji/gbl_root_canoe) 适配，使用原机 UefiSecApp 和 Android 加载器，保留 qmcs 中的原有文件。作者：zaomi。

```text
原厂 UEFI + 修补后的本槽 UefiSecApp
  -> qmcs:/EFI/Boot/bds.efi
  -> persist:/efisp/boot.efi
  -> Android
```

Hawi 的 **BDS 写入 qmcs 目录**。`boot.efi` 从当前固件的 `android_esp` 提取、修补后放入 `persist/efisp`。Hawi 不降级 ABL，也不把当前槽的 UefiSecApp 复制到另一槽。

## 适用范围

按芯片平台识别 `SM8950`、`SM8975`，不限制设备型号。设备需要 root、兼容的 UefiSecApp 与加载器，以及已挂载的 `qmcs` 和 `persist`。请尽量解锁设备 BL 使用；内核中的 Baseband Guard 可能阻止写入。

同芯片不代表所有固件都兼容。工具会检查输入特征、分区和 qmcs 的文件系统几何；无法确认时停止处理。小米等其他品牌跳过一加专用加载器警告补丁，vendor_boot 修补仍仅限一加。

## 下载与安装

| 文件 | 用途 |
| --- | --- |
| `magisk_module.zip` | KernelSU、Magisk、APatch 模块及 WebUI |
| `toolkit_windows.zip` | Windows 一键镜像修补 |
| `toolkit_linux.zip` | Linux 工具包 |
| `toolkit_android.zip` | Android arm64 独立工具包 |

从 [Release](https://github.com/cvhhji/gbl_root_hawi/releases/latest) 下载。也可安装 [EFI Manager](https://github.com/cvhhji/gbl_root_manager/releases/latest)，获取 root 后直接部署和管理，无需先装模块。

模块安装时依次选择语言、first-stage、vendor_boot，再选择是否首次部署。首次部署处理**当前槽自身的 UefiSecApp**，将 BDS 写入 qmcs，并从该槽 android_esp 生成 `boot.efi`。仅更新模块会保留现有启动文件。具体步骤见 [安装指南](https://github.com/cvhhji/gbl_root_hawi/wiki/Installation)。

## 一键修补工具

把同一设备、同一固件的镜像放入工具包的 `images/`：

```text
images/
  uefisecapp.img
  android_esp.img
  qmcs.img
```

Windows 双击 `build.bat`；Linux 运行 `bash build.sh`；Android 用支持脚本的文件管理器执行 `build.sh`。**有哪个镜像就处理哪个，没有就跳过**。加载器输入按 `android_esp.img`、`abl.img`、`LinuxLoader.efi` 的顺序查找。

输出的 `uefisecapp.img`、`qmcs.img` 在工具包根目录，`boot.efi` 在 `efisp/`。`ABL_original.efi` 和 `patch_log.txt` 也在根目录。重复执行保留已有菜单设置。工具包只生成文件，手机上自动更新已挂载目录请使用模块或应用。见 [工具包](https://github.com/cvhhji/gbl_root_hawi/wiki/Toolkits)。

## 分区修补与 OTA

first-stage 修补 `init_boot` 中 Android 首次挂载阶段的校验，使修改过、受校验的分区也能挂载。支持官方 `init` 和 root 保存的 `init.real`，保留其余 ramdisk。vendor_boot 修补用于处理 `oplus_secure_guard_new`，**仅限一加设备使用**。两项均可单独选择。

OTA 安装完成、重启前，处理另一槽自身的 UefiSecApp，并从目标槽 android_esp 更新 `boot.efi`。当前 A 对应目标 B，当前 B 对应目标 A。“更新 qmcs”默认开启；first-stage、vendor_boot 按本次需要勾选。Hawi 模块没有 OTA 重复处理标记，应用保留自己的 OTA 判断。见 [OTA 更新](https://github.com/cvhhji/gbl_root_hawi/wiki/OTA)。

模块不保存分区镜像备份。EFI Manager 可在设置中开启备份，默认关闭，开启后导出到下载目录。

## 启动菜单

分区枚举后清空输入队列，检测音量上键 2 秒。提前松开的按键不会保留到检测阶段。Hawi 正常通过一次 BlockIo 扫描识别 UFS；不能确认 LUN 时保留旧 UFS 路径作为后备，不猜测未知物理 LUN。

菜单用音量键选择、电源键确认。Android Tools 中提供 Reboot Tools、BL Tools、ARB Tools；Superfastboot 最下面的“返回”直接回到菜单。见 [菜单与工具](https://github.com/cvhhji/gbl_root_hawi/wiki/Boot-Menu)。

## 文件位置

| 内容 | 位置 |
| --- | --- |
| BDS | `/mnt/vendor/qmcs/EFI/Boot/bds.efi` |
| Android 加载器 | `/mnt/vendor/persist/efisp/boot.efi` |
| 旧加载器回退项 | `persist/efisp/boot_backup.efi`，替换内容时保留 |
| 启动项与工具 | `persist/efisp/BOOTENTRIES`、`persist/efisp/tools/` |
| 菜单设置 | `persist/efisp/settings.fat` |
| 模块日志 | 模块目录的 `tmp/flash.log` |

正常安装通过文件系统更新 qmcs，不重建整分区。卸载模块只移除管理程序，已部署的启动内容仍保留。

## 从源码构建

使用 Linux，安装 GCC、Clang、LLD、LLVM、Make、ZIP、Python 3、`uuid-dev`、`liblzma-dev` 和 `libssl-dev`。Windows 目标需要 MinGW-w64；Android 目标需要 NDK。

```sh
export NDK_PATH=/path/to/android-ndk
python3 -m pip install tree-sitter-language-pack==0.11.0 tree-sitter==0.25.2
make -C submodules/uefi build tools
make target_magisk_module
```

其他目标为 `target_toolkit_windows`、`target_toolkit_linux`、`target_toolkit_android` 和 `target_android_app_payload`。构建分发包无需设备镜像。完整说明见 [构建指南](https://github.com/cvhhji/gbl_root_hawi/wiki/Building)。

[更新日志](CHANGELOG.md) · [贡献者](Contributors.md) · [来源](NOTICE.md) · [许可证](LICENSE)
