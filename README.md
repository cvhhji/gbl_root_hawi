# 伪回锁

基于 [gbl_root_canoe](https://github.com/cvhhji/gbl_root_canoe) 开发，适配 PYB110，沿用菜单交互、主题、语言及单文件 WebUI。

```text
原厂 UEFI + 修补的原机 UefiSecApp
  -> qmcs:/EFI/Boot/bds.efi
  -> persist:/efisp/boot.efi
  -> Android
```

qmcs 通过已挂载文件系统更新，保留原有非启动文件。菜单设置位于 persist:/efisp/settings.fat。设备端配齐重启、BL、ARB 三组 EFI 工具和五个 Android 原生工具。

## 安装与升级

安装时依次选择语言、可选分区修补、是否首次安装。首次安装处理当前槽位；选择否时安装 OTA 更新模块。可选分区修补只处理用户选择的当前槽位。

系统升级后、重启前，在 WebUI 点击“刷写到另一槽位”。程序读取目标槽位自己的 UefiSecApp 和系统启动容器进行修补，勾选“更新 qmcs”时同时更新菜单及启动文件。关闭该选项仍处理目标槽位 UefiSecApp。调试模式只在模块 tmp 中生成文件。

“仅更新BDS和工具”更新 qmcs 菜单及 persist 上的工具与入口，保留 Android 启动文件和菜单设置。“修补当前槽位分区”只执行已选择的 vendor_boot 或 super 操作，两项不能同时选择。

支持原厂、已识别的旧版修补和本项目已修补的输入，重复修补结果一致。未识别或损坏的输入停止处理。替换 boot.efi 前保留旧文件为 boot_backup.efi，内容相同时保留现有备用文件。临时输入在操作结束后删除；日志和状态放在模块自身 tmp 中，不建立额外备份目录。卸载模块会移除管理工具，已写入的启动文件仍保留。

模块仅包含安装与运行文件。安装校验通过并完成操作后删除 SHA256SUMS；构建标识、摘要和许可声明在云端源码及构建附件中提供。

## 构建

```sh
make -C submodules/uefi build tools
make -C targets/magisk_module build NDK_PATH=/path/to/ndk
make -C targets/toolkit_linux build
make -C targets/toolkit_windows build
make -C targets/toolkit_android build NDK_PATH=/path/to/ndk
```

GitHub Actions 提供 toolkit_windows、toolkit_linux、toolkit_android 和 magisk_module 四个产物，解压后直接得到运行文件，不包含内层 ZIP 和设备镜像。原生工具支持 Linux、Windows 和 Android；输出镜像必须使用新文件路径。

来源与许可见 [NOTICE.md](NOTICE.md) 和 [LICENSE](LICENSE)。构建、主机测试和设备启动分别验证。
