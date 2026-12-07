# MHI2Q CarPlay AltScreen + MMI Mirror

面向 **MIB2 High / MHI2Q** 车机的 CarPlay 第二屏与 MMI Mirror 集成项目。

当前版本：**V6.2 正式版**（构建标识 `6.2-stable`）

> 本项目将 CarPlay 直显、CarPlay RGI、MMI Mirror、原生 MMI 设置菜单和恢复逻辑
> 合并为一个安装包。安装、切换和卸载均可在车机界面完成。

> [!WARNING]
> 本项目会修改车机显示栈和 CarPlay 预加载配置（`/mnt/app` 下的预加载库、HMI JAR、
> 绿色菜单脚本），并让两套功能争用同一个仪表显示区。**这是有风险的改动，不是普通
> App 安装。**
>
> - 目前只在 **MIB2 High / MHI2Q（固件 `MHI2Q_CN_AUG22_P1301`）** 实车验证通过，
>   其它固件与车型均未验证，可能导致第二屏黑屏或 CarPlay 无法连接。
> - 仅应在车辆静止且供电稳定的条件下测试；首次刷写前必须保留原厂备份
>   （`MMI-Cockpit-Carplay/backup/original`）和一张可用的恢复 SD 卡。
> - 需要你能够独立完成：制作并校验 FAT32 SD 卡、进入绿色工程菜单、必要时在
>   `mqbcoding/Console` 中执行命令，以及失败时按文档回退。
> - **第一次刷机、不熟悉 MIB2 工具链与绿色菜单的用户请不要使用。**
> - 作者不对任何直接或间接损坏承担责任，风险自负。

## 使用定位

市面上基于 MMI 菜单的同类成品大多为**商业收费**服务；本项目是**源码公开**的个人
研究作品（非商业许可，整体不属于 OSI 定义的开源项目），不收费、不提供商业支持，
也没有售后承诺。

它面向**学习与研究**：适合有一定开发基础、能读懂 shell 脚本与 `config.ini`、
愿意自己看日志排查问题的用户；不适合当成"装上就用"的成品软件来期待。欢迎在此基础上
二次开发并提交改进，但请遵守仓库的许可条款（含非商业限制），不要把它包装成
收费产品出售。完整的分部分许可说明见 [LICENSE-INDEX.md](LICENSE-INDEX.md)。

## 当前实车验证环境

| 项目 | 状态 |
| --- | --- |
| 车机平台 | MIB2 High / MHI2Q |
| 固件 | `MHI2Q_CN_AUG22_P1301` |
| 默认模式 | CarPlay 直显 |
| 安装入口 | 绿色菜单 `CarPlay V6` |
| 日常配置 | MMI 原生菜单 |
| 恢复方式 | 安装失败自动回滚；绿色菜单可手动卸载 |

本项目不是通用越狱工具，也不保证适用于其他 MIB1、MIB2 Standard、Discover Media
或 Composition Media。其他固件必须先完成兼容性检查。

## 功能概览

- **CarPlay 直显**：在仪表第二屏显示 CarPlay、转向卡片、RGI 和 Siri 短按。
- **MMI Mirror**：在第二屏显示 MMI 中控完整画面；Mirror 模式下不显示 RGI。
- **MMI 原生设置**：常规设置直接在中控菜单修改，无需编辑 `config.ini`。
- **双模式切换**：CarPlay 直显和 MMI Mirror 通过同一份持久化状态切换。
- **RGI 自定义**：支持五种 RGI 样式、白天/黑夜底板透明度，以及实验性的自由位置
  微调（X / Y 行，带「归零」）。
- **第二屏开机动画**：支持 Audi 四环、科技风·网格、原厂三种动画，另可整体关闭。
- **触控点（实验）**：把 MMI 触控板当鼠标用，CarPlay 主屏出现圆点光标，轻点/按旋钮
  等于点击屏幕；菜单里可开关并选择 30% / 50% / 75% / 100% 四档速度。实现由
  黑米豆提供，三套 HMI JAR（直显 / MMI Mirror / RGI）均已接入。
- **菜单精简**：MMI 原生设置页共 21 项，常用项排在最上面。
- **第二屏开机语音**：当前安全版本固定为关闭。自定义音频会破坏第二屏程序的
  安全测量结果，暂时禁用，待改为不修改可执行文件的音频方案。
- **失败自动恢复**：生产文件写入失败时自动恢复原厂 CarPlay 状态。
- **完整日志**：安装、卸载、回滚和热应用均生成独立日志目录。

