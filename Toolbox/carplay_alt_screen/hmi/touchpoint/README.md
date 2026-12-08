# 触控点（touchpoint）移植

`carplay_hook-touchpoint-donor.jar` 是早期测试树里的
`Toolbox/carplay_alt_screen/hmi/carplay_hook-basevideo3.jar`，它在我们同一条
HMI 基线上增加了「触控点」功能：MMI 触控板驱动 CarPlay 主屏上的圆点光标，
轻点/按旋钮等于点击手机屏幕。

## 来源与状态

- 实现来源（donor 的 BUILD_INFO.txt）：
  `MHI2Q_INSIDE_5_0_8_BRANCH_TOUCHBUTTON_0E906D3_DONATED_TOUCHCURSOR_R7`
- 提供者：黑米豆（见 donor 的文件夹名与 BUILD_INFO 的 touchpoint 记录）
- 编译日期：2026-12-02
- 车机验证：`touchpoint_vehicle_validation=PENDING`（提供者尚未实车验证）
- 许可：HMI JAR 属 GPL-3.0 部分，见 `../../NOTICE.md`

## 与我们的基线关系

donor 与我们直显用的 `carplay_hook-basevideo3.jar` 是同一份构建
（`Build: 2026-10-11-allemon-1289981-lifecycle-review`）。除下面这些类外，
两边共享的类字节完全一致：

- 新增 33 个类：`com/luka/carplay/touchpoint/*`
- 替换 1 个：`com/luka/carplay/cursor/CursorController.class`（DPAD 版 → DPAD+POINT 超集）
- 替换 1 个：`com/luka/carplay/cursor/CursorController$PointerInput.class`（新增内部接口）
- 替换 3 个：`com/luka/carplay/CarPlayHook.class` 及 `$2`/`$3`
  （加 `framework()` 访问器，以及 activate/deactivate 中的触控点生命周期调用）

## 合并方法

```bash
sh Toolbox/carplay_alt_screen/hmi/touchpoint/MERGE-TOUCHPOINT.sh
sh Toolbox/carplay_alt_screen/hmi/touchpoint/MERGE-TOUCHPOINT.sh --overlay <jar>
sh Toolbox/carplay_alt_screen/hmi/config-ui/BUILD-MENU-JAR.sh
```

- 默认模式用于直显的 `carplay_hook-basevideo3.jar`：校验 donor 与目标其余类完全一致，
  并换上 donor 的 `CarPlayHook`。
- `--overlay` 用于 MMI Mirror（`carplay_hook-unified.jar`）和 RGI（`carplay_hook.jar`）
  两个更老的 HMI 构建：校验触点事件中继类一致，保留目标自己的 `CarPlayHook`，
  另外补上旧构建缺少的 `Log` / `StateFile` 类。
- `BUILD-MENU-JAR.sh` 会自动对三份 JAR 执行合并、速度补丁、`framework()` 调用改写，
  以及给旧 hook 插入 `TouchpadLifecycle` 生命周期调用，然后注入 CarPlay 菜单。

## 行为边界

- 默认开启：`config.ini [touchpad] touchpoint = true`。关掉后触控点类不会被加载，
  触控板仍是原来的 DPAD 焦点移动。
- 速度：`[touchpad] speed` 百分比（20-150，默认 75 = 快档），引擎每次挂载时读取。
- 生效条件：CarPlay 会话协商为 `Audi MMI` 1024x480、触控板 1024x1024、带触摸能力位；
  其它情况 TouchPointEngine 自动按不支持处理，不影响使用。
- 修改后需整车重启，并重连一次 CarPlay 才会读取新的 `state/touchpad.conf`。
