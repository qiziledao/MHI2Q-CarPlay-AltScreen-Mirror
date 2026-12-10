# CarPlay 使用与恢复说明

> ## ⚠️ 风险提示：请先读完再决定是否使用
>
> - 本包目前**只在 MIB2 High（MHI2Q，固件 `MHI2Q_CN_AUG22_P1301`）的一台实车验证通过**。
>   其它车型、固件版本、地区版本**均未验证**，直接安装可能导致第二屏黑屏、CarPlay
>   无法连接、仪表显示异常，严重时需要恢复原厂备份甚至进厂处理。
> - 安装会改写车机 `/mnt/app` 下的系统文件：CarPlay 预加载库、HMI JAR、绿色菜单脚本，
>   并让两套功能争用同一个仪表显示区。**这是有风险的改动，不是普通 App 安装。**
> - 使用前请确认你能独立完成：制作并校验 FAT32 SD 卡、进入绿色工程菜单、必要时在
>   `mqbcoding/Console` 里执行命令、以及在失败时按文档回退。
> - **第一次刷机、不熟悉 MIB2 工具链与绿色菜单的用户请不要使用本包。**
> - 请务必先阅读 [VEHICLE-TEST-CHECKLIST.md](VEHICLE-TEST-CHECKLIST.md) 与本文的
>   「绿色菜单卸载与恢复」章节，并确认车机上已有完整的原厂备份
>   `MMI-Cockpit-Carplay/backup/original`（含 `COMPLETE` 标记）。
> - 作者不对任何直接或间接损坏承担责任。风险自负。

## 简介

本项目以早期 CarPlay 直显和 `config.ini` 体系为基础，引入 CarPlay RGI、MMI Mirror
运行产物和车机绿色菜单操作层，并把两套会争用同一仪表显示区的功能合并为一个可切换
模式包。MMI 原生设置页共 22 项，包含触控点开关与速度、RGI 卡片拖动、三种开机动画和 RGI 外观设置。

## 使用定位

市面上基于 MMI 菜单的同类成品大多为**商业收费**服务，本项目则是**源码公开**的
个人研究作品（非商业许可，整体不属于 OSI 定义的开源项目）：不收费、不提供商业
支持，也没有售后承诺。

因此它面向的是**学习与研究**：

- 适合有一定开发基础、能读懂 shell 脚本与 `config.ini`、愿意自己看日志排查问题的用户；
- 不适合当成"装上就用"的成品软件来期待——遇到问题时，需要你按文档自行定位，
  或在 issue 里带着日志交流；
- 欢迎在此基础上二次开发、提交改进；但请遵守仓库的许可条款（含非商业限制），
  不要把它包装成收费产品出售。分部分许可见 [LICENSE-INDEX.md](LICENSE-INDEX.md)。

## 适用范围

| 项目 | 状态 |
| --- | --- |
| MHI2Q（固件 `MHI2Q_CN_AUG22_P1301`） | 实车验证通过 |
| 其它 MIB2 High 固件/车型 | 未验证，不建议使用 |
| MIB2 Standard / 其它平台 | 不支持 |


## 已知限制

- **自定义 RGI 自由位置（X / Y 行）目前效果不稳定**：它通过
  `libmmi_rgi_offset.so` 位移渲染器视口实现，部分场景下移动不明显或无效。
  X 行第 4 档「归零」可清除偏移，不影响其它设置。
- 转向卡开关/位置必须重连一次 CarPlay：这版 `libcarplay_altscreen.so` 在进程启动时
  读取一次卡片配置并缓存，会话中途不重读；旧版本那种同会话刷新在当前实现里不可用。
- **RGI 卡片拖动（实验，默认关闭）**：MMI 菜单第 19 项。开启后在 CarPlay 连接期间
  用触控板直接拖动仪表上的自定义 RGI 卡片，X/Y 同时移动；关闭即恢复触控点光标。
  仅直显模式、卡片正在显示时生效，位置只作用于本次会话，不写回配置，重启后复位。
