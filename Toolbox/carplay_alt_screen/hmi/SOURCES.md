# Java HMI 源码说明 / HMI source availability

本仓库的 `carplay_hook*.jar` 属于 GPL-3.0 部分。这里说明哪些源码随仓库提供、
哪些需要从上游或车机原厂文件获取。

## 本仓库提供的源码

| 内容 | 路径 |
| --- | --- |
| V6 原生 MMI 设置页、菜单模型与注入点 | `config-ui/src/` |
| 构建与字节码补丁工具 | `config-ui/tools/` |
| 菜单模型与 UI 契约测试 | `config-ui/test/` |
| 菜单构建脚本 | `config-ui/BUILD-MENU-JAR.sh` |
| 触控点的集成工具（速度/兼容/生命周期补丁） | `config-ui/tools/TouchPoint*.java`、`OldHookTouchpointPatch.java` |

构建时需要一份车机原厂的 LSD JAR 作为基线（不随仓库分发）：

- `CARPLAY_STOCK_JAR`：例如 `java_stock/CN_MU1003_lsd.jar`，可从车机
  `/eso/hmi/lsd/jars/` 或对应固件包中获取；
- `ASM_HOME`：ASM 9.x 的 jar 包目录。

## 不随仓库提供的基线类

HMI 基线 JAR 中有一部分类不是从本仓库源码编译的，属于车机原厂或上游工程的
二进制基线。根据实际构建记录，下列类没有对应源码：

- `ClusterService`
- `CombiMapController`
- `DisplayManagerMIB2High`（基线版本）
- `CarPlayScreenMonitor`

旧版 NOTICE 提到的 `hmi/vendor/`、`hmi/vendor/src/` 目录在当前仓库中不存在；
当前仓库只保存重新打包后的 JAR，不从这些目录编译。若你所在地区对 GPL-3.0 有
更严格的源码提供要求，请从对应上游仓库（见下）获取这些类的源码，或使用你持有
的授权版本。

## 上游与相关源码仓库

- LuKa / `mib2q-carplay-rgi`（Java HMI、RGI、MMI 输入桥接）
- Allemon / `mib2-carplay-rgi-altscreen`（RGI 渲染器）
- yuedizhibo / `MHI2Q-CarPlay-AltScreen`、`mib2q-MMI-Cockpit-Mirror`（第二屏与 MMI Mirror）
- jilleb / `mib2-toolbox`（安装框架）

完整链接见根目录 README 的「特别致谢与开源来源」。

## 触控点

`com/luka/carplay/touchpoint/*` 由 黑米豆 提供，本仓库只有编译后的类，没有源码。
第三方再分发或二次开发前，请先联系原作者确认授权与源码获取方式。来源记录见
`hmi/touchpoint/README.md` 与 `hmi/BUILD_INFO.txt`。