## 两种显示模式

| 模式 | 仪表第二屏 | 配置入口 |
| --- | --- | --- |
| CarPlay 直显 | CarPlay、转向卡片、RGI | `连接管理器 > 选项 > 关于 Apple CarPlay` |
| MMI Mirror | 完整 MMI 中控画面 | 同一 MMI 原生设置页 |

两种模式不能同时运行。V6.2 使用统一 Direct HMI 控制面，切换只替换
renderer 和 BaseVideo 所有权，不再替换 JAR，也不要求完整重启车机。

## 安装前准备

- MIB2 High / MHI2Q 车机。
- 一张 FAT32 SD 卡，建议 8 GB 以上。
- SD 卡根目录直接包含 `Toolbox/`、`config.ini` 和 `RGI/`。
- 车机内只保留这一张 Toolbox SD 卡，避免脚本选错介质。
- 安装和恢复期间保持发动机供电或稳定充电，不要拔卡或断电。
- 首次安装必须保留 `MMI-Cockpit-Carplay/backup/original/`。

## 安装与部署

车内界面使用英文的地方保留原始英文名称，便于与屏幕逐项对应。

### 第一步：通过红色菜单部署 Toolbox

红色菜单是车机系统软件更新入口；绿色菜单是 Toolbox 应用入口。

1. 将 SD 卡插入车机。
2. 长按 `MENU`，或按车型要求使用 `NAV/MAP + MEDIA` 进入 Service/红色菜单。
3. 打开 `Software updates/versions`。
4. 点击右上角 `Update`。
5. 选择 SD 卡和 `MQB Coding MIB2 Toolbox`。
6. 等待更新完成。更新期间车机可能多次重启。
7. 模块结果页面中 `Toolbox` 应为 `Y`。
8. 若提示清除故障码，可以先选择 `Cancel`。
9. 完整重启车机。

必须确认绿色菜单主标题为：

```text
MQB CODING - MIB Toolbox v6.1 First Official
```

> 为什么需要这一步：绿色菜单执行的是车机内部
> `/eso/hmi/engdefs/scripts/mqb/` 中的安装脚本，不是直接执行 SD 卡脚本。
> 修改安装逻辑或菜单入口后，必须通过红色菜单把新脚本部署到车机。

### 第二步：通过绿色菜单安装 CarPlay V6

重新进入绿色菜单：

```text
MQBCoding > Customization > CarPlay V6
```

首次安装或升级选择：

```text
INSTALL / UPDATE - default CarPlay display
```

等待屏幕显示：

```text
RESULT: SUCCESS
```

随后完整重启车机。

### 第三步：确认 MMI 原生菜单

连接 iPhone 后进入：

```text
连接管理器 > 选项 > 关于 Apple CarPlay
```

应能看到显示模式、转向卡片、RGI、分辨率和第二屏动画等设置。

## 红色菜单和绿色菜单的区别

| 菜单 | 作用 |
| --- | --- |
| 红色菜单 / Service | 更新 Toolbox、部署 `.esd` 菜单和车机内部脚本 |
| 绿色菜单 / GEM | 执行 CarPlay V6 安装、卸载和恢复 |

正常流程：

```text
SD 卡新包
  -> 红色菜单更新 Toolbox
  -> 新脚本进入 /mnt/app
  -> 绿色菜单执行 CarPlay 安装
  -> 切换 renderer（无需替换 JAR）
```

只修改 `config.ini`、RGI 资源或运行数据时，通常不需要重复部署 Toolbox。修改
绿色菜单、安装脚本、恢复脚本或默认模式逻辑时，需要重新执行红色菜单更新。

## MMI 原生菜单常规设置

以下内容可以全部在 MMI 中设置，无需手工编辑 `config.ini`：

- 显示模式：CarPlay 直显 / MMI Mirror
- 手机转向卡片 `ON/OFF`
- 卡片位置：左 / 右 / 上
- 第二屏分辨率
- 第二屏帧率
- 仪表屏物理尺寸
- RGI 导航箭头 `ON/OFF`
- 自定义 RGI 包：自动 / 关闭
- RGI 黑底不透明度
- 原车转向黑框
- 自定义格式 2 卡片白天/黑夜透明度
- 四种布局位置及经典/运动大地图联动
- 方向盘语音键短按 Siri
- 第二屏开机动画开关
- 第二屏动画：原厂 / Audi 四环
- 第二屏开机语音：当前固定关闭，避免修改受安全测量保护的 `.altaudio`

