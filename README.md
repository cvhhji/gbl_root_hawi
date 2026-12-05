# GBL Root Hawi

基于 [gbl_root_canoe](https://github.com/cvhhji/gbl_root_canoe/tree/test/android-esp-20261012) 完整已适配分支开发，保留原菜单交互、主题、语言与单文件 WebUI。当前适配 PYB110，构建产物仍需完成新布局的设备启动验证。

目标启动链：

```text
原厂 UEFI + 修补后的 UefiSecApp
  -> qmcs:/EFI/Boot/BootMenu.efi（本仓库 gbl_root_canoe BootMenu）
  -> persist:/efisp/boot.efi（从原机 android_esp 提取并静态修补）
  -> Android
```

qmcs 中的启动组件仅保留 BootMenu，原有非启动文件按原内容保留。Android 启动文件保持在 persist/efisp/boot.efi，菜单语言和默认项保存在 persist/efisp/settings.fat，沿用已有 EXT4/FAT 映射实现。首次安装默认启动 Android，音量键菜单交互保持不变。

实现范围：

- 保留完整上游历史和已适配的 Android ESP patcher。
- 原生 UefiSecApp 补丁器 `submodules/hawi_ta`，载荷从自有 C/汇编源码构建。
- ELF、元数据、动态符号、原始 SHA-384 摘要、执行段范围检查；仅修改执行段，保留签名 hash 段。
- 注入 SecureBoot=0、BootNext=Boot7777 与 Boot7777 文件路径；不写 RPMB。其他变量请求回退原处理函数。
- 已在保存的 PYB110 原机 TA 镜像上运行补丁器并验证输出布局；不是新载荷的真机启动验证。
- 从目标槽位提取原机 LinuxLoader，核对执行区特征后静态修补；不支持或有歧义的输入会被拒绝。
- Root 模块首次安装、另一槽位升级准备、菜单更新、备份恢复与卸载恢复。
- 启动分区与菜单文件分别备份和读回校验；未完成事务保留恢复入口与原始副本。
- 系统已挂载 qmcs 时，通过文件系统暂存、校验并切换菜单目录，保留系统正在使用的非启动文件；不要求卸载该挂载点。
- 写入前比对原始卷头与系统挂载布局；布局不一致时停止安装，避免旧挂载缓存影响新文件系统。
- 原单文件 WebUI 保留中英文、明暗主题、状态轮询、分区修补和确认交互，增加备份恢复入口。

系统升级完成后、重启前，在 WebUI 选择“准备另一槽位”。使用该槽位实际固件生成启动文件，不将当前槽位的固件复制过去。恢复副本仅保存在本机 `/data/adb/gbl-root-hawi`，卸载不删除备份。固件已在其他操作中变化时，恢复会拒绝使用不匹配的旧副本。

安装失败时，日志与独立恢复脚本保留在同一备份目录。模块目录已被管理器移除时，仍可在 root shell 使用 `sh /data/adb/gbl-root-hawi/restore.sh` 恢复。

Actions 分别构建原生工具、BootMenu 和 `hawi-module` 模块附件，并记录源码提交。源码检查、主机模拟、云端构建和设备运行是不同验证阶段；构建成功不表示已通过设备启动、硬件功能或支付测试。

## 构建原生 TA 工具

Linux 需要 Python 3、GCC、Clang 和 LLD：

```sh
make -C submodules/hawi_ta build
submodules/hawi_ta/build/hawi_ta --self-test
submodules/hawi_ta/build/hawi_ta stock-uefisecapp.img uefisecapp-patched.img
```

`make -C submodules/hawi_ta build_windows` 需要 MinGW。Android 交叉编译使用 `make -C submodules/hawi_ta build_android NDK_PATH=/path/to/ndk`。

此工具要求原机、原版本的未修补 TA。已修补、摘要不匹配、符号或空间不兼容的输入会被拒绝；输出路径必须是新文件。Hawi TA 首版校验 SHA-384 布局。

BootMenu 继续使用 `make -C submodules/uefi build`，输出 `submodules/uefi/build/BDS.efi`，最终以 `BootMenu.efi` 安装。完整固件、校准文件与设备备份不提交到 Git。

模块构建先运行 `make -C submodules/uefi build tools`，再运行 `make -C targets/magisk_module build NDK_PATH=/path/to/ndk`。原生 FAT 工具在 `submodules/hawi_image`，与 TA 工具一样支持 Linux、Windows 和 Android 编译。

来源与许可见 [NOTICE.md](NOTICE.md) 和 [LICENSE](LICENSE)。
