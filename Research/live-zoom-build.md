# MMI Mirror 实时缩放（live zoom）源码补丁与构建说明

## 目标

当前 `mmi-mirror-display` 只在启动时读取四组 scale，所以每次滚轮缩放都要重启渲染器。
补丁让渲染器在每次 HMI poll（默认 100ms）时同时读取 `/tmp/mmi-mirror-zoom.state`，
把 `profile.scale` 乘以 zoom，并允许负坐标/超大 destination 由 OpenGL viewport 裁剪。
效果：滚轮变化实时生效，不再重启渲染器。

## 补丁

- 文件：`Research/live-zoom-native.patch`（4 个文件，115 行）
- 修改点：
  - `cluster_layout_state.h`：`ClusterLayoutState` 增加 `float zoom`，`operator==` 包含 zoom
  - `cluster_layout_state.cpp`：每次 `read()` 读取 `/tmp/mmi-mirror-zoom.state` 的 `scale=`
  - `base_video_layout_controller.cpp`：`scale = profile.scale * state.zoom`；移除 fit 上限和 x/y clamp
  - `gl_renderer.cpp`：允许负坐标/超大 destination（由 GL viewport 裁剪）

已用本地源码仓验证：

```text
git apply --check Research/live-zoom-native.patch   # 通过
```

## 应用

在 `MMI-Mirror` 源码仓根目录：

```sh
git apply /path/to/live-zoom-native.patch
```

## 构建（需要 QNX SDP 6.5）

Windows 主机：

```powershell
powershell -ExecutionPolicy Bypass -File .\build_windows.ps1
```

QNX / Linux 主机：

```sh
QNX_HOST=/path/to/qnx650/host/... QNX_TARGET=/path/to/qnx650/target/qnx6 ./build_qnx.sh
```

输出：

```text
MMI-Mirror/build/mmi-mirror-display
```

## 验证

```sh
file build/mmi-mirror-display
# ELF 32-bit LSB executable, ARM, EABI5, interpreter /usr/lib/ldqnx.so.2

strings build/mmi-mirror-display | grep -q /tmp/mmi-mirror-zoom.state \
  && echo LIVE_ZOOM=YES

sha256sum build/mmi-mirror-display
```

## 集成回 CarPlay V6 包（二进制构建完成后）

1. 替换 `Toolbox/apps/mmi-mirror/mmi-mirror-display`。
2. 更新 `V2.2-SHA256SUMS`、`V2.2-ARTIFACT-READY`、`BUILD_INFO.txt` 的 native SHA/size。
3. 删除旧的 `Tools/patch_mirror_image_zoom.py` 和对应的 NOP 偏移测试。
4. launcher 去掉 zoom 触发的重启；watcher 改用 0.1–0.2s tick（优先 `usleep`，不可用则回退 1s）。
5. 更新绿色菜单、README、CHECKLIST、tests；build id 升到 `6.1.1-mirror-zoom-rc6`。
6. 用 `Tools/update-package-hashes.sh` 重算三份清单，再部署 SD 卡。

## 给上游的 issue/PR 文本

标题：

```text
feat(mmi-mirror): live wheel zoom without renderer restart
```

正文：

```markdown
当前 renderer 的 scale 只在启动参数里，滚轮缩放需要重启渲染器。这个补丁让
`ClusterLayoutStateReader::read()` 在每次 HMI poll 时读取
`/tmp/mmi-mirror-zoom.state`，把 zoom 带入 `ClusterLayoutState`；
`BaseVideoLayoutController::resolve()` 使用 `profile.scale * zoom`，并允许
负坐标/超大 destination，由 GL viewport 裁剪。`ClusterLayoutState::operator==`
包含 zoom，所以 `v2_runtime` 的 `observed != state_now` 会自动触发
`apply_layout()`，无需重启。

V6.1.1 Rc4 的 watcher 已经按 0.04/step 写 `/tmp/mmi-mirror-zoom.state`
（范围 0.65–1.50），所以 Native 侧只需要这次读取和乘法。

需要你用 QNX SDP 6.5 编译一个新的 `mmi-mirror-display`，或合并补丁后发布。
```

English summary for the PR:

```text
The renderer currently takes its scale only at startup, so wheel zoom requires
a renderer restart. This patch makes ClusterLayoutStateReader::read() load the
zoom factor from /tmp/mmi-mirror-zoom.state on every HMI poll, carries it in
ClusterLayoutState, multiplies the profile scale in
BaseVideoLayoutController::resolve(), and lets the GL viewport clip negative or
oversized destinations. Because ClusterLayoutState::operator== now includes the
zoom, the existing observed != state_now check re-applies the layout live.
A QNX 6.5 rebuild of mmi-mirror-display is required.
```
