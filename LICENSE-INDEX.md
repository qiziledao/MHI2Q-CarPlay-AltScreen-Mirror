# 许可索引 / License Index

本仓库由多个独立部分组成，各部分适用不同的许可。**本仓库整体不是 OSI 定义的开源
项目**：核心的第二屏 hook、显示进程和脚本采用 PolyForm Noncommercial 1.0.0 及附加
条款（禁止售卖，收费安装每台车每次不超过人民币 100 元）。根目录的 `LICENSE` 只覆盖
来自上游 MIB2 Toolbox 的文件，不覆盖本项目主体。

| 部分 | 路径 | 许可 | 许可全文 |
| --- | --- | --- | --- |
| 上游 MIB2 Toolbox 文件 | `Toolbox/` 中继承自 jilleb/mib2-toolbox 的部分、`Custom/`、`Modifications/` | MIT | [LICENSE-TOOLBOX-MIT](LICENSE-TOOLBOX-MIT) |
| 第二屏 hook、显示进程、安装/恢复/诊断脚本、绿色菜单、文档 | `Toolbox/carplay_alt_screen/`（`hmi/` 的 Java 部分除外）、`Toolbox/scripts/`、`Tools/`、根目录文档 | PolyForm Noncommercial 1.0.0 + 附加条款 | [LICENSE.POLYFORM-NONCOMMERCIAL-1.0.0.md](Toolbox/carplay_alt_screen/LICENSE.POLYFORM-NONCOMMERCIAL-1.0.0.md)、[LICENSE.ADDITIONAL-TERMS.md](Toolbox/carplay_alt_screen/LICENSE.ADDITIONAL-TERMS.md) |
| Java HMI（含 V6 菜单源码与 `carplay_hook*.jar`） | `Toolbox/carplay_alt_screen/hmi/`、`Toolbox/apps/*/carplay_hook*.jar` | GPL-3.0 | [LICENSE.GPL-3.0.txt](Toolbox/carplay_alt_screen/LICENSE.GPL-3.0.txt) |
| RGI 原生模块与转向箭头渲染器 | `Toolbox/carplay_alt_screen/rgi_meta/`、`rgi_renderer/` | GPL-3.0 | 同上 |
| MMI Mirror 原始代码 | `Toolbox/carplay_alt_screen/mirror_display/release/LICENSE.MMI-MIRROR` 对应的部分 | Unlicense | [LICENSE.MMI-MIRROR](Toolbox/carplay_alt_screen/mirror_display/release/LICENSE.MMI-MIRROR) |
| 触控点（touchpoint）类 | `Toolbox/carplay_alt_screen/hmi/touchpoint/`、HMI JAR 中的 `com/luka/carplay/touchpoint/*` | 版权归 黑米豆 所有，随本项目集成；仓库内不含源码 | 见 [touchpoint/README.md](Toolbox/carplay_alt_screen/hmi/touchpoint/README.md) 与 `hmi/BUILD_INFO.txt` |
| 位图字体 | `RGI/*/glass_card.font` 及各包 `FONT-LICENSES.txt` 列出的字体 | 各自原有许可（OFL 等） | `RGI/*/FONT-LICENSES.txt` |
| 第三方组件 | `stb_image`、Unicode 数据等 | 各自原有许可 | 各文件内声明 |

## 重要说明

1. **非商业限制**：PolyForm 部分禁止售卖；收费安装每台车每次不超过人民币 100 元。
   README 中"源码公开"指的是可以查看、学习和非商业使用，不等同于开源许可。
2. **GPL 源码获取**：GPL-3.0 部分的源码在公开上游仓库和本仓库的
   `Toolbox/carplay_alt_screen/hmi/config-ui/src/` 提供；少数基线类暂未附带源码，
   清单与获取方式见
   [Toolbox/carplay_alt_screen/hmi/SOURCES.md](Toolbox/carplay_alt_screen/hmi/SOURCES.md)
   与 [Toolbox/carplay_alt_screen/NOTICE.md](Toolbox/carplay_alt_screen/NOTICE.md)。
3. **触控点来源**：实现由 黑米豆 提供并集成进 GPL-3.0 的 HMI 部分，仓库内只有
   编译后的类。第三方再分发或二次开发前，请先联系原作者确认授权与源码获取方式。
4. **第三方素材**：Audi / VW 商标、开机动画和部分音频属于各自权利人；本仓库仅为
   个人研究用途集成，不再授权这些素材。
5. 本项目不重新授权任何第三方组件；引用、修改和再分发时请同时遵守各上游许可证。