- **触控点（实验，默认开启）**：MMI 菜单第 17 项可开关，第 18 项选速度（另存为
  `config.ini` 的 `[touchpad] touchpoint / speed`）。打开后 MMI 触控板驱动 CarPlay
  主屏上的圆点光标，轻点或按旋钮等于点击屏幕。实现由 黑米豆 提供；三套 HMI JAR
  （直显 / MMI Mirror / RGI）都已接入，直显模式已实车验证，另外两个模式待验证。
  只在中央屏 1024x480、触控板 1024x1024 的车上生效，其它车型自动按关闭处理。
  开关后需整车重启并重连一次 CarPlay，速度改动重连一次即可；关掉后即恢复原来的
  触控板焦点移动，旋钮、摇杆和方向盘按键不受影响。

## 两种模式

| 模式 | 仪表显示内容 | 配置入口 |
| --- | --- | --- |
| CarPlay 直显 | iPhone CarPlay 第二屏、手机转向卡片、RGI、Siri 短按 | MMI `关于 Apple CarPlay` |
| MMI Mirror | 完整 MMI 中控画面，不显示 RGI | MMI `关于 Apple CarPlay` |

两种模式不能同时运行。它们会替换同一个
`/mnt/app/eso/hmi/lsd/jars/carplay_hook.jar`，并修改同一组 CarPlay 预加载配置，
当前正式版共用已加载的 Direct HMI JAR，切换只停止/启动对应 renderer，并更新
BaseVideo 所有权标记，因此不需要替换 JAR 或完整重启车机。

## 安装

实车操作顺序、恢复演练和停止条件见
[VEHICLE-TEST-CHECKLIST.md](VEHICLE-TEST-CHECKLIST.md)。第一次上车建议严格按清单执行。

1. 使用 FAT32 SD 卡，把本目录内的所有文件和文件夹放到卡根目录。
2. 确保卡根目录直接存在 `Toolbox/`、`config.ini` 和 `RGI/`。
3. 按正常 MIB2 Toolbox 流程执行软件更新，把 Toolbox 更新到车机。
4. 重新进入绿色工程菜单。
5. 打开：

```text
MQBCoding > Customization > CarPlay
```

6. 首次安装选择：

```text
INSTALL / UPDATE - default CarPlay display
```

7. 等待屏幕显示 `RESULT: SUCCESS` 和安装成功标记。
8. 完整重启车机后，再使用 CarPlay 或 MMI Mirror。

如果车机里已经有旧的绿色菜单，升级这个包时不要直接按 `INSTALL`。先执行一次：

```text
绿色菜单 > MQBCoding > Update Toolbox
```

然后重新进入 `Customization > CarPlay`，确认打开的是当前包里的安装页，再执行
安装。旧的绿色菜单包装脚本会把车机内的旧安装流程
和 SD 卡里的新文件混在一起；新版包装脚本会始终执行当前 SD 卡中的安装程序。

安装顺序由安装器自动完成：

```text
CarPlay 直显安装
  -> 保存直显模式
  -> 恢复可信的原厂 CarPlay 配置
  -> 安装 CarPlay RGI
  -> 安装 MMI Mirror
  -> 保存 MMI Mirror 模式
  -> 应用所选默认模式
```

这个顺序不能随意改成先安装 MMI Mirror。CarPlay 直显的安装前检查要求原厂
CarPlay 状态，而 RGI 安装器在检测到已有其他 `LD_PRELOAD` 时也会跳过必要修改。

## 日常切换

进入 MMI 原生菜单：

```text
连接管理器 > 选项 > 关于 Apple CarPlay
```

选择显示模式。切换由 `carplay_hot_mode.sh` 完成，正常情况下不需要 HMI/车机重启。

## 图形化配置

本项目只保留一个日常配置入口：MMI 原生菜单。

### MMI 原生菜单

随 iPhone CarPlay 连接后，在 MMI 中控进入：

```text
连接管理器 > 选项 > 关于 Apple CarPlay
```

CarPlay 设置入口会作为“连接管理器”主列表的最后一行出现（在原有连接条目之后），
与连接条目同级；上面的原路径继续保留。

该页面已替换为原生设置页，共 22 项，按显示顺序：

