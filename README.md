# GBL Root Hawi

基于 [gbl_root_canoe](https://github.com/cvhhji/gbl_root_canoe/tree/test/android-esp-20261012) 完整已适配分支开发的 Hawi 启动链项目。当前为开发进度版，尚未发布可安装模块。

目标启动链：

```text
原厂 UEFI + 修补后的 UefiSecApp
  -> qmcs:/EFI/Boot/BootMenu.efi（本仓库 gbl_root_canoe BootMenu）
  -> persist:/efisp/boot.efi（从原机 android_esp 提取并静态修补）
  -> Android
```

BootMenu、菜单交互、BOOTENTRIES、EXT4/FAT 文件加载及二阶段 EFI 均沿用 gbl_root_canoe。qmcs 仅承载 BootMenu 这一启动组件。AVB 恒通过补丁与 locked/green 状态补丁将一起静态写入 boot.efi，不依赖驻留桥接驱动或 AvbBase。

已完成：

- 保留完整上游历史和已适配的 Android ESP patcher。
- 原生 UefiSecApp 补丁器 `submodules/hawi_ta`，载荷从自有 C/汇编源码构建。
- ELF、元数据、动态符号、原始 SHA-384 摘要、执行段范围检查；仅修改执行段，保留签名 hash 段。
- 注入 SecureBoot=0、BootNext=Boot7777 与 Boot7777 文件路径；不写 RPMB。其他变量请求回退原处理函数。
- 已在保存的 PYB110 原机 TA 镜像上运行补丁器并验证输出布局；不是新载荷的真机启动验证。

正在完成：静态 AVB 恒通过补丁、persist 菜单设置存储、首刷/恢复、模块与原 WebUI、OTA 保留及完整打包验证。现有 `targets` 中的 Canoe 安装脚本仍在迁移，不能直接当作 Hawi 安装包使用。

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

来源与许可见 [NOTICE.md](NOTICE.md) 和 [LICENSE](LICENSE)。
