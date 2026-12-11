Put any of uefisecapp.img, android_esp.img and qmcs.img in this folder, then execute build.sh in a script-capable file manager.
If android_esp.img is absent, abl.img or LinuxLoader.efi is also accepted.
Present images are patched; missing images are skipped. Results: uefisecapp.img and qmcs.img at the toolkit root, boot.efi in efisp/.

将 uefisecapp.img、android_esp.img、qmcs.img 中任意几个放入此文件夹，然后用支持脚本的文件管理器执行 build.sh。
没有 android_esp.img 时，也接受 abl.img 或 LinuxLoader.efi。
有对应文件就修补，没有就跳过。输出 uefisecapp.img 和 qmcs.img 放工具包根目录，boot.efi 放 efisp/。