| # | 设置项 | 类型 | 可选值 |
| --- | --- | --- | --- |
| 1 | 显示模式 | 下拉 | CarPlay 直显 / MMI Mirror |
| 2 | 第二屏开机动画 | 下拉 | 关闭 / 开启 |
| 3 | 第二屏动画选择 | 下拉 | Audi 四环 / 科技风·网格 / 原厂 |
| 4 | 第二屏开机语音 | 下拉 | 当前固定关闭（自定义语音改写安全测量段） |
| 5 | 自定义 RGI 样式 | 下拉 | 自动 / 灵动 / 磨砂 / 藏青 / 碳黑 / 精致 |
| 6 | 自定义 RGI 位置 X | 下拉 | 左移 / 待命 / 右移 / 归零（实验） |
| 7 | 自定义 RGI 位置 Y | 下拉 | 上移 / 待命 / 下移（实验） |
| 8 | 导航地图转向卡 | 开关 | —（改动后需重连一次 CarPlay） |
| 9 | 转向卡位置 | 下拉 | 左 / 右 / 上（同上） |
| 10 | 第二屏分辨率 | 下拉 | 1440x455 / 1920x607 / 1280x404 / 1152x364 / 720x228 / 1840x581 |
| 11 | 第二屏帧率 | 下拉 | 30 / 60 / 20 / 15 / 55 FPS |
| 12 | 仪表屏物理尺寸 | 下拉 | 200x75 / 292x110 / 365x138 / 146x55 mm |
| 13 | 原厂 RGI 导航箭头 | 开关 | — |
| 14 | 原厂 RGI 黑底不透明度 | 下拉 | 0%（实心）…100%（透明） |
| 15 | 原厂 RGI 转向黑框 | 开关 | — |
| 16 | 方向盘语音键短按 Siri | 开关 | — |
| 17 | 触控点（触控板当鼠标） | 开关 | 默认开启；改动后需重启车机并重连一次 CarPlay（实验） |
| 18 | 触控点速度 | 下拉 | 慢 30% / 标准 50% / 快 75%（默认） / 很快 100%（改动后重连一次 CarPlay） |
| 19 | RGI 卡片拖动（实验） | 开关 | 默认关闭；开启后在 CarPlay 连接期间用触控板拖动仪表卡片（仅本次会话） |
| 20 | 自定义 RGI 包 | 下拉 | 自动（检测 SD 卡）/ 关闭（内置箭头） |
| 21 | 自定义 RGI 白天透明度 | 下拉 | 0%…100% |
| 22 | 自定义 RGI 黑夜透明度 | 下拉 | 0%…100% |

所有下拉项都用同一套原生控件，选中后即时写入 `config.ini` 与
`/mnt/app/root/carplay-altscreen/state/`，不需要重启车机；需要重连或重启的项目会
在该行下方的提示行中说明。

这些项目覆盖当前 `config.ini` 的全部内容，并包含显示模式选择。
选项直接调用配置写入和模式切换脚本，不建立第二份设置数据库。分辨率、
帧率和物理尺寸列表包含包内 `config.ini` 的实际值，打开菜单不会再回退成
1440x455 / 30。

RGI、自定义包和卡片外观设置修改后只热重载 RGI 叠加层，不停止 CarPlay 第二屏。
旋钮连续调节在停止旋转约 900ms 后写入最终值，再触发热重载。手机转向卡片的
显示/隐藏和左/右/上位置都由 iPhone 在 CarPlay 会话建立时决定（实车验证：会话
中途重发 showUI 会被接受但不重排版），因此改动这两项后需要重连一次 CarPlay。
卡片只在仪表 FULL 视图的 B9/Q7 布局出现，SMALL 或其他
布局下该设置不产生可见变化。
FPS、分辨率和物理尺寸修改后不重启第二屏，而是重新连接一次 CarPlay。
Siri 仍需要 HMI/车机重启；显示模式走 renderer 热切换。

### 菜单实现说明

- 旋钮项显式绑定 `RangeModelKeyHandler`（key handler 1），中控旋钮可直接驱动
  RangeModel；`/tmp/carplay-v6-menu.state` 会记录 `rangeModel:init`、`range:`
  和 `rotary:apply`，便于诊断。
