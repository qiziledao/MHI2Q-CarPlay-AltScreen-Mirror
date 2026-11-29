# CarPlay V6.1 First Official 实车测试清单

## 测试前

- 原车 CarPlay 能正常连接、发声、通话和使用 Siri。
- SD 卡根目录直接包含 `Toolbox/`、`config.ini` 和 `RGI/`。
- 只插一张 Toolbox SD 卡，测试期间保持供电。
- 保留已验证的 V6.0 备份和 V6.1 正式包。

## 第一步：更新 Toolbox

1. 长按 MENU 进入软件更新。
2. 选择 `MQB Coding Toolbox V6.1 First Official`。
3. 等更新结束并重新打开绿色菜单。

进入：

```text
MQBCoding > Customization > CarPlay V6
```

此时应当只看到：

```text
INSTALL / UPDATE - default CarPlay display
UNINSTALL / RESTORE FACTORY - press twice
```

如果仍看到 `CarPlay Settings`、`TEST PREFLIGHT`、模式切换或日志按钮，说明
Toolbox 没有更新成功，不要继续。

## 第二步：安装

按一次：

```text
INSTALL / UPDATE - default CarPlay display
```

等待：

```text
RESULT: SUCCESS
```

完成后完整重启车机。

## 第三步：原生菜单

进入：

```text
连接管理器 > 选项 > 关于 Apple CarPlay
```

确认能看到：

- 显示模式
- 手机转向卡片开关与位置
- 第二屏分辨率、帧率和物理尺寸
- RGI 开关、透明度和原车黑框
- 自定义 RGI 包：自动 / 关闭
- 自定义卡片白天/黑夜透明度
- 四种布局的卡片位置和大地图位置联动
- 第二屏开机动画开关
- 第二屏动画选择：Audi 四环 / 原厂
- 第二屏开机语音：关闭 / SQ5 原声 / 自定义语音
- Siri 短按

开机语音默认必须为“关闭”。测试“自定义语音”后，下一次第二屏 runtime
启动时应播放普通话女声：

```text
欢迎使用 CarPlay，祝您一路平安。
```

如果日志显示 `PHASE=DISCLAIMER_GATE result=TRIGGER`，随后出现
`PHASE=DISCLAIMER_AUDIO result=PLAYED`，表示触发和播放链路正常。

### 第三步补充：菜单值与旋钮

1. 打开菜单，确认“第二屏分辨率”显示 `1840x581（当前配置）`，
   “第二屏帧率”显示 `55 FPS（当前配置）`，没有被回退成 1440x455 / 30。
2. 在“连接管理器”主列表最后应能看到 V6 设置入口（原有连接条目之后），
   与连接条目同级；选中并按确认键应直接打开 V6 设置页，不需要右键选项。
   若没有出现，检查 `/tmp/carplay-v6-menu.state` 中的 `cmMain:` 标记。
3. 选中“RGI 黑底不透明度”，用中控旋钮旋转，确认数值以 5% 步进变化；
   停止旋转约 0.5 秒后自动应用，第二屏不重启。
4. 选中“白天底板透明度 / 黑夜底板透明度”，旋转到 40–60%，确认自定义
   格式 2 卡片底板同步变化。
5. 选中四种“卡片缩放（%）”，分别旋转到约 80% 和 120%，确认对应布局的
   卡片缩放；停止旋转后自动应用。格式 1 包的外观仍由包内图片决定。
6. 日志应包含 `rotary setting index=...`，且不应出现 `reboot_required=YES`。
7. 若旋钮无效，检查 `/tmp/carplay-v6-menu.state`：应出现
   `rangeModel:init index=...` 和 `range:index=... value=...`；只有 init
   没有 `range:` 说明旋钮事件没有到达该项，请把该文件带回。

### 第三步补充 2：触摸板 PoC

1. 连接 CarPlay，停在主屏 CarPlay 图标页。
2. 打开 V6 设置页；PoC 会自动向 stock 虚拟按键模型注入一次触摸板滑动。
3. 返回 CarPlay，确认图标页是否翻页；`/tmp/carplay-v6-menu.state` 应有
   `poc:swipe 3200037`（或 `3200038`）。
4. 若无反应，把该文件带回；说明 stock 终端模式没有接收注入，下一步需要
   改走真实触摸板事件的转发。
5. PoC 每次打开设置页都会注入一次，仅实验用途。

## 第四步：FPS 设置不重启第二屏

