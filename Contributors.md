# 贡献者与来源 / Contributors and Sources

## Hawi 维护与适配

[cvhhji](https://github.com/cvhhji) / zaomi：维护本仓库，完成骁龙 8 Elite Gen 6 / 骁龙 8 Elite Extreme Gen 6 平台的启动入口、原生修补工具、qmcs 文件更新、模块与平台产物的集成及文档整理。

Maintains the Snapdragon 8 Elite Gen 6 / Snapdragon 8 Elite Extreme Gen 6 adaptation, native patching tools, mounted qmcs updates, module, platform packages and documentation.

## 上游项目

- [gbl_root_canoe](https://github.com/cvhhji/gbl_root_canoe)：本项目的代码基线，提供 BDS 菜单、EFI 程序加载、设备工具、ABL 分析和修补框架、模块 WebUI 及主题与语言功能。本仓库保留其完整历史。
- [XingChenRS/qc-hawi-customloader](https://github.com/XingChenRS/qc-hawi-customloader)：Hawi TA 修改与外部 EFI 启动入口的设计参考。本项目的原生 TA 工具和载荷由本仓库源码构建。
- EDK2、Qualcomm、Magisk 与 XZ/liblzma：提供固件基础库、安装和分区处理、固件卷解压等组件。各组件继续保留其原有许可。

## Canoe 历史贡献

以下沿用 Canoe 的历史贡献记录。

| 贡献者 | 贡献 |
| --- | --- |
| [superturtlee](https://github.com/superturtlee) | 主体代码、内嵌反汇编引擎和自动补丁器。 |
| [LittlenineEnnea](https://github.com/LittlenineEnnea) / Littlenine@酷安 | 修补官方 ABL 的思路、反汇编分析线索、早期说明文档和细节优化。 |
| [wu21-web](https://github.com/wu21-web) | 早期构建脚本改进。 |
| Liudee@酷安 | 早期模块及 OTA 使用流程。 |
| [NanCunChild](https://github.com/NanCunChild) | 历史容器构建脚本。 |
| [cvhhji](https://github.com/cvhhji) | 模块中英文适配。 |

## 上游测试致谢

- 林黛玉倒拔垂杨柳@酷安：早期小米设备自动修补测试。
- XtrLumen@GitHub / 酷安：组织小米设备测试及旧版本启动文件的适配探索。
- 早期 bilibili 测试阶段参与的一加用户。

具体来源、基线提交与许可范围见 [NOTICE.md](NOTICE.md) 和 [LICENSE](LICENSE)。
