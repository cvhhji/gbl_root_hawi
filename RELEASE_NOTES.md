# 伪回锁 1.1.16

- 分区和文件每次都执行写入，保留 UefiSecApp 和启动文件的读回核对。
- Hawi 的模块和应用均可重新执行 OTA 后处理，应用移除旧的重复限制。
- BDS 写入 qmcs 目录，boot.efi 来自目标槽 android_esp；修补目标槽自身的 UefiSecApp。
- 保留 first-stage、仅限一加的 vendor_boot 修补和三个启动工具。