1. 在原生菜单把帧率从 30 改为 60。
2. 确认第二屏当前画面没有被主动停止。
3. 重新连接一次 CarPlay。
4. 确认车机和第二屏运行时没有被菜单主动重启。
5. 菜单底部应提示设置已保存并需要重新连接 CarPlay。

状态文件可检查：

```text
MMI-Cockpit-Carplay/logs/v6/hotapply_<时间>/
```

其中应包含：

```text
FPS/display state : SAVED
second_screen_restarted=NO
carplay_reconnect_required=YES
reboot_required=NO
RESULT: SUCCESS
```

## 第五步：RGI 叠加层热重载

修改 RGI 开关、透明度、自定义包或卡片外观，确认只有 RGI 叠加层重新加载；
CarPlay 第二屏画面不停止，也不需要完整重启车机。

## 第六步：自定义 RGI 包

1. 在 MMI 菜单选择 `自定义 RGI 包 > 关闭`。
2. 确认自定义卡片消失，内置 RGI 箭头按普通 RGI 设置显示。
3. 再选择 `自动`，确认自定义格式 2 卡片恢复。
4. 修改白天或黑夜透明度，确认卡片外观自动刷新。
5. 修改四种布局的位置或选择隐藏，切换仪表地图布局检查效果。
6. 打开 `经典/运动大地图位置联动`，移动经典大地图位置，确认运动大地图同步。

如果自定义包是格式 1，MMI 只控制自动/关闭；格式 1 的外观仍由包内图片决定。

## 第七步：卡片、分辨率和物理尺寸

修改手机转向卡片显示/隐藏或位置时，应直接在当前 CarPlay 会话内生效，不重连
CarPlay，也不重启第二屏。RC7 去掉了原生卡片配置缓存，正常应在 1–2 秒内切换。
日志应包含：

```text
second_screen_restarted=NO
carplay_reconnect_required=NO
PHASE=PHONE_CARD_LAYOUT_TARGET
PHASE=PHONE_CARD_UI_REFRESH
```

以上 PHONE_CARD 日志在 `/tmp/altscreen_hook.log`。若卡片仍不变，收集该文件；
再检查 `state/card.conf` 与 `state/card.enabled` / `cluster-card-layout.txt`
是否已更新。

修改分辨率或物理尺寸后，原生菜单应提示重新连接 CarPlay。拔出并重新连接 iPhone
一次即可，不需要完整重启车机。

## 第八步：模式热切换

在 CarPlay 已连接、导航运行时，连续在 MMI 原生菜单切换：

```text
CarPlay 直显 -> MMI Mirror -> CarPlay 直显
```

确认：

- 中控主界面不重启。
- CarPlay 连接不断开。
- 第二屏在切换期间不会长时间黑屏。
- `carplay_hot_mode.sh` 日志显示 `jar_replaced=NO` 和 `reboot_required=NO`。
- Mirror 模式下只显示 MMI 镜像，不出现 RGI 转向卡片。
- 切换失败时自动回到此前模式。

以下项目仍需要 HMI/车机重启：

以下项目仍属于 HMI 或模式所有权，修改后需要 HMI/车机重启：

- Siri 短按

先保持 CarPlay 直显作为默认模式，最后再测试 MMI Mirror。

## 第九步：MMI Mirror 最大化和运动左对齐

切换到 MMI Mirror 后分别检查：

- 经典大地图应明显大于 V6.3 的 `0.63` 缩放。
- 经典小地图、运动大地图应保持完整可见。
- 运动小地图应贴近左侧，并尽量完整显示可操作区域。
- 若画面超出可见区，先记录 MMI Mirror 日志，再只调整
  `Toolbox/apps/mmi-mirror/config.local` 的 sport-small offset。

方向盘滚轮测试：

1. 保持 MMI Mirror 模式并启动一条 CarPlay 导航路线。
2. 分别向上、向下滚动方向盘右侧滚轮。
3. 确认 MMI Mirror 内的 CarPlay 地图缩放方向和步数正确；一次回调里带
   `steps=2..16` 时，镜像画面应与地图缩放同一量。
4. 快速连续滚动并反向滚动，确认不会过冲、卡死或在一次操作后继续漂移；
   向下滚动应能缩到约 0.25，之后不再继续缩小。
5. 断开并重新连接 CarPlay，确认上一次会话的滚轮输入不会在下一会话重放。
6. 滚动过程中镜像画面应实时缩放；滚轮停止后渲染器不应因为缩放重启。
   若看到重启，检查 `/tmp/mmi-mirror-display.log` 是否有
   `live_zoom=1` 和 `zoom_apply=live_glviewport_hook`；没有则说明
   `libmmi_live_zoom.so` 未加载，launcher 会回退到 RC4 的重启方案。