### 修改后的生效方式

| 设置 | 生效方式 |
| --- | --- |
| RGI 开关、透明度、自定义包和卡片外观 | 只热重载 RGI 叠加层，第二屏不停止 |
| 手机转向卡片开关、位置 | 当前 CarPlay 会话直接切换，不重连、不重启第二屏 |
| 帧率 | 不重启第二屏；重新连接 CarPlay 生效 |
| 分辨率和物理尺寸 | 重新连接一次 CarPlay |
| Siri 短按 | HMI / 车机重启 |
| CarPlay 直显 / MMI Mirror | renderer 热切换，无需重启 |
| 第二屏开机动画 | 下一次第二屏 runtime 启动时生效 |
| 第二屏开机语音 | 当前固定关闭，暂不提供修改 |

## 卸载与恢复原厂

绿色菜单：

```text
MQBCoding > Customization > CarPlay V6
> UNINSTALL / RESTORE FACTORY - press twice
```

第一次按下只进入确认状态，不会修改车机；同一启动周期内再次按下才开始恢复。

恢复过程依赖首次安装保存的原厂备份：

```text
MMI-Cockpit-Carplay/backup/original/
```

不要删除、覆盖或手工修改该目录。

安装中途失败时，V6 会自动尝试恢复原厂 CarPlay。最终结果通常是：

- `FAILED_ROLLED_BACK`：安装失败，但原厂状态已经恢复并通过校验。
- `RECOVERY_REQUIRED`：自动恢复不完整，需要使用绿色菜单恢复功能。

## 日志位置

每次操作在 SD 卡生成独立目录：

```text
MMI-Cockpit-Carplay/logs/v6/install_<时间>/
MMI-Cockpit-Carplay/logs/v6/restore_<时间>/
```

主要文件：

```text
install.log / restore.log   主流程日志
RESULT.txt                  最终结果、失败阶段和重启要求
RECOVERY.txt                自动恢复失败时的处理指引
*.log                       每个安装步骤的完整输出
```

屏幕最后显示的 `Log:` 路径就是本次日志的准确位置。

## 目录说明

```text
Toolbox/                    车机脚本、绿色菜单和运行程序
Toolbox/GEM/                绿色菜单 .esd 文件
Toolbox/scripts/            安装、配置、日志和恢复脚本
Toolbox/apps/               RGI、MMI Mirror 等运行产物
RGI/                        自定义 RGI 资源和 manifest
config.ini                  兼容配置，常规设置可改由 MMI 菜单管理
MMI-Cockpit-Carplay/        运行状态、原厂备份和日志
```

## 已知限制

- 自定义 RGI 的**自由位置 X / Y 为实验功能**：通过 `libmmi_rgi_offset.so` 位移
  渲染器视口实现，部分场景下移动不明显或无效；X 行「归零」可清除偏移。
- **转向卡开关 / 位置需要重连一次 CarPlay**：本版 `libcarplay_altscreen.so` 只在
  启动时读取一次卡片配置并缓存，3.8.1 那种同会话刷新在现版本不可用。
- **触控点为实验功能**：仅在中央屏 1024x480、触控板 1024x1024 的车上生效，其它
  车型或未协商到触摸屏时自动按关闭处理。直显模式已实车验证；MMI Mirror 与 RGI
  模式的接入尚未实车验证。开关后需整车重启并重连一次 CarPlay，速度改动重连一次
  即可；默认开启、速度默认 75%（快），关掉即恢复原来的触控板焦点移动。
- MMI Mirror 方向盘滚轮缩放和热切换已通过 V6.2 实车验证。
- MMI Mirror AutoStart 长时间运行可能触发黑屏，建议按需手动启动。
- 两套模式共享显示资源，不允许同时运行。
- 当前重点验证固件为 `MHI2Q_CN_AUG22_P1301`。

## 仓库体积与发布方式

仓库直接包含车机运行所需的二进制（`Toolbox/` 约 35MB、`RGI/` 约 13MB），
因此完整 clone 会比纯源码仓库大；Git 历史约 300MB。

发布策略：

- 现有运行二进制保留在仓库中，保证包内路径和校验清单一致；
- 新的 SD 镜像、完整 ZIP、日志包和大于 10MB 的素材走 GitHub Releases，
  不提交到 Git 历史（`.gitignore` 已忽略 `*.zip`、`*.log` 等）；