- 卡片缓存不改动原生库：安装 `libmmi_card_reload.so` 预加载 helper，与 AltScreen
  同进程加载，监听 `card.conf` / 卡片状态文件变化，变化时只调用一次 stock 的
  `alt_second_screen_load`；符号或 prologue 校验不匹配时保持原厂缓存行为。
- “连接管理器”主列表的最后一行是 CarPlay 设置入口。

### 日常操作不依赖 SD 卡

模式切换、菜单设置、RGI/卡片、启动动画/语音都优先使用车机内的脚本和副本，
SD 只用于安装、卸载、恢复和日志导出：

- `carplay_mode.sh` 优先车机
  `/eso/hmi/engdefs/scripts/mqb/carplay_hot_mode.sh`，拔卡后仍走热切换；
- `carplay_apply_runtime.sh` 优先车机脚本目录，设置热应用不再要求 SD；
- 安装时把启动动画变体和语音复制到车机
  `carplay-altscreen/startup_logo` / `startup_voice`，菜单切换不需要 SD；
- RGI/卡片 helper 优先车机 RGI 副本，SD 仅作安装源。

菜单加载阶段会写入：

```text
/tmp/carplay-v6-menu.state
```

其中应包含 `activator:newFactory:ok`、`factoryPatch:drawers:patched` 和
`factoryPatch:screen:built`。若没有这些标记，说明当前固件没有执行到菜单工厂。

### 绿色菜单

`CarPlay` 绿色菜单只保留安装/更新和卸载/恢复原厂两项。旧 `CarPlay Settings`
入口会在 Toolbox 更新时删除。卸载入口需要连按两次；第一次只确认，不修改车机。

菜单页面会直接提示：

- 本包包含 MMI Mirror 方向盘滚轮缩放。
- 安装期间保持 SD 卡插入，`RESULT: SUCCESS` 前不要断电。
- 回退入口是 `UNINSTALL / RESTORE FACTORY`，需要连按两次。
- 回退必须使用首次安装时的同一张 SD 卡（里面保存原厂备份）。

安装过程在屏幕上只显示每步一行 `===== N/9 ... =====` 和关键的
`MIRROR_ZOOM` / `SAFE_ROLLBACK` / `PROGRESS` 行；每个工具的完整输出写入
`install.log`，只有失败时才在屏幕显示末尾 12–20 行。这样绿色菜单不会因为
工具输出而翻好几页。

### 安装耗时

- 每步标题会附带上一步耗时（`prev Ns`），成功/失败行显示总耗时。
- `install.log` 里记录 `STEP <tag> rc=N elapsed=Ns`，可直接看出慢在哪一步。
- 状态标记不再每一步 `sync`，只在终态和失败回滚时同步。
- 安装事务的目录快照从每目录 3 遍校验降为 2 遍（复制 + 源/目标清单
  各一遍），减少 SD 卡重复读取。
- 主流程日志不再重复写入完整工具输出，只保留每步摘要和失败末尾；完整输出
  在同目录的 `<tag>.log`，减少一次 SD 卡读写。
- 升级安装时最可能的慢点是安装事务对 `backup/` 目录的整树快照和旧版本
  恢复；先用上面的耗时行确认，再决定是否进一步缩小快照范围。

## 日志

每次安装和恢复都会创建独立日志目录，并在屏幕最后的 `RESULT` 中直接打印
本次日志路径：

```text
MMI-Cockpit-Carplay/logs/v6/install_<时间>/
MMI-Cockpit-Carplay/logs/v6/restore_<时间>/
```

每个目录内主要有：

```text
install.log / restore.log   主流程日志（每步摘要与耗时；失败时附末尾 120 行）
RESULT.txt                  最终结果、失败阶段、是否已恢复、是否需重启
RECOVERY.txt                恢复失败时的下一步明确指引
<tag>.log                   每一步工具和安装器的完整输出
```

安装、恢复和热应用日志会直接保存在：

```text
MMI-Cockpit-Carplay/logs/v6/
```
安装和恢复历史。

