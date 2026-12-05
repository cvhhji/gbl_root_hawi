# 来源与许可

本仓库保留 `cvhhji/gbl_root_canoe` 的完整历史，初始基线为 `test/android-esp-20261012` 分支的 `745d624c21e7071f6b39242b7b78d6b2b2dbfadf`。原 BootMenu、菜单交互、文件加载器和 ABL patcher 均沿用该项目，各第三方组件保留其原许可。

Hawi 的 TA 修改与外部 EFI 入口设计参考 `XingChenRS/qc-hawi-customloader`，参考提交为 `11ecb9297929255c931999c70e3928ad5577639d`。本仓库不分发其未声明许可证的组件或设备镜像。`submodules/hawi_ta` 是本项目的原生实现，补丁载荷由本仓库 C 与汇编源码构建。模块安装器及可选分区工具来自 Magisk v28.1，继续遵守 GPLv3，对应源码与许可证在仓库和云端发布页提供。

根目录 GPLv3 许可适用于本项目新增代码及原有 GPL 组件。EDK2、Qualcomm 和其他组件继续遵循各自文件与目录中的许可。设备镜像、校准数据、私有日志和用户备份均不属于本仓库源码或构建产物。