- 版本发布时在 Releases 中附 SD 包与 `SHA256SUMS-SD.txt`，仓库内只保留源码、
  脚本、配置和运行必需的二进制。

## 文档

- [完整中文使用与恢复说明](README-V6.md)
- [V6.2 正式版更新记录](CHANGELOG-V6.2.md)
- [V6.1 正式版更新记录](CHANGELOG-V6.1.md)
- [实车测试检查清单](VEHICLE-TEST-CHECKLIST.md)
- [版本与发布](https://github.com/yzq0931/MHI2Q-CarPlay-AltScreen-Mirror/releases)
- [问题与反馈](https://github.com/yzq0931/MHI2Q-CarPlay-AltScreen-Mirror/issues)
- [分部分许可索引](LICENSE-INDEX.md)
- [上游 MIB2 Toolbox 英文说明](README-UPSTREAM.md)

## 特别致谢与开源来源

本项目的安装框架、CarPlay 直显、Route Guidance、MMI Mirror、仪表渲染和绿色菜单，
都建立在这些开源项目及其作者长期研究和公开代码的基础上。特别感谢：

| 作者 / 项目维护者 | 开源项目 | 对本项目的主要贡献 |
| --- | --- | --- |
| **yuedizhibo** | [MHI2Q-CarPlay-AltScreen](https://github.com/yuedizhibo/MHI2Q-CarPlay-AltScreen) | CarPlay 第二屏 hook、显示进程、安装与恢复脚本、绿色菜单和文档；本项目 `V4.1Fix2` 直显体系的重要基础。 |
| **yuedizhibo** | [mib2q-MMI-Cockpit-Mirror](https://github.com/yuedizhibo/mib2q-MMI-Cockpit-Mirror) | MIB2Q MMI 中控完整画面实时镜像至 Virtual Cockpit 的主要实现基础。 |
| **Lanye-z** | [MHI2Q-CarPlay-RGI-MMI-Mirror](https://github.com/Lanye-z/MHI2Q-CarPlay-RGI-MMI-Mirror) | 将 CarPlay RGI、MMI Mirror 和 Toolbox 操作层整合为可在实车部署的工程，对本项目前期融合起到关键作用。 |
| **LuKa（@LuKa_dev）** | [mib2q-carplay-rgi](https://github.com/luka-dev/mib2q-carplay-rgi) | CarPlay RGI、仪表路线引导、Java HMI、电话页和 MMI 输入桥接等核心上游实现。 |
| **黑米豆** | 触控点（MMI 触控板当鼠标）实现 | CarPlay 主屏圆点光标、触控板/旋钮输入映射与触摸注入；本项目在其捐赠的实现基础上完成三套 HMI 的集成。 |
| **Allemon** | [mib2-carplay-rgi-altscreen](https://github.com/Allemon/mib2-carplay-rgi-altscreen) | CarPlay RGI 转向箭头渲染器及仪表路线引导渲染的重要基础。 |
| **OneB1t** | [VcMOSTRenderMqb](https://github.com/OneB1t/VcMOSTRenderMqb) | MQB Virtual Cockpit / MOST 自定义渲染研究的重要基础。 |
| **fifthBro** | [mh2p-cluster](https://github.com/fifthBro/mh2p-cluster) | QNX HMI 捕获、GPU crop、zoom 和 pan 等实现思路的重要参考。 |
| **jilleb（Chillout）** | [mib2-toolbox](https://github.com/jilleb/mib2-toolbox) | MIB2 High Toolbox、Green Engineering Menu、SWDL 部署框架及本项目菜单与安装体系的基础。 |

同时感谢以下第三方组件和资料的上游作者：

- **Sean Barrett**：`stb_image` 图像解码组件。
- **Unicode, Inc.**：Unicode 数据及相关许可资料。
- 上述仓库中所有未逐一列名，但参与研究、测试、逆向分析、文档和问题反馈的贡献者。

需要特别说明：

- 本仓库中的原创整合、定制菜单、安装编排、恢复和诊断逻辑由本项目维护。
- 上游代码、二进制、资源和文档仍归各自作者所有，并继续遵循其原始许可证与版权声明。
- 本项目不会重新授权任何第三方组件；引用、修改和再分发时请同时遵守各上游仓库的许可证。

相关许可证和第三方声明见 [LICENSE-INDEX.md](LICENSE-INDEX.md)、[LICENSE](LICENSE)、
[Toolbox/carplay_alt_screen/NOTICE.md](Toolbox/carplay_alt_screen/NOTICE.md)
以及各运行目录中的许可文件。