QNX 的 `/tmp` 是扁平的共享内存命名空间，不能创建子目录。若 SD 卡暂时不可写，
程序会改用 `/tmp/carplay_v6_<操作>_<时间>_<pid>.log` 这样的普通文件继续记录，
不会再因 `mkdir /tmp/...` 报错而中止预检。

其他主要日志位置：

```text
MMI-Cockpit-Carplay/logs/operations/
MMI-Cockpit-Carplay/logs/install-transaction.log
MMI-Cockpit-Carplay/logs/restore-transaction.log
Backup/<firmware>/CarPlayRGI/
Backup/<firmware>/MMIMirror/
/tmp/altscreen_autostart.log
/tmp/mmi-mirror-display.log
/tmp/mmi-mirror-zoom.log
/tmp/mmi-mirror-wheel-zoom.log
/tmp/mmi-mirror-controller.log
```

安装中断后不要反复切换模式。重新插入同一张 SD 卡并再次执行安装，底层
安装事务和 MMI Mirror/RGI 安装事务会先恢复各自遗留状态。

## 安装失败时的自动恢复

从应用默认模式开始，安装器会记录明确的安装阶段。任一生产文件步骤失败或安装被中断
时，主安装器会自动启动原厂恢复，而不要求用户先判断失败发生在哪一层。

自动恢复会依次：

1. 停止 CarPlay 直显和 MMI Mirror。
2. 关闭 MMI Mirror AutoStart。
3. 尝试卸载 MMI Mirror 与 CarPlay RGI。
4. 调用完整原厂事务恢复。
5. 即使完整事务恢复不可用，也会从 `backup/original/files/` 回填原厂
   `smartphone_integrator.json` 和 `dio_manager.json`。
6. 移除当前安装启用的启动块、运行目录、模式快照和 RGI hook。
7. 校验原厂配置、启动块和项目残留。

最终 `RESULT` 会是以下两种之一：

- `FAILED_ROLLED_BACK`：安装失败，但原厂状态已经自动恢复并验证。
- `RECOVERY_REQUIRED`：自动恢复没有完全通过校验，需要立即使用绿色菜单 RESCUE。

这两种结果都会明确显示失败阶段和日志路径。

## 绿色菜单卸载与恢复

即使安装停在半路、完成标记尚未生成，也可以直接恢复：

```text
MQBCoding > Customization > CarPlay
> UNINSTALL / RESTORE FACTORY - press twice
```

第一次按只进入确认状态，不会修改车机；同一启动周期内再按一次才开始恢复。重启会
自动取消确认，避免误操作。

恢复入口不要求预先创建 `UNINSTALL` 文件。它依赖 SD 卡中的可信原厂备份，因此
必须插入首次安装时使用的同一张 SD 卡。
旧版的 `MMI-Cockpit-Carplay/UNINSTALL` 令牌仍兼容自动化调用，但绿色菜单已不再要求
手工创建。原厂恢复依赖 `MMI-Cockpit-Carplay/backup/original/`；请长期保留首次安装
生成的该目录，不要删除。

## 安全说明

- 仅在支持的 MIB2 High / MHI2Q 平台和匹配固件上使用。
- 安装和恢复期间保持供电与 SD 卡连接。
- 未完成 `RESULT` 前不要重启。
- MMI Mirror 的 AutoStart 长时间运行已知可能出现黑屏，长途使用优先手动启动。
- 两套显示技术都可能影响原车显示栈，实车使用前应先在安全、静止环境中验证。
- 恢复依赖首次安装保存的原厂备份；只要备份事务尚未完成，安装器会在写入
  生产文件前拒绝继续。备份目录不要手工修改或删除。

## 当前离线验证

- 189 个 Shell 脚本通过 `sh -n` 语法检查。
- 绿色菜单只剩两个脚本入口，所有菜单引用均能在 `Toolbox/scripts/` 找到。
- 各运行组件的包内 SHA256 清单全部通过。
- 双模式快照、切换、重启前待生效提示和损坏快照拒绝均已做脱机模拟。
- 已注入“RGI/MMI 安装中途失败”现场，验证原厂 JSON、DIO/AirPlay 二进制、
  firewall、universal hook、启动块和项目残留全部恢复。