7. 断开并重新连接 CarPlay，或退出 MMI Mirror / 切换模式后再次进入，确认
   画面回到 1.000 缩放，不会继承上一次的缩放状态。
8. 需要详细诊断时设置 `MMI_MIRROR_VERBOSE=1`；默认不写 `--verbose`，日志
   超过 `MMI_MIRROR_LOG_HARD_MAX_BYTES`（默认 512 KiB）时渲染器会重启一次
   完成轮转。
9. 绝对映射已默认开启。若要对比，把 `Toolbox/apps/mmi-mirror/config.local`
   的 `MMI_MIRROR_ZOOM_MAP` 改为 `steps` 并重新进入 MMI Mirror，确认回到固定
   步进；再改回 `absolute`。absolute 下第一次滚轮以当前倍率为 1.000 锚点；
   向缩小方向滚到 OEM 端点（2500）应到达 `MMI_MIRROR_ZOOM_MIN`（默认 0.25），
   反向滚回应回到 1.000。若起点已经是最缩小端点，OEM 不再发事件，画面不会
   继续缩；这是绝对映射的预期边界。

日志应包含：

```text
WHEEL_CALLBACK_RAW
WHEEL_ZOOM_INPUT
MMI_MIRROR_LOCAL_ZOOM net_steps=
live_zoom=1
zoom_apply=live_glviewport_hook
PHASE=WHEEL_ZOOM_QUEUE
PHASE=WHEEL_ZOOM_PACED_SEND
PHASE=CLUSTER_ZOOM_SUBMIT
```

镜像本地放大的 Native 日志应出现 `image_zoom=1.000`、`live_zoom=1` 和
`zoom_apply=live_glviewport_hook`。viewport 缩放不改变 destination 矩形，
所以 `layout:` 仍显示基础 scale（约 0.94），这是预期行为。

## 第十步：第二屏开机动画

1. 保持 CarPlay 直显模式。
2. 在 MMI 菜单把 `第二屏开机动画` 设为 `开启`。
3. 把 `第二屏动画选择` 选为 `Audi 四环`。
4. 菜单保存后第二屏 runtime 自动重启，检查是否播放 Audi 四环动画。
5. 将 `第二屏开机动画` 设为 `关闭`，确认再次启动时直接进入 CarPlay。
6. 将动画选择设为 `原厂` 并开启，确认原厂启动动画恢复。

日志应包含：

```text
STARTUP_LOGO=APPLIED enabled=1 animation=audi
PHASE=STARTUP_LOGO_BEGIN
PHASE=STARTUP_LOGO_END
```

## 第十步补充：第二屏开机语音

在 `连接管理器 > 选项 > 关于 Apple CarPlay` 中选择
`第二屏开机语音`：

1. `关闭`：默认，不播放语音。
2. `SQ5 原声`：播放源视频前 6.8 秒音频。
3. `自定义语音`：播放 Tingting 女声：
   `欢迎使用 CarPlay，祝您一路平安。`

选择后，下一次第二屏 runtime 启动时播放。日志应包含：

```text
PHASE=DISCLAIMER_AUDIO result=PLAYED
STARTUP_VOICE=APPLIED
```

旧版 6.9 秒免责声明 WAV 不应再被播放；默认 `off.audio` 是 0 字节 PCM 的 WAV。

## 第十一步：恢复演练

进入绿色菜单：

```text
MQBCoding > Customization > CarPlay V6
> UNINSTALL / RESTORE FACTORY - press twice
```

第一次按下只进入确认状态，不会修改车机。第二次按下才开始恢复原厂。
等待：

```text
RESULT: SUCCESS
```

然后完整重启，确认原厂 CarPlay 正常。

## 停止条件

- 绿色菜单仍显示旧的配置入口。
- 安装或热应用结果不是 `RESULT: SUCCESS`。
- 仪表黑屏、花屏或持续闪烁。
- 原车 CarPlay、电话、音频或方向盘按键异常。
- `reboot_required=YES` 出现在本应热应用成功的 FPS/RGI 操作中。

## 恢复

- 热应用失败：完整重启一次，然后检查
  `MMI-Cockpit-Carplay/logs/v6/hotapply_<时间>/`。
- 安装失败：安装器会自动尝试恢复原厂。
- 系统异常：双击 `UNINSTALL / RESTORE FACTORY`。