- 已验证卸载/恢复第一次按键不改车机、第二次按键执行恢复。
- MMI 原生设置页已注入直显、MMI Mirror 和 RGI 恢复三套 HMI JAR。
- 原生设置页分别通过 CN、US、EU AUG22 原厂 HMI 类的编译链接检查。
- `config.ini` 映射、中文菜单资源和模式选择契约测试通过。
- `metainfo2.txt` 的主菜单文件大小和 SHA1 已复核。
- 热应用、模式切换、原生菜单、RGI 外观、启动动画/语音、滚轮缩放、触控点和安装
  恢复的离线测试全部通过。
- 包内全部可校验文件通过 `SHA256SUMS-FINAL.txt`。
- 同包重复安装走快速路径：安装器比较包内指纹文件与车机安装状态里的运行时
  文件 cksum，全部一致时跳过 AltScreen/Mirror
  的恢复与重装，直接返回 `RESULT: SUCCESS`，不需要重启；强制完整重装可设置
  `CARPLAY_V6_FORCE_FULL=1`。
- 修改包内容后运行 `sh Tools/update-package-hashes.sh`，会同时重算包内的三份校验清单。

上述验证不替代实车验证。首次安装后仍需分别确认 CarPlay 直显、MMI Mirror、
模式切换和卸载恢复。

## MMI Mirror 滚轮缩放

MMI Mirror 现在通过统一 HMI JAR 加入 CarPlay `changeMapZoomLevel` 方向盘滚轮桥接：

```text
ClusterService.onMagnificationChanged
  -> WheelZoomBridge
  -> /tmp/mmi-mirror-wheel-zoom.events
  -> native OEM_STEPS_V1 target-follow scheduler
  -> CarPlay changeMapZoomLevel
  -> /tmp/mmi-mirror-wheel-zoom.log
  -> mmi_mirror_zoom_watch.sh -> /tmp/mmi-mirror-zoom.state
  -> libmmi_live_zoom.so (LD_PRELOAD) 每帧缩放 glViewport，无渲染器重启
```

本地缩放行为：

- watcher 读取日志中的 `steps=`（缺省按 1 步），本地缩放量与 CarPlay 地图缩放一致；
- 缩放范围 0.25–1.50（最小比例 0.25，可以缩得更小）；
- 缩放映射默认 `absolute`：第一次滚轮事件作为 1.000 锚点，OEM 倍率 2500
  映射到最小比例；把 `Toolbox/apps/mmi-mirror/config.local` 的
  `MMI_MIRROR_ZOOM_MAP` 改为 `steps` 可回到按滚轮步进；
- `start_mmi_mirror.sh` 通过 `LD_PRELOAD` 加载 `libmmi_live_zoom.so`；hook 在每帧
  `glViewport` 时读取 `/tmp/mmi-mirror-zoom.state`，直接缩放 viewport，由 GL 裁剪，
  **不重启渲染器**；
- watcher 优先使用 200ms tick（`usleep`），没有 `usleep` 时回退 1s；
- 退出 MMI Mirror 或会话结束时删除 `/tmp/mmi-mirror-zoom.state`，下一会话从 1.000 开始；
- 如果 hook 缺失，launcher 自动回退到“输入停止后重启一次”；
- 渲染器默认不写 `--verbose`；需要诊断时设置 `MMI_MIRROR_VERBOSE=1`；
- 渲染器日志超过 `MMI_MIRROR_LOG_HARD_MAX_BYTES`（默认 512 KiB）时，通过一次渲染器
  重启完成轮转，避免 QNX `/tmp` 无限增长；
- `/tmp/mmi-mirror-basevideo.ready` 在日志重启期间保留，Java 继续持有 ctx80。

`libmmi_live_zoom.so` 是 QNX ARM EABI5 共享库，用 `Tools/build_live_zoom_hook.sh`
（clang/lld + QNX e_flags 修补）生成，不需要 QNX SDP。

CarPlay session 结束时，`ClusterStateController` 会重置 wheel bridge 标定值，避免下一
会话重放旧输入。Java 启动、回调注入和事件队列 smoke test 已通过；最终行为仍需实车
验证 MMI Mirror 画面缩放、地图刷新、反向滚动和长时间连续操作。

