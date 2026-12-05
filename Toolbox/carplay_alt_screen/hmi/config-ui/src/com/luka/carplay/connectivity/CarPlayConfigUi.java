/*
 * V6 native MMI settings screen.
 *
 * Patches the stock Connection Manager "About Apple CarPlay" screen and uses
 * the existing V6 shell helpers as the single source of truth.  All config.ini
 * values and the display mode are therefore identical to the green menu.
 */
package com.luka.carplay.connectivity;

import com.luka.carplay.framework.Log;
import de.audi.atip.base.IFrameworkAccess;
import de.audi.atip.hmi.IDrawerContextConnectivity;
import de.audi.atip.hmi.model.ChoiceModel;
import de.audi.atip.hmi.model.HMIModel;
import de.audi.atip.hmi.model.ListCell;
import de.audi.atip.hmi.model.RangeModel;
import de.audi.atip.hmi.model.RangeListener;
import de.audi.atip.hmi.model.VirtualButtonModel;
import de.audi.atip.hmi.model.list.BaseListModel;
import de.audi.atip.hmi.model.list.EvoListRow;
import de.audi.atip.hmi.modelaccess.HMIModelGUI;
import de.audi.atip.hmi.event.JoystickEvent;
import de.audi.atip.hmi.event.KeyEvent;
import de.audi.atip.hmi.event.ModelUpdateEvent;
import de.audi.atip.hmi.event.WheelButtonEvent;
import de.audi.atip.hmi.model.listener.DefaultChoiceListener;
import de.audi.atip.hmi.view.HMIView;
import de.audi.atip.hmi.view.IDrawerController;
import de.audi.atip.hmi.view.Screen;
import de.audi.atip.model.ConnectivityModelBank;
import de.audi.tghu.connectivity.hmi.evohigh.ConnectivityScreenFactory;
import de.audi.tghu.connectivity.hmi.evohigh.FontFactory;
import de.esolutions.hmi.widgets.audi.base.AbstractScreenWidget;
import de.esolutions.hmi.widgets.audi.base.AbstractWidget;
import de.esolutions.hmi.widgets.audi.base.InitializationContext;
import de.esolutions.hmi.widgets.audi.base.widgets.AbstractWidgetController;
import de.esolutions.hmi.widgets.audi.evo.PropertyObject;import de.esolutions.hmi.widgets.audi.evo.high.widgets.AbstractRendererHigh;
import de.esolutions.hmi.widgets.audi.evo.high.widgets.CompositeRendererHigh;
import de.esolutions.hmi.widgets.audi.evo.widgets.DrawerController;
import de.esolutions.hmi.widgets.audi.evo.widgets.LabelController;
import de.esolutions.hmi.widgets.audi.evo.widgets.menu.InfolineController;
import de.esolutions.hmi.widgets.audi.evo.widgets.menu.InfolineTimerController;
import de.esolutions.hmi.widgets.audi.evo.widgets.menu.ListController;
import de.esolutions.hmi.widgets.audi.evo.widgets.menu.MenuController;
import de.esolutions.hmi.widgets.audi.evo.widgets.menu.MenuItemController;
import de.esolutions.hmi.widgets.audi.evo.widgets.menu.MenuItemIndex;
import de.esolutions.hmi.widgets.audi.evo.widgets.menu.MenuViewport;
import de.esolutions.hmi.widgets.audi.evo.widgets.menu.MultiLineMenuItemController;
import de.esolutions.hmi.widgets.audi.evo.widgets.menu.list.IListWidgetDataAccess;
import de.esolutions.hmi.widgets.audi.evo.widgets.menu.list.ListItemFactory;
import de.esolutions.hmi.widgets.audi.base.StringUtility;
import java.io.BufferedReader;
import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.InputStreamReader;
import java.util.List;

public final class CarPlayConfigUi {
    private static final String TAG = "CarPlayV6Cfg";
    private static final String CONFIG_FILE =
        "/mnt/app/root/carplay-altscreen/config.ini";
    private static final String MODE_SELECTED =
        "/mnt/app/root/carplay-mode/selected";
    private static final String MODE_ALT_MARKER =
        "/mnt/app/root/carplay-altscreen/state/basevideo3.enabled";
    private static final String MODE_MIRROR_MARKER =
        "/eso/hmi/engdefs/scripts/mqb/.mmi_mirror_autostart";
    private static final String CFG_HELPER =
        "/eso/hmi/engdefs/scripts/mqb/altscreen_cfg_ui.sh";
    private static final String APPLY_HELPER =
        "/eso/hmi/engdefs/scripts/mqb/carplay_apply_runtime.sh";
    private static final String RGI_MENU_HELPER =
        "/eso/hmi/engdefs/scripts/mqb/carplay_rgi_manifest_ui.sh";
    private static final String BOOT_HELPER =
        "/eso/hmi/engdefs/scripts/mqb/carplay_startup_logo_ui.sh";
    private static final String STARTUP_VOICE_HELPER =
        "/eso/hmi/engdefs/scripts/mqb/carplay_startup_voice_ui.sh";
    private static final String MODE_HELPER =
        "/eso/hmi/engdefs/scripts/mqb/carplay_mode.sh";

    private static final int DRAWER_CM_OPT = 2500001;
    private static final int SCREEN_CM_MAIN = 2500005;
    private static final int CM_LIST_MODEL_ID = 2500193;
    private static final long CARPLAY_LIST_ROW_ID = 0x4C565601L;
    private static final int SCREEN_ABOUT_CARPLAY = 2500140;
    private static final int EVENT_ABOUT_CARPLAY = 2500228;
    private static final int EVENT_WLAN_SETTINGS = 2500073;
    private static final int INTERNAL_ID_OPT_CARPLAY = 2500271;

    // Model IDs in the Connectivity module. These IDs are not used by V4/V6.
    private static final int MODEL_BASE = 2500900;
    private static final int[] MODELS = new int[]{
        2500900, 2500901, 2500902, 2500903, 2500904,
        2500905, 2500906, 2500907, 2500908, 2500909,
        2500910, 2500911, 2500912, 2500913, 2500914,
        2500915, 2500916, 2500917, 2500918, 2500919,
        2500920, 2500921, 2500922, 2500923, 2500924,
        2500925, 2500926, 2500927, 2500928, 2500929,
        2500930, 2500931, 2500932, 2500933
    };
    private static final int MODEL_COUNT = MODELS.length;

    private static final int TEXT_BASE = 2501600;
    private static final int TEXT_END = 2501649;
    private static final int TEXT2_BASE = 2501800;
    private static final int TEXT3_BASE = 2501900;

    private static final String[] FALLBACK_TEXTS = new String[]{
        "CarPlay 设置",
        "显示模式",
        "CarPlay 直显（AltScreen）",
        "导航镜像（MMI Mirror）",
        "切换会停止当前仪表显示；完整重启后生效。",

        "导航地图转向卡",
        "显示或隐藏 CarPlay 导航地图转向卡；更改后第二屏会自动重启一次（约 2-3 秒），若卡片仍未变化请重连一次 CarPlay。",
        "转向卡位置",
        "左",
        "右",
        "上",
        "选择导航地图转向卡的位置；更改后第二屏会自动重启一次（约 2-3 秒），若卡片仍未移动请重连一次 CarPlay。",

        "第二屏分辨率",
        "1440x455（默认）",
        "1920x607",
        "1280x404",
        "1152x364",
        "720x228",
        "手机第二屏渲染分辨率；修改后重新连接 CarPlay。",

        "第二屏帧率",
        "30 FPS（默认）",
        "60 FPS",
        "20 FPS",
        "15 FPS",
        "仪表第二屏目标帧率；保存后重新连接 CarPlay 生效，不重启第二屏。",

        "仪表屏物理尺寸",
        "200x75 mm（默认）",
        "292x110 mm",
        "365x138 mm",
        "146x55 mm",
        "上报给手机的第二屏物理尺寸；修改后重新连接 CarPlay。",

        "原厂 RGI 导航箭头",
        "显示或隐藏仪表原厂 RGI 导航箭头；修改后自动应用，无需重启整车。",
        "原厂 RGI 黑底不透明度",
        "1.0（实心）",
        "0.8",
        "0.6",
        "0.4",
        "0.0（透明）",
        "调整 RGI 箭头下方黑色底的不透明度；修改后自动应用，无需重启整车。",

        "原厂 RGI 转向黑框",
        "显示或隐藏原厂 RGI 转向距离黑框；修改后自动应用，无需重启整车。",
        "方向盘语音键短按 Siri",
        "CarPlay 时短按语音键打开或关闭 Siri；修改后需要 HMI 重启。",
        "RGI 仅重载叠加层；卡片直接生效；FPS/分辨率需重连；Siri 需 HMI 重启",
        "设置已保存并自动应用。",
        "设置已保存并应用；请重新连接一次 CarPlay。",
        "设置已保存；需要 HMI/车机重启后生效。",
        "设置已保存，但热应用失败；完整重启车机后重试。",
        "设置已保存；MMI Mirror 模式下不会热应用。"
    };

    private static final String[] FALLBACK2_TEXTS = new String[]{
        "自定义 RGI 包",
        "自动（检测 SD 卡）",
        "关闭（使用内置箭头）",
        "自动加载 SD 卡 RGI/ 中第一个有效包；关闭后使用上面的内置 RGI 设置。",

        "自定义 RGI 白天透明度",
        "0%（实心）", "20%", "40%", "50%", "60%", "80%", "100%（透明）",
        "只修改自定义格式 2 卡片的白天底板透明度，文字和箭头颜色不变。",

        "自定义 RGI 黑夜透明度",
        "0%（实心）", "20%", "40%", "50%", "60%", "80%", "100%（透明）",
        "只修改自定义格式 2 卡片的黑夜底板透明度。",

        "自定义 RGI 经典大地图位置",
        "默认", "靠左", "居中", "靠右", "隐藏",
        "调整格式 2 卡片在经典大地图中的位置；隐藏后该布局不显示卡片。",

        "自定义 RGI 运动大地图位置",
        "默认", "靠左", "居中", "靠右", "隐藏",
        "调整格式 2 卡片在运动大地图中的位置；隐藏后该布局不显示卡片。",

        "自定义 RGI 经典小地图位置",
        "默认", "靠左", "居中", "靠右", "隐藏",
        "调整格式 2 卡片在经典小地图中的位置；隐藏后该布局不显示卡片。",

        "自定义 RGI 运动小地图位置",
        "默认", "靠左", "居中", "靠右", "隐藏",
        "调整格式 2 卡片在运动小地图中的位置；隐藏后该布局不显示卡片。",

        "自定义 RGI 位置联动",
        "关闭", "开启",
        "开启后修改任一大型地图卡片位置，会同时更新经典和运动大地图。",

        "1840x581（当前配置）",
        "55 FPS（当前配置）",

        "自定义 RGI 经典大地图缩放（%）",
        "自定义 RGI 运动大地图缩放（%）",
        "自定义 RGI 经典小地图缩放（%）",
        "自定义 RGI 运动小地图缩放（%）",
        "旋转旋钮调整卡片缩放，20-200%；停止旋转后自动应用。",
        "自定义 RGI 经典大地图 X（0-1200）",
        "自定义 RGI 经典大地图 Y（0-360）",
        "自定义 RGI 运动大地图 X（0-1200）",
        "自定义 RGI 运动大地图 Y（0-360）",
        "自定义 RGI 经典小地图 X（0-1200）",
        "自定义 RGI 经典小地图 Y（0-360）",
        "自定义 RGI 运动小地图 X（0-1200）",
        "自定义 RGI 运动小地图 Y（0-360）",
        "旋转旋钮调整卡片位置；X=576 为水平居中；停止后自动应用。",

        "自定义 RGI 样式",
        "自动（排序第一个包）",
        "灵动卡片（glass-motion）",
        "磨砂卡片（glass-card）",
        "藏青导航（navy-motion）",
        "碳黑琥珀（onyx-motion）",
        "精致导航（refined-motion）",
        "选择仪表 RGI 卡片样式；切换会重启一次 RGI 渲染器（闪一下）。",

        "60%", "80%", "100%", "120%", "150%", "200%",
        "左 0", "149", "300", "居中 576", "800", "右 1050",
        "0", "21", "60", "120", "180", "240", "300",

        "0", "50", "100", "150", "200", "250", "300", "350",
        "400", "450", "500", "550", "600", "650", "700", "750",
        "800", "850", "900", "950", "1000", "1050", "1100", "1150",
        "1200",
        "0", "20", "40", "60", "80", "100", "120",
        "140", "160", "180", "200", "220", "240", "260", "280",
        "300", "320", "340", "360",        "60%", "70%", "80%", "90%",
        "100%", "110%", "120%", "130%", "140%", "150%", "160%", "170%",
        "180%", "190%", "200%"
    };

    private static final String[] FALLBACK3_TEXTS = new String[]{
        "第二屏开机动画",
        "关闭（直接显示 CarPlay）",
        "开启（播放所选动画）",
        "关闭后跳过第二屏启动动画；切换后自动重启第二屏 runtime。",
        "第二屏动画选择",
        "Audi 四环",
        "原厂",
        "选择第二屏启动时播放的动画资源。",
        "第二屏开机语音（当前关闭）",
        "关闭（安全固定）",
        "暂不可用",
        "暂不可用",
        "音频段参与安全测量；当前版本禁止修改，避免第二屏 Shader 解码失效。"
    };

    private static final int IDX_MODE = 0;
    private static final int IDX_CARD = 1;
    private static final int IDX_CARD_POS = 2;
    private static final int IDX_RESOLUTION = 3;
    private static final int IDX_FPS = 4;
    private static final int IDX_PHYSICAL = 5;
    private static final int IDX_RGI = 6;
    private static final int IDX_OPACITY = 7;
    private static final int IDX_BLACK_FRAME = 8;
    private static final int IDX_SIRI = 9;
    private static final int IDX_CUSTOM_PACK = 10;
    private static final int IDX_CUSTOM_DAY = 11;
    private static final int IDX_CUSTOM_NIGHT = 12;
    private static final int IDX_CUSTOM_CLASSIC_BIG = 13;
    private static final int IDX_CUSTOM_SPORT_BIG = 14;
    private static final int IDX_CUSTOM_CLASSIC_SMALL = 15;
    private static final int IDX_CUSTOM_SPORT_SMALL = 16;
    private static final int IDX_CUSTOM_LINK_BIG = 17;
    private static final int IDX_BOOT_SCREEN = 18;
    private static final int IDX_BOOT_ANIMATION = 19;
    private static final int IDX_BOOT_VOICE = 20;
    private static final int IDX_SCALE_CLASSIC_BIG = 21;
    private static final int IDX_SCALE_SPORT_BIG = 22;
    private static final int IDX_SCALE_CLASSIC_SMALL = 23;
    private static final int IDX_SCALE_SPORT_SMALL = 24;
    private static final int IDX_RGI_X_CLASSIC_BIG = 25;
    private static final int IDX_RGI_Y_CLASSIC_BIG = 26;
    private static final int IDX_RGI_X_SPORT_BIG = 27;
    private static final int IDX_RGI_Y_SPORT_BIG = 28;
    private static final int IDX_RGI_X_CLASSIC_SMALL = 29;
    private static final int IDX_RGI_Y_CLASSIC_SMALL = 30;
    private static final int IDX_RGI_X_SPORT_SMALL = 31;
    private static final int IDX_RGI_Y_SPORT_SMALL = 32;
    private static final int IDX_RGI_STYLE = 33;

    private static final String[] RESOLUTIONS = new String[]{
        "1440x455", "1920x607", "1280x404", "1152x364", "720x228", "1840x581"
    };
    private static final String[] FPS_VALUES = new String[]{
        "30", "60", "20", "15", "55"
    };
    private static final String[] PHYSICAL_SIZES = new String[]{
        "200x75", "292x110", "365x138", "146x55"
    };
    private static final String[] OPACITIES = new String[]{
        "1.0", "0.8", "0.6", "0.4", "0.0"
    };
    private static final String[] POSITIONS = new String[]{
        "left", "right", "top"
    };
    private static final String[] CUSTOM_PACK_VALUES = new String[]{
        "auto", "off"
    };
    private static final String[] RGI_STYLE_VALUES = new String[]{
        "auto", "glass-motion", "glass-card", "navy-motion", "onyx-motion",
        "refined-motion"
    };

    /*
     * Preset ladders replace the old rotary rows. A range row on this HMI must
     * swallow the wheel to change its value, which traps the selection; choice
     * rows navigate and animate like stock settings instead.
     */
    private static final int[] PCT_PRESETS = {0, 20, 40, 50, 60, 80, 100};
    private static final int[] SCALE_PRESETS = {
        60, 70, 80, 90, 100, 110, 120, 130, 140, 150, 160, 170,
        180, 190, 200
    };
    private static final int[] X_PRESETS = {
        0, 50, 100, 150, 200, 250, 300, 350, 400, 450, 500, 550,
        600, 650, 700, 750, 800, 850, 900, 950, 1000, 1050, 1100, 1150,
        1200
    };
    private static final int[] Y_PRESETS = {
        0, 20, 40, 60, 80, 100, 120, 140, 160, 180, 200, 220,
        240, 260, 280, 300, 320, 340, 360
    };
    private static final int[] PCT_TEXT_OFF = {5, 6, 7, 8, 9, 10, 11};
    private static final int[] SCALE_TEXT_OFF = {
        141, 142, 143, 144, 145, 146, 147, 148, 149, 150, 151, 152,
        153, 154, 155
    };
    private static final int[] X_TEXT_OFF = {
        97, 98, 99, 100, 101, 102, 103, 104, 105, 106, 107, 108,
        109, 110, 111, 112, 113, 114, 115, 116, 117, 118, 119, 120,
        121
    };
    private static final int[] Y_TEXT_OFF = {
        122, 123, 124, 125, 126, 127, 128, 129, 130, 131, 132, 133,
        134, 135, 136, 137, 138, 139, 140
    };

    private static int[] presetFor(int index) {
        if (index == IDX_OPACITY || index == IDX_CUSTOM_DAY
                || index == IDX_CUSTOM_NIGHT) return PCT_PRESETS;
        if (index >= IDX_SCALE_CLASSIC_BIG && index <= IDX_SCALE_SPORT_SMALL)
            return SCALE_PRESETS;
        if (isRgiPosIndex(index)) return (index % 2 == 1) ? X_PRESETS : Y_PRESETS;
        return null;
    }

    private static int[] presetTextOffFor(int index) {
        if (index == IDX_OPACITY || index == IDX_CUSTOM_DAY
                || index == IDX_CUSTOM_NIGHT) return PCT_TEXT_OFF;
        if (index >= IDX_SCALE_CLASSIC_BIG && index <= IDX_SCALE_SPORT_SMALL)
            return SCALE_TEXT_OFF;
        if (isRgiPosIndex(index)) return (index % 2 == 1) ? X_TEXT_OFF : Y_TEXT_OFF;
        return null;
    }

    private static int presetValue(int index, int slot) {
        int[] p = presetFor(index);
        if (p == null) return slot;
        if (slot < 0) slot = 0;
        if (slot >= p.length) slot = p.length - 1;
        return p[slot];
    }

    private static int presetSlot(int index, int actual) {
        int[] p = presetFor(index);
        if (p == null) return actual;
        int best = 0;
        int bestd = Integer.MAX_VALUE;
        for (int i = 0; i < p.length; i++) {
            int d = Math.abs(p[i] - actual);
            if (d < bestd) { bestd = d; best = i; }
        }
        return best;
    }

    /* Values read from config/manifest are real numbers; the menu stores slots. */
    private static void normalizePresetSlots() {
        for (int i = 0; i < VALUES.length; i++) {
            if (presetFor(i) != null) VALUES[i] = presetSlot(i, VALUES[i]);
        }
    }
    private static final String[] ALPHA_VALUES = new String[]{
        "0", "20", "40", "50", "60", "80", "100"
    };
    private static final String[] STARTUP_VOICE_VALUES = new String[]{
        "off", "sq5", "custom"
    };
    private static final String[] PLACE_VALUES = new String[]{
        "default", "left", "center", "right", "hidden"
    };
    private static final String[] BOOT_ENABLED_VALUES = new String[]{
        "false", "true"
    };
    private static final String[] BOOT_ANIMATION_VALUES = new String[]{
        "audi", "stock"
    };

    private static final int[] DEFAULTS = new int[]{
        0, 1, 0, 0, 0, 0, 0, 100, 1, 1,
        0, 20, 20, 0, 0, 0, 0, 1, 1, 0, 0,
        100, 100, 80, 80,
        149, 21, 149, 21, 748, 61, 0, 177, 0
    };
    private static final int[] VALUES = new int[MODEL_COUNT];
    private static final ChoiceModel[] choiceModels = new ChoiceModel[MODEL_COUNT];
    private static final RangeModel[] rangeModels = new RangeModel[MODEL_COUNT];
    private static final Object ROTARY_APPLY_LOCK = new Object();
    private static final Object ROTARY_QUEUE_LOCK = new Object();
    private static final int[] ROTARY_PENDING = new int[MODEL_COUNT];
    private static final boolean[] ROTARY_QUEUED = new boolean[MODEL_COUNT];
    private static final MenuItemController[] menuItems =
        new MenuItemController[MODEL_COUNT];

    private static final int[] SUBMENU_BITMAPS = new int[]{39, 39, 39, 39};
    private static final int[] COMBO_BITMAPS = createComboBitmaps();
    private static volatile IFrameworkAccess framework;
    private static volatile MenuController menu;
    private static volatile MenuItemController statusItem;
    private static volatile boolean loaded;

    private CarPlayConfigUi() {}

    public static void mark(String event) {
        FileOutputStream out = null;
        try {
            String line = System.currentTimeMillis() + " " + event + "\n";
            out = new FileOutputStream("/tmp/carplay-v6-menu.state", true);
            out.write(line.getBytes("UTF-8"));
        } catch (Throwable t) {
            /* Diagnostic marker only. */
        } finally {
            try { if (out != null) out.close(); } catch (Throwable t) {}
        }
    }

    public static ConnectivityModelBank newBank() {
        mark("newBank:begin");
        try {
            reload();
            ConnectivityModelBank bank = new Bank();
            mark("newBank:ok");
            return bank;
        } catch (Throwable t) {
            /*
             * The settings menu must never take the native Connectivity/Phone
             * menus down with it. Fall back to the untouched stock bank.
             */
            mark("newBank:fallback=" + t);
            log("V6 model bank fallback: " + t);
            return new ConnectivityModelBank();
        }
    }

    public static IDrawerController[] patchDrawerArray(
            IDrawerController[] drawers, IFrameworkAccess fw, int terminal) {
        framework = fw;
        mark("factoryPatch:drawers:terminal=" + terminal);
        try {
            if (drawers == null) return null;
            Factory helper = new Factory(fw);
            for (int i = 0; i < drawers.length; i++) {
                if (drawers[i] instanceof DrawerController
                        && ((DrawerController) drawers[i]).getID() == DRAWER_CM_OPT) {
                    try {
                        helper.patchOptionDrawer((DrawerController) drawers[i], terminal);
                        mark("factoryPatch:drawers:patched");
                    } catch (Throwable t) {
                        mark("factoryPatch:drawers:failed=" + t);
                        log("factory drawer patch failed: " + t);
                    }
                }
            }
        } catch (Throwable t) {
            mark("factoryPatch:drawers:fallback=" + t);
            log("factory drawer fallback: " + t);
        }
        return drawers;
    }

    public static Screen patchScreen(
            Screen screen, IFrameworkAccess fw, int id, int terminal) {
        framework = fw;
        if (id == SCREEN_CM_MAIN && screen instanceof AbstractScreenWidget) {
            try {
                mark("factoryPatch:screen:2500005");
                patchMainList((AbstractScreenWidget) screen, terminal);
                mark("factoryPatch:cmMain:done");
            } catch (Throwable t) {
                mark("factoryPatch:cmMain:failed=" + t);
                log("CM main list patch failed: " + t);
            }
        }
        if (id == SCREEN_ABOUT_CARPLAY && screen instanceof AbstractScreenWidget) {
            try {
                mark("factoryPatch:screen:2500140");
                Factory helper = new Factory(fw);
                reload();
                helper.buildSettingsScreen(screen, terminal);
                maybeRunTouchpadPoc();
                mark("factoryPatch:screen:built");
            } catch (Throwable t) {
                mark("factoryPatch:screen:failed=" + t);
                log("factory settings screen failed: " + t);
            }
        }
        return screen;
    }

    public static ConnectivityScreenFactory newFactory(IFrameworkAccess fw) {
        mark("newFactory:begin");
        try {
            framework = fw;
            reload();
            ConnectivityScreenFactory factory = new Factory(fw);
            mark("newFactory:ok");
            return factory;
        } catch (Throwable t) {
            mark("newFactory:fallback=" + t);
            log("V6 screen factory fallback: " + t);
            return new ConnectivityScreenFactory(fw);
        }
    }

    private static int indexOfModel(int modelId) {
        for (int i = 0; i < MODELS.length; i++) {
            if (MODELS[i] == modelId) return i;
        }
        return -1;
    }

    private static synchronized void reload() {
        for (int i = 0; i < VALUES.length; i++) {
            /*
             * Never index past DEFAULTS. A future model may be added before its
             * default value; that must degrade to the safe zero value instead
             * of taking down the complete Connectivity/Phone model bank.
             */
            VALUES[i] = i < DEFAULTS.length ? DEFAULTS[i] : 0;
        }
        BufferedReader in = null;
        try {
            File f = new File(CONFIG_FILE);
            if (f.exists()) {
                in = new BufferedReader(new InputStreamReader(
                    new FileInputStream(f), "UTF-8"));
                String section = "";
                String line;
                while ((line = in.readLine()) != null) {
                    int comment = line.indexOf(';');
                    if (comment >= 0) line = line.substring(0, comment);
                    comment = line.indexOf('#');
                    if (comment >= 0) line = line.substring(0, comment);
                    line = line.trim();
                    if (line.length() == 0) continue;
                    if (line.charAt(0) == '[') {
                        int close = line.indexOf(']');
                        section = close > 1
                            ? line.substring(1, close).trim().toLowerCase()
                            : "";
                        continue;
                    }
                    int eq = line.indexOf('=');
                    if (eq <= 0) continue;
                    String key = line.substring(0, eq).trim().toLowerCase();
                    String value = line.substring(eq + 1).trim();
                    parse(section, key, value);
                }
            }
        } catch (Throwable t) {
            log("read config failed: " + t);
        } finally {
            try { if (in != null) in.close(); } catch (Throwable t) {}
        }
        normalizePresetSlots();
        reloadRgiManifestValuesAsync();
        VALUES[IDX_MODE] = readMode();
        loaded = true;
        showAll();
    }

    private static boolean rgLoaded;
    private static boolean rgLoading;

    /*
     * The manifest helper is a /bin/sh process that scans the SD/car RGI packs
     * with many awk/sed calls; running it inline blocked the HMI thread for
     * 1-3 s on the first Connectivity activation. Load it once in the
     * background so the screen opens immediately with the defaults and the
     * values fill in when the helper finishes.
     */
    private static void reloadRgiManifestValuesAsync() {
        synchronized (CarPlayConfigUi.class) {
            if (rgLoaded || rgLoading) return;
            rgLoading = true;
        }
        Thread worker = new Thread(new Runnable() {
            public void run() {
                try {
                    reloadRgiManifestValues();
                    normalizePresetSlots();
                    showAll();
                } catch (Throwable t) {
                    log("RGI manifest preload failed: " + t);
                } finally {
                    synchronized (CarPlayConfigUi.class) {
                        rgLoaded = true;
                        rgLoading = false;
                    }
                }
            }
        });
        worker.setDaemon(true);
        worker.start();
    }

    private static void reloadRgiManifestValues() {
        Process process = null;
        BufferedReader reader = null;
        BufferedReader errors = null;
        try {
            process = Runtime.getRuntime().exec(new String[]{
                "/bin/sh", RGI_MENU_HELPER, "index"
            });
            reader = new BufferedReader(new InputStreamReader(
                process.getInputStream(), "UTF-8"));
            String line;
            while ((line = reader.readLine()) != null) {
                int eq = line.indexOf('=');
                if (eq <= 0) continue;
                String key = line.substring(0, eq).trim();
                String value = line.substring(eq + 1).trim();
                if ("day".equals(key)) {
                    VALUES[IDX_CUSTOM_DAY] = parsePercent(value, 20);
                } else if ("night".equals(key)) {
                    VALUES[IDX_CUSTOM_NIGHT] = parsePercent(value, 20);
                } else if ("classic_big".equals(key)) {
                    VALUES[IDX_CUSTOM_CLASSIC_BIG] = parseMenuIndex(value, 0);
                } else if ("sport_big".equals(key)) {
                    VALUES[IDX_CUSTOM_SPORT_BIG] = parseMenuIndex(value, 0);
                } else if ("classic_small".equals(key)) {
                    VALUES[IDX_CUSTOM_CLASSIC_SMALL] = parseMenuIndex(value, 0);
                } else if ("sport_small".equals(key)) {
                    VALUES[IDX_CUSTOM_SPORT_SMALL] = parseMenuIndex(value, 0);
                } else if ("classic_big_scale".equals(key)) {
                    VALUES[IDX_SCALE_CLASSIC_BIG] = parsePercent(value, 100);
                } else if ("sport_big_scale".equals(key)) {
                    VALUES[IDX_SCALE_SPORT_BIG] = parsePercent(value, 100);
                } else if ("classic_small_scale".equals(key)) {
                    VALUES[IDX_SCALE_CLASSIC_SMALL] = parsePercent(value, 80);
                } else if ("sport_small_scale".equals(key)) {
                    VALUES[IDX_SCALE_SPORT_SMALL] = parsePercent(value, 80);
                } else if ("classic_big_x".equals(key)) {
                    VALUES[IDX_RGI_X_CLASSIC_BIG] = parseCoord(value, 149);
                } else if ("classic_big_y".equals(key)) {
                    VALUES[IDX_RGI_Y_CLASSIC_BIG] = parseCoord(value, 21);
                } else if ("sport_big_x".equals(key)) {
                    VALUES[IDX_RGI_X_SPORT_BIG] = parseCoord(value, 149);
                } else if ("sport_big_y".equals(key)) {
                    VALUES[IDX_RGI_Y_SPORT_BIG] = parseCoord(value, 21);
                } else if ("classic_small_x".equals(key)) {
                    VALUES[IDX_RGI_X_CLASSIC_SMALL] = parseCoord(value, 748);
                } else if ("classic_small_y".equals(key)) {
                    VALUES[IDX_RGI_Y_CLASSIC_SMALL] = parseCoord(value, 61);
                } else if ("sport_small_x".equals(key)) {
                    VALUES[IDX_RGI_X_SPORT_SMALL] = parseCoord(value, 0);
                } else if ("sport_small_y".equals(key)) {
                    VALUES[IDX_RGI_Y_SPORT_SMALL] = parseCoord(value, 177);
                } else if ("link".equals(key)) {
                    VALUES[IDX_CUSTOM_LINK_BIG] = "1".equals(value) ? 1 : 0;
                }
            }
            errors = new BufferedReader(new InputStreamReader(
                process.getErrorStream(), "UTF-8"));
            while (errors.readLine() != null) {}
            process.waitFor();
        } catch (Throwable t) {
            log("RGI manifest menu state unavailable: " + t);
        } finally {
            try { if (reader != null) reader.close(); } catch (Throwable t) {}
            try { if (errors != null) errors.close(); } catch (Throwable t) {}
            try { if (process != null) process.destroy(); } catch (Throwable t) {}
        }
    }

    private static int parseMenuIndex(String value, int fallback) {
        try {
            int n = Integer.parseInt(value);
            return n >= 0 && n < PLACE_VALUES.length ? n : fallback;
        } catch (Throwable t) {
            return fallback;
        }
    }

    private static int parseCoord(String value, int fallback) {
        try {
            int n = Integer.parseInt(value.trim());
            if (n < 0) n = 0;
            if (n > 2000) n = 2000;
            return n;
        } catch (Throwable t) {
            return fallback;
        }
    }

    private static int parsePercent(String value, int fallback) {
        try {
            int n = Integer.parseInt(value.trim());
            return n < 0 ? 0 : (n > 100 ? 100 : n);
        } catch (Throwable t) {
            return fallback;
        }
    }

    private static int parseOpacityPercent(String value) {
        try {
            double d = Double.parseDouble(value.trim());
            if (d < 0.0) d = 0.0;
            if (d > 1.0) d = 1.0;
            return (int) (d * 100.0 + 0.5);
        } catch (Throwable t) {
            return 100;
        }
    }

    private static void parse(String section, String key, String value) {
        if ("card".equals(section) && "enable".equals(key)) {
            VALUES[IDX_CARD] = bool(value) ? 1 : 0;
        } else if ("card".equals(section) && "position".equals(key)) {
            VALUES[IDX_CARD_POS] = match(value, POSITIONS, 0);
        } else if ("screen".equals(section) && "resolution".equals(key)) {
            VALUES[IDX_RESOLUTION] = match(value, RESOLUTIONS, 0);
        } else if ("screen".equals(section) && "fps".equals(key)) {
            VALUES[IDX_FPS] = match(value, FPS_VALUES, 0);
        } else if ("screen".equals(section) && "physical_size".equals(key)) {
            VALUES[IDX_PHYSICAL] = match(value, PHYSICAL_SIZES, 0);
        } else if ("rgi".equals(section) && "enable".equals(key)) {
            VALUES[IDX_RGI] = bool(value) ? 1 : 0;
        } else if ("rgi".equals(section) && "opacity".equals(key)) {
            VALUES[IDX_OPACITY] = parseOpacityPercent(value);
        } else if ("rgi".equals(section) && "black_frame".equals(key)) {
            VALUES[IDX_BLACK_FRAME] = bool(value) ? 1 : 0;
        } else if ("rgi".equals(section) && "custom_pack".equals(key)) {
            VALUES[IDX_CUSTOM_PACK] = match(value, CUSTOM_PACK_VALUES, 0);
        } else if ("rgi".equals(section) && "pack".equals(key)) {
            VALUES[IDX_RGI_STYLE] = match(value, RGI_STYLE_VALUES, 0);
        } else if ("siri".equals(section) && "short_press".equals(key)) {
            VALUES[IDX_SIRI] = bool(value) ? 1 : 0;
        } else if ("startup_logo".equals(section) && "enabled".equals(key)) {
            VALUES[IDX_BOOT_SCREEN] = bool(value) ? 1 : 0;
        } else if ("startup_logo".equals(section) && "animation".equals(key)) {
            VALUES[IDX_BOOT_ANIMATION] = match(value, BOOT_ANIMATION_VALUES, 0);
        } else if ("startup_voice".equals(section) && "mode".equals(key)) {
            VALUES[IDX_BOOT_VOICE] = match(value, STARTUP_VOICE_VALUES, 0);
        }
    }

    private static boolean bool(String value) {
        return "1".equals(value) || "true".equalsIgnoreCase(value)
            || "on".equalsIgnoreCase(value) || "yes".equalsIgnoreCase(value);
    }

    private static int match(String value, String[] values, int fallback) {
        for (int i = 0; i < values.length; i++) {
            if (values[i].equalsIgnoreCase(value)) return i;
        }
        return fallback;
    }

    private static int readMode() {
        String selected = readOneLine(MODE_SELECTED);
        if ("mirror".equalsIgnoreCase(selected)) return 1;
        if ("alt".equalsIgnoreCase(selected)) return 0;
        return new File(MODE_MIRROR_MARKER).exists() ? 1 : 0;
    }

    private static String readOneLine(String path) {
        BufferedReader in = null;
        try {
            in = new BufferedReader(new InputStreamReader(
                new FileInputStream(path), "UTF-8"));
            String line = in.readLine();
            return line == null ? "" : line.trim();
        } catch (Throwable t) {
            return "";
        } finally {
            try { if (in != null) in.close(); } catch (Throwable t) {}
        }
    }

    private static synchronized void applyValue(int index, int value) {
        int before = VALUES[index];
        if (before == value) {
            mark("apply:same:" + index + "=" + value);
            return;
        }
        VALUES[index] = value;
        boolean ok;
        int statusText = TEXT_BASE + 47;
        if (index == IDX_MODE) {
            ok = run(new String[]{
                "/bin/sh", MODE_HELPER, "apply", value == 1 ? "mirror" : "alt"
            });
        } else if (index == IDX_BOOT_VOICE) {
            String[] pair = setting(index, value);
            ok = run(new String[]{
                "/bin/sh", CFG_HELPER, "cycle", pair[0], pair[1], pair[2]
            });
            if (ok && VALUES[IDX_MODE] == 0) {
                if (run(new String[]{
                    "/bin/sh", STARTUP_VOICE_HELPER, "apply"
                })) {
                    statusText = TEXT_BASE + 45;
                } else {
                    statusText = TEXT_BASE + 48;
                    log("startup voice saved but payload apply failed");
                }
            }
        } else if (isBootSetting(index)) {
            String[] pair = setting(index, value);
            ok = run(new String[]{
                "/bin/sh", CFG_HELPER, "cycle", pair[0], pair[1], pair[2]
            });
            if (ok && !run(new String[]{"/bin/sh", BOOT_HELPER, "apply"})) {
                statusText = TEXT_BASE + 48;
                log("saved startup-logo setting index=" + index
                    + " but binary selection failed");
            } else if (ok && VALUES[IDX_MODE] == 0) {
                if (run(new String[]{"/bin/sh", APPLY_HELPER})) {
                    statusText = TEXT_BASE + 45;
                } else {
                    statusText = TEXT_BASE + 48;
                    log("startup-logo setting saved but runtime restart failed");
                }
            }
        } else if (isManifestSetting(index)) {
            ok = run(manifestCommand(index, value));
            if (ok && VALUES[IDX_MODE] == 0) {
                if (run(new String[]{
                    "/bin/sh", APPLY_HELPER, String.valueOf(index)
                })) {
                    statusText = TEXT_BASE + 45;
                } else {
                    statusText = TEXT_BASE + 48;
                    log("manifest setting saved but RGI reload failed");
                }
            }
        } else {
            String[] pair = setting(index, value);
            ok = run(new String[]{
                "/bin/sh", CFG_HELPER, "cycle", pair[0], pair[1], pair[2]
            });
            if (ok && index != IDX_SIRI) {
                if (VALUES[IDX_MODE] == 1) {
                    statusText = TEXT_BASE + 49;
                } else if (run(new String[]{
                    "/bin/sh", APPLY_HELPER, String.valueOf(index)
                })) {
                    statusText = isCarPlayReconnectSetting(index)
                        ? TEXT_BASE + 46 : TEXT_BASE + 45;
                } else {
                    statusText = TEXT_BASE + 48;
                    log("saved setting index=" + index
                        + " but runtime hot apply failed");
                }
            }
        }
        if (!ok) {
            log("failed to save setting index=" + index + " value=" + value);
            mark("apply:" + index + "=" + value + " ok=0");
            VALUES[index] = before;
            reload();
            return;
        }
        mark("apply:" + index + "=" + value + " ok=1");
        setStatus(statusText);
        log("saved setting index=" + index + " value=" + value
            + " status=" + (statusText - TEXT_BASE));
        showAll();
    }

    private static boolean isCarPlayReconnectSetting(int index) {
        return index == IDX_RESOLUTION || index == IDX_FPS
            || index == IDX_PHYSICAL;
    }

    private static boolean isManifestSetting(int index) {
        if (index >= IDX_CUSTOM_DAY && index <= IDX_CUSTOM_LINK_BIG) return true;
        if (index >= IDX_SCALE_CLASSIC_BIG && index <= IDX_SCALE_SPORT_SMALL)
            return true;
        return isRgiPosIndex(index);
    }

    private static boolean isBootSetting(int index) {
        return index == IDX_BOOT_SCREEN || index == IDX_BOOT_ANIMATION;
    }

    private static String[] manifestCommand(int index, int value) {
        if (index >= IDX_SCALE_CLASSIC_BIG && index <= IDX_SCALE_SPORT_SMALL) {
            return new String[]{
                "/bin/sh", RGI_MENU_HELPER, "set-scale",
                scaleLayout(index), scaleArg(presetValue(index, value))
            };
        }
        if (isRgiPosIndex(index)) {
            int base = rgiPosBase(index);
            int x = presetValue(base, VALUES[base]);
            int y = presetValue(base + 1, VALUES[base + 1]);
            if (index == base) x = presetValue(index, value);
            else y = presetValue(index, value);
            return new String[]{
                "/bin/sh", RGI_MENU_HELPER, "set-pos",
                rgiPosLayout(index), String.valueOf(x), String.valueOf(y)
            };
        }
        value = presetValue(index, value);
        if (index == IDX_CUSTOM_DAY || index == IDX_CUSTOM_NIGHT) {
            return new String[]{
                "/bin/sh", RGI_MENU_HELPER, "set-alpha",
                index == IDX_CUSTOM_DAY ? "day" : "night",
                String.valueOf(value)
            };
        }
        if (index == IDX_CUSTOM_LINK_BIG) {
            return new String[]{
                "/bin/sh", RGI_MENU_HELPER, "set-link",
                value == 1 ? "on" : "off"
            };
        }
        String layout = "classic_big";
        if (index == IDX_CUSTOM_SPORT_BIG) layout = "sport_big";
        else if (index == IDX_CUSTOM_CLASSIC_SMALL) layout = "classic_small";
        else if (index == IDX_CUSTOM_SPORT_SMALL) layout = "sport_small";
        return new String[]{
            "/bin/sh", RGI_MENU_HELPER, "set-layout",
            layout, PLACE_VALUES[value]
        };
    }

    private static void setStatus(int textId) {
        MenuItemController item = statusItem;
        if (item == null) return;
        try { item.setLabelId(textId); } catch (Throwable t) {}
    }

    private static void applyRotarySoon(final int index, final int value) {
        synchronized (ROTARY_QUEUE_LOCK) {
            ROTARY_PENDING[index] = value;
            if (ROTARY_QUEUED[index]) return;
            ROTARY_QUEUED[index] = true;
        }
        Thread worker = new Thread(new Runnable() {
            public void run() {
                try {
                    while (true) {
                        try { Thread.sleep(900); } catch (Throwable t) {}
                        int pending;
                        synchronized (ROTARY_QUEUE_LOCK) {
                            pending = ROTARY_PENDING[index];
                        }
                        applyRotary(index, pending);
                        synchronized (ROTARY_QUEUE_LOCK) {
                            if (ROTARY_PENDING[index] == pending) {
                                ROTARY_QUEUED[index] = false;
                                return;
                            }
                        }
                    }
                } catch (Throwable t) {
                    synchronized (ROTARY_QUEUE_LOCK) {
                        ROTARY_QUEUED[index] = false;
                    }
                    log("rotary apply failed: " + t);
                }
            }
        });
        worker.setDaemon(true);
        worker.start();
    }

    private static void applyRotary(int index, int value) {
        synchronized (ROTARY_APPLY_LOCK) {
            boolean ok = run(rangeCommand(index, value));
            int status = TEXT_BASE + 45;
            if (!ok) {
                status = TEXT_BASE + 48;
            } else if (VALUES[IDX_MODE] == 1) {
                status = TEXT_BASE + 49;
            } else {
                int applyIndex = isScaleIndex(index)
                    ? scaleApplyIndex(index)
                    : (isRgiPosIndex(index) ? rgiPosCustomIndex(index) : index);
                if (!run(new String[]{"/bin/sh", APPLY_HELPER,
                        String.valueOf(applyIndex)})) {
                    status = TEXT_BASE + 48;
                }
            }
            VALUES[index] = value;
            setStatus(status);
            mark("rotary:apply index=" + index + " value=" + value
                + " status=" + (status - TEXT_BASE));
            log("rotary setting index=" + index + " value=" + value
                + " status=" + (status - TEXT_BASE));
        }
    }

    private static String[] rangeCommand(int index, int value) {
        if (isRgiPosIndex(index)) {
            int base = rgiPosBase(index);
            int x = VALUES[base];
            int y = VALUES[base + 1];
            if (index == base) x = value; else y = value;
            return new String[]{"/bin/sh", RGI_MENU_HELPER, "set-pos",
                rgiPosLayout(index), String.valueOf(x), String.valueOf(y)};
        }
        if (index == IDX_CUSTOM_DAY || index == IDX_CUSTOM_NIGHT) {
            return new String[]{"/bin/sh", RGI_MENU_HELPER, "set-alpha",
                index == IDX_CUSTOM_DAY ? "day" : "night",
                String.valueOf(value)};
        }
        if (index == IDX_OPACITY) {
            return new String[]{"/bin/sh", CFG_HELPER, "cycle",
                "rgi", "opacity", scaleArg(value)};
        }
        return new String[]{"/bin/sh", RGI_MENU_HELPER, "set-scale",
            scaleLayout(index), scaleArg(value)};
    }

    private static String[] setting(int index, int value) {
        if (index == IDX_CARD) {
            return new String[]{"card", "enable", value != 0 ? "true" : "false"};
        }
        if (index == IDX_CARD_POS) {
            return new String[]{"card", "position", POSITIONS[value]};
        }
        if (index == IDX_RESOLUTION) {
            return new String[]{"screen", "resolution", RESOLUTIONS[value]};
        }
        if (index == IDX_FPS) {
            return new String[]{"screen", "fps", FPS_VALUES[value]};
        }
        if (index == IDX_PHYSICAL) {
            return new String[]{"screen", "physical_size", PHYSICAL_SIZES[value]};
        }
        if (index == IDX_RGI) {
            return new String[]{"rgi", "enable", value != 0 ? "true" : "false"};
        }
        if (index == IDX_OPACITY) {
            return new String[]{"rgi", "opacity",
                scaleArg(presetValue(index, value))};
        }
        if (index == IDX_BLACK_FRAME) {
            return new String[]{"rgi", "black_frame", value != 0 ? "1" : "0"};
        }
        if (index == IDX_CUSTOM_PACK) {
            return new String[]{"rgi", "custom_pack",
                CUSTOM_PACK_VALUES[value]};
        }
        if (index == IDX_RGI_STYLE) {
            return new String[]{"rgi", "pack", RGI_STYLE_VALUES[value]};
        }
        if (index == IDX_BOOT_SCREEN) {
            return new String[]{"startup_logo", "enabled",
                BOOT_ENABLED_VALUES[value]};
        }
        if (index == IDX_BOOT_ANIMATION) {
            return new String[]{"startup_logo", "animation",
                BOOT_ANIMATION_VALUES[value]};
        }
        if (index == IDX_BOOT_VOICE) {
            return new String[]{"startup_voice", "mode",
                STARTUP_VOICE_VALUES[value]};
        }
        return new String[]{"siri", "short_press", value != 0 ? "true" : "false"};
    }

    private static boolean run(String[] command) {
        Process process = null;
        try {
            process = Runtime.getRuntime().exec(command);
            int rc = process.waitFor();
            return rc == 0;
        } catch (Throwable t) {
            log("command failed: " + t);
            return false;
        } finally {
            try { if (process != null) process.destroy(); } catch (Throwable t) {}
        }
    }

    private static void log(String message) {
        try {
            Log.w(TAG, message);
        } catch (Throwable t) {
            System.err.println("CarPlayV6Cfg: " + message);
        }
    }

    private static synchronized void showAll() {
        for (int i = 0; i < MODELS.length; i++) {
            ChoiceModel choice = choiceModels[i];
            if (choice != null) {
                try { choice.setValue(VALUES[i]); } catch (Throwable t) {}
            }
            RangeModel range = rangeModels[i];
            if (range != null) {
                try {
                    if (range.getValue() != VALUES[i]) range.setValue(VALUES[i]);
                } catch (Throwable t) {}
            }
        }
    }

    private static boolean isRangeIndex(int index) {
        // Every former range row is a preset choice row now (see presetFor), so
        // no RangeModel is created on this screen.
        return false;
    }

    private static int rangeMin(int index) {
        if (isRgiPosIndex(index)) return 0;
        return isScaleIndex(index) ? 20 : 0;
    }

    private static int rangeMax(int index) {
        if (isRgiPosIndex(index)) return (index % 2 == 0) ? 1200 : 360;
        return isScaleIndex(index) ? 200 : 100;
    }

    private static int rangeStep(int index) {
        if (isRgiPosIndex(index)) return (index % 2 == 0) ? 10 : 5;
        return 5;
    }

    private static boolean isScaleIndex(int index) {
        return index >= IDX_SCALE_CLASSIC_BIG && index <= IDX_SCALE_SPORT_SMALL;
    }

    private static String scaleLayout(int index) {
        if (index == IDX_SCALE_SPORT_BIG) return "sport_big";
        if (index == IDX_SCALE_CLASSIC_SMALL) return "classic_small";
        if (index == IDX_SCALE_SPORT_SMALL) return "sport_small";
        return "classic_big";
    }

    private static int scaleApplyIndex(int index) {
        if (index == IDX_SCALE_SPORT_BIG) return IDX_CUSTOM_SPORT_BIG;
        if (index == IDX_SCALE_CLASSIC_SMALL) return IDX_CUSTOM_CLASSIC_SMALL;
        if (index == IDX_SCALE_SPORT_SMALL) return IDX_CUSTOM_SPORT_SMALL;
        return IDX_CUSTOM_CLASSIC_BIG;
    }

    private static String scaleArg(int value) {
        int whole = value / 100;
        int frac = value % 100;
        return whole + "." + (frac < 10 ? "0" + frac : String.valueOf(frac));
    }

    private static boolean isRgiPosIndex(int index) {
        return index >= IDX_RGI_X_CLASSIC_BIG && index <= IDX_RGI_Y_SPORT_SMALL;
    }

    private static int rgiPosBase(int index) {
        return IDX_RGI_X_CLASSIC_BIG + ((index - IDX_RGI_X_CLASSIC_BIG) / 2) * 2;
    }

    private static String rgiPosLayout(int index) {
        int base = rgiPosBase(index);
        if (base == IDX_RGI_X_SPORT_BIG) return "sport_big";
        if (base == IDX_RGI_X_CLASSIC_SMALL) return "classic_small";
        if (base == IDX_RGI_X_SPORT_SMALL) return "sport_small";
        return "classic_big";
    }

    private static int rgiPosCustomIndex(int index) {
        int base = rgiPosBase(index);
        if (base == IDX_RGI_X_SPORT_BIG) return IDX_CUSTOM_SPORT_BIG;
        if (base == IDX_RGI_X_CLASSIC_SMALL) return IDX_CUSTOM_CLASSIC_SMALL;
        if (base == IDX_RGI_X_SPORT_SMALL) return IDX_CUSTOM_SPORT_SMALL;
        return IDX_CUSTOM_CLASSIC_BIG;
    }

    private static void attachRangeListener(final int index, final RangeModel model) {
        final int min = rangeMin(index);
        final int max = rangeMax(index);
        model.setRangeListener(new RangeListener() {
            public void increment(int id, int steps, int terminal) {
                step(index, model, model.getValue() + steps, min, max);
            }

            public void decrement(int id, int steps, int terminal) {
                step(index, model, model.getValue() - steps, min, max);
            }

            public void keyPressed(int id, int a, int b) {}
            public void keyReleased(int id, int a, int b) {}
            public void keyTyped(int id, int a, int b) {}
            public void keyLongTyped(int id, int a, int b) {}
        });
    }

    private static void step(int index, RangeModel model, int value,
                             int min, int max) {
        if (value < min) value = min;
        if (value > max) value = max;
        if (value == model.getValue()) return;
        model.setValue(value);
        VALUES[index] = value;
        mark("range:index=" + index + " value=" + value);
        applyRotarySoon(index, value);
    }

    private static HMIModel createModelFor(final int index) {
        if (isRangeIndex(index)) {
            RangeModel model = new RangeModel(MODELS[index]);
            int min = rangeMin(index);
            int max = rangeMax(index);
            model.setLimits(min, max, rangeStep(index), min);
            int initial = VALUES[index];
            if (initial < min) initial = min;
            if (initial > max) initial = max;
            model.setValue(initial);
            attachRangeListener(index, model);
            rangeModels[index] = model;
            mark("rangeModel:init index=" + index + " value=" + initial);
            return model;
        }
        final ChoiceModel model = new ChoiceModel(MODELS[index]);
        model.setChoiceListener(new DefaultChoiceListener() {
            public void itemSelected(int id, int value, int unused, int terminal) {
                try {
                    model.setValue(value);
                    applyValue(index, value);
                } catch (Throwable t) {
                    log("selection failed: " + t);
                }
            }
        });
        model.setValue(VALUES[index]);
        choiceModels[index] = model;
        return model;
    }

    private static void maybeRunTouchpadPoc() {
        /*
         * PoC: inject one touchpad swipe into the stock virtual-button model
         * that the CarPlay terminal mode listens on (3200037/3200038). This
         * verifies whether the terminal-mode touch path accepts synthetic
         * touchpad events; it does not change the MMI input routing.
         */
        try {
            for (int modelId = 3200037; modelId <= 3200038; modelId++) {
                HMIModel model = framework == null ? null
                    : framework.getHMIService().getModel(modelId);
                if (!(model instanceof VirtualButtonModel)) {
                    mark("poc:notModel " + modelId);
                    continue;
                }
                VirtualButtonModel vb = (VirtualButtonModel) model;
                int y = 270;
                vb.touchPadPressed(1200, y, 0);
                vb.touchPadPositionMoved(1200, y, 800, y, 0);
                vb.touchPadPositionMoved(1200, y, 200, y, 0);
                vb.touchPadReleased(200, y, 0);
                mark("poc:swipe " + modelId);
            }
        } catch (Throwable t) {
            mark("poc:failed=" + t);
        }
    }

    private static int[] createComboBitmaps() {
        int[] b = new int[44];
        for (int i = 0; i < 42; i++) b[i] = 127;
        b[42] = 129;
        b[43] = 332;
        return b;
    }

    static final class CarplayListDataAccess implements IListWidgetDataAccess {
        private final IListWidgetDataAccess delegate;
        private final IFrameworkAccess framework;
        private final int terminal;
        private final EvoListRow carplayRow;

        CarplayListDataAccess(IListWidgetDataAccess delegate,
                              IFrameworkAccess framework, int terminal) {
            this.delegate = delegate;
            this.framework = framework;
            this.terminal = terminal;
            this.carplayRow = new EvoListRow(CARPLAY_LIST_ROW_ID, 5);
            this.carplayRow.setInteger(0, 0);
            this.carplayRow.setInteger(1, 1);
            this.carplayRow.setText(2, "CarPlay 设置");
            this.carplayRow.setInteger(4, 0);
        }

        private int extraIndex() {
            return delegate.getLength();
        }

        public void setModel(HMIModelGUI model) { delegate.setModel(model); }
        public void setListWidgetIndex(int index) { delegate.setListWidgetIndex(index); }
        public void setListWidgetVisible(boolean visible) { delegate.setListWidgetVisible(visible); }
        public void connect(InitializationContext context) { delegate.connect(context); }
        public void disconnect() { delegate.disconnect(); }
        public int getLength() { return delegate.getLength() + 1; }

        public Object getRow(int index) {
            if (index == extraIndex()) return carplayRow;
            return delegate.getRow(index);
        }

        public Object getCell(Object row, int column) {
            if (row == carplayRow) return carplayRow.getCell(column);
            return delegate.getCell(row, column);
        }

        public long getRowId(Object row) {
            if (row == carplayRow) return CARPLAY_LIST_ROW_ID;
            return delegate.getRowId(row);
        }

        public int getItemIndexForUniqueID(long id) {
            if (id == CARPLAY_LIST_ROW_ID) return extraIndex();
            return delegate.getItemIndexForUniqueID(id);
        }

        public Long getUniqueIDForItemIndex(int index) {
            if (index == extraIndex()) return new Long(CARPLAY_LIST_ROW_ID);
            return delegate.getUniqueIDForItemIndex(index);
        }

        public int getSelectedIndex() { return delegate.getSelectedIndex(); }

        public void itemSelected(long id, int index) {
            if (id == CARPLAY_LIST_ROW_ID) {
                fire();
                return;
            }
            delegate.itemSelected(id, index);
        }

        public void itemReleased(long id, int index) {
            if (id == CARPLAY_LIST_ROW_ID) return;
            delegate.itemReleased(id, index);
        }

        public void viewportChanged(MenuViewport viewport) { delegate.viewportChanged(viewport); }
        public void rendered(MenuItemIndex first, MenuItemIndex last) { delegate.rendered(first, last); }
        public void processModelUpdateEvent(ModelUpdateEvent event) {
            delegate.processModelUpdateEvent(event);
        }

        private void fire() {
            try {
                if (framework != null) {
                    framework.getHMIService().fireSMEvent(terminal, EVENT_ABOUT_CARPLAY);
                    mark("cmMain:fire");
                }
            } catch (Throwable t) {
                mark("cmMain:fireFailed=" + t);
            }
        }
    }

    static final class CarplayListFactory implements ListItemFactory {
        private final ListItemFactory delegate;
        private final IListWidgetDataAccess access;
        private final int terminal;

        CarplayListFactory(ListItemFactory delegate, IListWidgetDataAccess access,
                           int terminal) {
            this.delegate = delegate;
            this.access = access;
            this.terminal = terminal;
        }

        public AbstractWidgetController createListItem(int index, ListCell[] cells) {
            try {
                Object row = access.getRow(index);
                if (row != null && access.getRowId(row) == CARPLAY_LIST_ROW_ID) {
                    return carplayListRow(terminal);
                }
            } catch (Throwable t) {
                mark("cmMain:factoryRowFailed=" + t);
            }
            return delegate.createListItem(index, cells);
        }

        public AbstractWidgetController createListItemNoData() {
            return delegate.createListItemNoData();
        }
    }

    private static MenuItemController carplayListRow(int terminal) {
        MenuItemController item = new MenuItemController();
        CompositeRendererHigh renderer = new CompositeRendererHigh(item);
        item.setRenderer(renderer);
        item.setBitmaps(SUBMENU_BITMAPS);
        renderer.setFonts(FontFactory.getFonts(3, terminal, framework));
        item.setEvent(EVENT_ABOUT_CARPLAY);
        item.setLabelId(TEXT_BASE);
        item.setGlassplateInsetsBottom(6);
        item.setGlassplateInsetsTop(7);
        item.setInternalID(INTERNAL_ID_OPT_CARPLAY);
        item.setType(MenuItemController.TYPE_SUBMENU);
        item.setKeyHandler(3);
        item.setWidgetID(1);
        return item;
    }

    private static ListController findListController(AbstractWidgetController widget) {
        if (widget == null) return null;
        if (widget instanceof ListController
                && ((ListController) widget).getModelID() == CM_LIST_MODEL_ID) {
            return (ListController) widget;
        }
        for (int i = 0; i < widget.getChildrenSize(); i++) {
            AbstractWidget child = widget.getChild(i);
            if (child instanceof AbstractWidgetController) {
                ListController found =
                    findListController((AbstractWidgetController) child);
                if (found != null) return found;
            }
        }
        return null;
    }

    private static void patchMainList(AbstractScreenWidget screen, int terminal) {
        Object main = screen.getMainArea();
        ListController list = null;
        if (main instanceof AbstractWidgetController) {
            list = findListController((AbstractWidgetController) main);
        }
        if (list == null) {
            for (int i = 0; i < screen.getChildrenSize(); i++) {
                AbstractWidget child = screen.getChild(i);
                if (child instanceof AbstractWidgetController) {
                    list = findListController((AbstractWidgetController) child);
                    if (list != null) break;
                }
            }
        }
        if (list == null) {
            mark("cmMain:listNotFound");
            return;
        }
        IListWidgetDataAccess access = null;
        try {
            access = list.getDataAccess();
        } catch (Throwable t) {
            mark("cmMain:dataAccessFailed=" + t);
        }
        if (access == null) {
            mark("cmMain:noDataAccess");
            return;
        }
        if (!(access instanceof CarplayListDataAccess)) {
            access = new CarplayListDataAccess(access, framework, terminal);
            list.setDataAccess(access);
            mark("cmMain:dataAccessWrapped");
        }
        try {
            ListItemFactory factory = list.getItemFactory();
            if (factory != null && !(factory instanceof CarplayListFactory)) {
                list.setItemFactory(new CarplayListFactory(factory, access, terminal));
                mark("cmMain:factoryWrapped");
            }
        } catch (Throwable t) {
            mark("cmMain:factoryFailed=" + t);
        }
    }

    static final class Bank extends ConnectivityModelBank {
        Bank() {
            int need = MODEL_BASE % 100000 + MODEL_COUNT;
            if (this.models.length < need) {
                HMIModel[] grown = new HMIModel[need];
                System.arraycopy(this.models, 0, grown, 0, this.models.length);
                this.models = grown;
            }
            int origLen = this.modelIDs.length;
            int[] ids = new int[origLen + MODELS.length];
            System.arraycopy(this.modelIDs, 0, ids, 0, origLen);
            for (int i = 0; i < MODELS.length; i++) {
                ids[origLen + i] = MODELS[i];
            }
            this.modelIDs = ids;
        }

        /*
         * AbstractModelBank caches the stock model count in a private final
         * field.  Growing models[] for the V6 controls does not grow that field,
         * so the inherited getAllModelIds() allocates a too-small result array
         * and throws ArrayIndexOutOfBoundsException once a custom model is
         * instantiated.  Enumerate the live model array instead.
         */
        public int[] getAllModelIds() {
            int count = 0;
            for (int i = 0; i < this.models.length; i++) {
                if (this.models[i] != null) count++;
            }
            int[] ids = new int[count];
            int out = 0;
            for (int i = 0; i < this.models.length; i++) {
                HMIModel model = this.models[i];
                if (model == null) continue;
                if (model instanceof de.audi.atip.hmi.model.TerminalModelContainer) {
                    ids[out++] =
                        ((de.audi.atip.hmi.model.TerminalModelContainer) model)
                            .getModelID();
                } else {
                    ids[out++] = model.getID();
                }
            }
            return ids;
        }

        protected synchronized void createModel(int i) {
            for (int k = 0; k < MODELS.length; k++) {
                if (i == MODELS[k] % 100000) {
                    if (this.models[i] == null) {
                        this.models[i] = createModelFor(k);
                    }
                    return;
                }
            }
            super.createModel(i);
        }
    }

    static final class Factory extends ConnectivityScreenFactory {
        Factory(IFrameworkAccess fw) { super(fw); }

        public IDrawerController[] getOptionDrawers(int terminal) {
            mark("getOptionDrawers:begin");
            IDrawerController[] drawers = super.getOptionDrawers(terminal);
            mark("getOptionDrawers:count=" + (drawers == null ? -1 : drawers.length));
            if (drawers != null) {
                for (int i = 0; i < drawers.length; i++) {
                    if (drawers[i] instanceof DrawerController
                            && ((DrawerController) drawers[i]).getID() == DRAWER_CM_OPT) {
                        try {
                            patchOptionDrawer((DrawerController) drawers[i], terminal);
                            mark("optionDrawer:patched");
                        } catch (Throwable t) {
                            mark("optionDrawer:failed=" + t);
                            log("option drawer patch failed: " + t);
                        }
                    }
                }
            }
            return drawers;
        }

        public IDrawerController[] getSelectionDrawers(int terminal) {
            mark("getSelectionDrawers:begin");
            IDrawerController[] drawers = super.getSelectionDrawers(terminal);
            mark("getSelectionDrawers:count="
                + (drawers == null ? -1 : drawers.length));
            if (drawers != null) {
                boolean added = false;
                for (int i = 0; i < drawers.length && !added; i++) {
                    if (!(drawers[i] instanceof DrawerController)) continue;
                    try {
                        added = patchSelectionDrawer(
                            (DrawerController) drawers[i], terminal);
                        mark("selectionDrawer:patched=" + added);
                    } catch (Throwable t) {
                        mark("selectionDrawer:failed=" + t);
                        log("selection drawer patch failed: " + t);
                    }
                }
            }
            return drawers;
        }

        protected Screen createScreen(int id, int terminal) {
            Screen screen = super.createScreen(id, terminal);
            if (id == SCREEN_ABOUT_CARPLAY) {
                try {
                    mark("createScreen:2500140");
                    reload();
                    buildSettingsScreen(screen, terminal);
                    mark("settingsScreen:built");
                } catch (Throwable t) {
                    mark("settingsScreen:failed=" + t);
                    log("settings screen build failed: " + t);
                }
            }
            return screen;
        }

        public String getText(int id) {
            String text = super.getText(id);
            if ((text == null || text.length() == 0)
                    && id >= TEXT_BASE && id <= TEXT_END) {
                return FALLBACK_TEXTS[id - TEXT_BASE];
            }
            if ((text == null || text.length() == 0)
                    && id >= TEXT2_BASE
                    && id < TEXT2_BASE + FALLBACK2_TEXTS.length) {
                return FALLBACK2_TEXTS[id - TEXT2_BASE];
            }
            if ((text == null || text.length() == 0)
                    && id >= TEXT3_BASE
                    && id < TEXT3_BASE + FALLBACK3_TEXTS.length) {
                return FALLBACK3_TEXTS[id - TEXT3_BASE];
            }
            return text;
        }

        public int getTextStatus(int id) {
            int status = super.getTextStatus(id);
            if (status == 0 && id >= TEXT_BASE && id <= TEXT_END) return 8;
            if (status == 0 && id >= TEXT2_BASE
                    && id < TEXT2_BASE + FALLBACK2_TEXTS.length) return 8;
            if (status == 0 && id >= TEXT3_BASE
                    && id < TEXT3_BASE + FALLBACK3_TEXTS.length) return 8;
            return status;
        }

        private boolean patchSelectionDrawer(DrawerController drawer, int terminal) {
            Object main = drawer.getDrawerMain();
            if (!(main instanceof AbstractWidgetController)) return false;
            AbstractWidgetController mainCtrl = (AbstractWidgetController) main;
            if (mainCtrl.getChildrenSize() == 0) return false;
            AbstractWidget first = mainCtrl.getChild(0);
            if (!(first instanceof MenuController)) return false;
            MenuController menu = (MenuController) first;

            MenuItemController reference = null;
            List children = menu.getChildren();
            for (int i = 0; i < children.size(); i++) {
                Object child = children.get(i);
                if (!(child instanceof MenuItemController)) continue;
                MenuItemController item = (MenuItemController) child;
                if (item.getEvent() == EVENT_ABOUT_CARPLAY) return false;
                if (reference == null) reference = item;
            }

            MenuItemController item = new MenuItemController();
            CompositeRendererHigh renderer = new CompositeRendererHigh(item);
            item.setRenderer(renderer);
            item.setBitmaps(reference != null && reference.getBitmapIndices() != null
                ? reference.getBitmapIndices() : SUBMENU_BITMAPS);
            renderer.setFonts(reference != null
                && reference.getRenderer() instanceof AbstractRendererHigh
                && ((AbstractRendererHigh) reference.getRenderer()).getFonts() != null
                ? ((AbstractRendererHigh) reference.getRenderer()).getFonts()
                : FontFactory.getFonts(0, terminal, getFramework()));
            item.setEvent(EVENT_ABOUT_CARPLAY);
            item.setLabelId(TEXT_BASE);
            item.setGlassplateInsetsBottom(6);
            item.setGlassplateInsetsTop(7);
            item.setInternalID(INTERNAL_ID_OPT_CARPLAY);
            item.setType(MenuItemController.TYPE_SUBMENU);
            item.setWidgetID(1);
            menu.addWithPosition(item, 0);

            PropertyObject[] props = drawer.getPropertyObjects();
            if (props != null) {
                PropertyObject referenceProp = null;
                for (int i = 0; i < props.length; i++) {
                    if (reference != null && props[i] != null
                            && props[i].getWidget() == reference) {
                        referenceProp = props[i];
                        break;
                    }
                }
                PropertyObject[] grown = new PropertyObject[props.length + 1];
                System.arraycopy(props, 0, grown, 0, props.length);
                grown[props.length] = new PropertyObject(
                    item, 1, -2, -2,
                    referenceProp != null ? referenceProp.getCategories()
                        : new int[]{IDrawerContextConnectivity.CONTEXT_CONNECTIVITY_CONNECTIVITY},
                    referenceProp != null ? referenceProp.getContextIDs() : null,
                    null, null, null);
                drawer.setPropertyObjects(grown);
            }
            return true;
        }

        private void patchOptionDrawer(DrawerController drawer, int terminal) {
            Object main = drawer.getDrawerMain();
            if (!(main instanceof AbstractWidgetController)) return;
            AbstractWidgetController mainCtrl = (AbstractWidgetController) main;
            if (mainCtrl.getChildrenSize() == 0) return;
            AbstractWidget first = mainCtrl.getChild(0);
            if (!(first instanceof MenuController)) return;
            MenuController optionMenu = (MenuController) first;

            MenuItemController oldCarPlay = null;
            MenuItemController reference = null;
            List children = optionMenu.getChildren();
            for (int i = 0; i < children.size(); i++) {
                Object child = children.get(i);
                if (child instanceof MenuItemController) {
                    MenuItemController item = (MenuItemController) child;
                    if (item.getEvent() == EVENT_ABOUT_CARPLAY) oldCarPlay = item;
                    else if (item.getEvent() == EVENT_WLAN_SETTINGS) reference = item;
                }
            }

            MenuItemController item = new MenuItemController();
            CompositeRendererHigh renderer = new CompositeRendererHigh(item);
            item.setRenderer(renderer);
            item.setBitmaps(reference != null && reference.getBitmapIndices() != null
                ? reference.getBitmapIndices() : SUBMENU_BITMAPS);
            renderer.setFonts(reference != null
                && reference.getRenderer() instanceof AbstractRendererHigh
                && ((AbstractRendererHigh) reference.getRenderer()).getFonts() != null
                ? ((AbstractRendererHigh) reference.getRenderer()).getFonts()
                : FontFactory.getFonts(0, terminal, getFramework()));
            item.setEvent(EVENT_ABOUT_CARPLAY);
            item.setLabelId(TEXT_BASE);
            item.setGlassplateInsetsBottom(6);
            item.setGlassplateInsetsTop(7);
            item.setInternalID(INTERNAL_ID_OPT_CARPLAY);
            item.setType(MenuItemController.TYPE_SUBMENU);
            item.setWidgetID(1);

            if (reference != null) {
                int index = optionMenu.getChildren().indexOf(reference);
                optionMenu.addWithPosition(item, index + 1);
            } else {
                optionMenu.add(item);
            }
            if (oldCarPlay != null) optionMenu.remove(oldCarPlay);

            PropertyObject[] props = drawer.getPropertyObjects();
            if (props != null) {
                PropertyObject replacement = new PropertyObject(
                    item, 1, -2, -2,
                    new int[]{IDrawerContextConnectivity.CONTEXT_CONNECTIVITY_CONNECTIVITY},
                    null, null, null, null);
                boolean replaced = false;
                PropertyObject[] updated = new PropertyObject[props.length];
                for (int i = 0; i < props.length; i++) {
                    if (oldCarPlay != null && props[i] != null
                            && props[i].getWidget() == oldCarPlay) {
                        updated[i] = replacement;
                        replaced = true;
                    } else {
                        updated[i] = props[i];
                    }
                }
                if (!replaced) {
                    PropertyObject[] grown = new PropertyObject[props.length + 1];
                    System.arraycopy(updated, 0, grown, 0, updated.length);
                    grown[grown.length - 1] = replacement;
                    updated = grown;
                }
                drawer.setPropertyObjects(updated);
            }
        }

        private MenuItemController checkbox(int terminal, int index, int label,
                                            int hint, int internalId) {
            MenuItemController item = new MenuItemController();
            CompositeRendererHigh renderer = new CompositeRendererHigh(item);
            item.setRenderer(renderer);
            renderer.setFonts(FontFactory.getFonts(0, terminal, getFramework()));
            item.setModelID(MODELS[index]);
            item.setMapping(new int[][]{{0}, {1}});
            item.setLabelId(label);
            item.setInfolineTextIdEnabled(hint);
            item.setHasInfolineDisclaimer(false);
            item.setGlassplateInsetsBottom(6);
            item.setGlassplateInsetsTop(7);
            item.setInternalID(internalId);
            item.setType(MenuItemController.TYPE_CHECKBOX);
            item.setWidgetID(1);
            return item;
        }

        private MenuItemController combo(int terminal, int index, int label,
                                         int[] choices, int hint, int internalId) {
            MenuItemController item = new MenuItemController();
            CompositeRendererHigh renderer = new CompositeRendererHigh(item);
            item.setRenderer(renderer);
            item.setBitmaps(COMBO_BITMAPS);
            renderer.setFonts(FontFactory.getFonts(3, terminal, getFramework()));
            item.setModelID(MODELS[index]);
            item.setLabelId(label);
            item.setTextIds(choices);
            item.setInfolineTextIdEnabled(hint);
            item.setHasInfolineDisclaimer(false);
            item.setGlassplateInsetsBottom(6);
            item.setGlassplateInsetsTop(7);
            item.setInternalID(internalId);
            item.setType(MenuItemController.TYPE_COMBO_BOX);
            item.setWidgetID(1);
            return item;
        }

        private MenuItemController rotary(int terminal, int index, int label,
                                          int hint, int internalId) {
            int[] offs = presetTextOffFor(index);
            if (offs != null) {
                int[] choices = new int[offs.length];
                for (int i = 0; i < offs.length; i++) choices[i] = TEXT2_BASE + offs[i];
                return combo(terminal, index, label, choices, hint, internalId);
            }
            RangeModel range = null;
            try {
                HMIModel rangeModel =
                    getFramework().getHMIService().getModel(MODELS[index]);
                if (rangeModel instanceof RangeModel) range = (RangeModel) rangeModel;
            } catch (Throwable t) {
                mark("rotary:modelAttachFailed=" + t);
            }
            // Turn-to-adjust only while the row is in adjust mode (OK toggles it),
            // so plain wheel turns keep moving the menu selection. A plain range
            // key handler swallows every turn and locks the user on this row.
            MenuItemController item = range != null
                ? new RotaryItem(range) : new MenuItemController();
            if (range != null) item.setModel(range);
            CompositeRendererHigh renderer = new CompositeRendererHigh(item);
            item.setRenderer(renderer);
            item.setBitmaps(COMBO_BITMAPS);
            renderer.setFonts(FontFactory.getFonts(3, terminal, getFramework()));
            item.setModelID(MODELS[index]);
            mark("rotary:adjustMode model=" + MODELS[index]);
            item.setLabelId(label);
            item.setInfolineTextIdEnabled(hint);
            item.setHasInfolineDisclaimer(false);
            item.setGlassplateInsetsBottom(6);
            item.setGlassplateInsetsTop(7);
            item.setInternalID(internalId);
            item.setType(MenuItemController.TYPE_ROTARY);
            item.setWidgetID(1);
            return item;
        }

        /* The stock ButtonModelKeyHandler treats keyCode 17 as the select/OK key. */
        private static final int KEY_SELECT = 17;

        /*
         * Rotary row with an explicit adjust mode: OK enters adjustment, wheel
         * turns then change the value, OK again (or BACK) leaves. Outside adjust
         * mode every turn goes back to the menu, so the selection can still move
         * to the other rows -- a plain range key handler swallows the wheel and
         * traps the user on this row.
         */
        private static final class RotaryItem extends MenuItemController {
            private final RangeModel model;
            private boolean adjusting;

            RotaryItem(RangeModel m) {
                model = m;
            }

            public void keyPressed(KeyEvent e) {
                if (e.getKeyCode() == KEY_SELECT) {
                    adjusting = !adjusting;
                    mark("rotary:adjust=" + (adjusting ? "on" : "off"));
                    return;
                }
                // Any other key (BACK/left/right/…) leaves adjust mode first and
                // then goes to the menu, so the touchpad d-pad can always move on.
                adjusting = false;
                super.keyPressed(e);
            }

            public void keyMoved(JoystickEvent e) {
                adjusting = false;
                super.keyMoved(e);
            }

            public void keyTurned(WheelButtonEvent e) {
                if (!adjusting) {
                    super.keyTurned(e);
                    return;
                }
                int step = model.getStep();
                if (step <= 0) step = 1;
                int v = model.getValue();
                int dir = e.getDirection();
                if (dir == WheelButtonEvent.RIGHTTURN || dir == WheelButtonEvent.TURN_UP) {
                    v += step;
                } else if (dir == WheelButtonEvent.LEFTTURN
                        || dir == WheelButtonEvent.TURN_DOWN) {
                    v -= step;
                } else {
                    super.keyTurned(e);
                    return;
                }
                if (v < model.getMinimum()) v = model.getMinimum();
                if (v > model.getMaximum()) v = model.getMaximum();
                model.setValue(v);
            }
        }

        private void buildSettingsScreen(Screen screenObject, int terminal) {
            if (!(screenObject instanceof AbstractScreenWidget)) return;
            AbstractScreenWidget screen = (AbstractScreenWidget) screenObject;
            updateScreenTitle(screen, TEXT_BASE);
            Object mainArea = screen.getMainArea();
            if (!(mainArea instanceof AbstractWidgetController)) return;
            AbstractWidgetController mainCtrl = (AbstractWidgetController) mainArea;
            MenuController pageMenu = null;
            for (int i = 0; i < mainCtrl.getChildrenSize(); i++) {
                if (mainCtrl.getChild(i) instanceof MenuController) {
                    pageMenu = (MenuController) mainCtrl.getChild(i);
                    break;
                }
            }
            if (pageMenu == null) return;
            menu = pageMenu;

            List children = pageMenu.getChildren();
            for (int i = children.size() - 1; i >= 0; i--) {
                Object child = children.get(i);
                if (child instanceof MultiLineMenuItemController
                        || child instanceof MenuItemController) {
                    pageMenu.remove((AbstractWidget) child);
                }
            }

            InfolineTimerController timer = pageMenu.getInfolineTimer();
            if (timer != null) timer.setStartTimerAutomatically(true);
            InfolineController infoline = pageMenu.getInfoline();
            if (infoline != null && infoline.getInfolineRenderer() != null) {
                infoline.getInfolineRenderer().setAutoWrap(StringUtility.WRAP_MODE_STANDARD);
            }

            int pos = 0;
            MenuItemController modeItem = combo(terminal, IDX_MODE, TEXT_BASE + 1,
                new int[]{TEXT_BASE + 2, TEXT_BASE + 3}, TEXT_BASE + 4, 2509950);
            register(screen, IDX_MODE, modeItem);
            pageMenu.addWithPosition(modeItem, pos++);
            menuItems[IDX_MODE] = modeItem;

            MenuItemController cardItem = checkbox(terminal, IDX_CARD, TEXT_BASE + 5,
                TEXT_BASE + 6, 2509951);
            register(screen, IDX_CARD, cardItem);
            pageMenu.addWithPosition(cardItem, pos++);
            menuItems[IDX_CARD] = cardItem;

            MenuItemController cardPosItem = combo(terminal, IDX_CARD_POS, TEXT_BASE + 7,
                new int[]{TEXT_BASE + 8, TEXT_BASE + 9, TEXT_BASE + 10},
                TEXT_BASE + 11, 2509952);
            register(screen, IDX_CARD_POS, cardPosItem);
            pageMenu.addWithPosition(cardPosItem, pos++);
            menuItems[IDX_CARD_POS] = cardPosItem;

            MenuItemController resolutionItem = combo(terminal, IDX_RESOLUTION, TEXT_BASE + 12,
                new int[]{TEXT_BASE + 13, TEXT_BASE + 14, TEXT_BASE + 15,
                    TEXT_BASE + 16, TEXT_BASE + 17, TEXT2_BASE + 54},
                TEXT_BASE + 18, 2509953);
            register(screen, IDX_RESOLUTION, resolutionItem);
            pageMenu.addWithPosition(resolutionItem, pos++);
            menuItems[IDX_RESOLUTION] = resolutionItem;

            MenuItemController fpsItem = combo(terminal, IDX_FPS, TEXT_BASE + 19,
                new int[]{TEXT_BASE + 20, TEXT_BASE + 21, TEXT_BASE + 22,
                    TEXT_BASE + 23, TEXT2_BASE + 55}, TEXT_BASE + 24, 2509954);
            register(screen, IDX_FPS, fpsItem);
            pageMenu.addWithPosition(fpsItem, pos++);
            menuItems[IDX_FPS] = fpsItem;

            MenuItemController physicalItem = combo(terminal, IDX_PHYSICAL, TEXT_BASE + 25,
                new int[]{TEXT_BASE + 26, TEXT_BASE + 27, TEXT_BASE + 28,
                    TEXT_BASE + 29}, TEXT_BASE + 30, 2509955);
            register(screen, IDX_PHYSICAL, physicalItem);
            pageMenu.addWithPosition(physicalItem, pos++);
            menuItems[IDX_PHYSICAL] = physicalItem;

            MenuItemController rgiItem = checkbox(terminal, IDX_RGI, TEXT_BASE + 31,
                TEXT_BASE + 32, 2509956);
            register(screen, IDX_RGI, rgiItem);
            pageMenu.addWithPosition(rgiItem, pos++);
            menuItems[IDX_RGI] = rgiItem;

            MenuItemController opacityItem = rotary(terminal, IDX_OPACITY,
                TEXT_BASE + 33, TEXT_BASE + 39, 2509957);
            register(screen, IDX_OPACITY, opacityItem);
            pageMenu.addWithPosition(opacityItem, pos++);
            menuItems[IDX_OPACITY] = opacityItem;

            MenuItemController blackFrameItem = checkbox(terminal, IDX_BLACK_FRAME,
                TEXT_BASE + 40, TEXT_BASE + 41, 2509958);
            register(screen, IDX_BLACK_FRAME, blackFrameItem);
            pageMenu.addWithPosition(blackFrameItem, pos++);
            menuItems[IDX_BLACK_FRAME] = blackFrameItem;

            MenuItemController siriItem = checkbox(terminal, IDX_SIRI, TEXT_BASE + 42,
                TEXT_BASE + 43, 2509959);
            register(screen, IDX_SIRI, siriItem);
            pageMenu.addWithPosition(siriItem, pos++);
            menuItems[IDX_SIRI] = siriItem;

            MenuItemController bootScreenItem = combo(terminal, IDX_BOOT_SCREEN,
                TEXT3_BASE, new int[]{TEXT3_BASE + 1, TEXT3_BASE + 2},
                TEXT3_BASE + 3, 2509969);
            register(screen, IDX_BOOT_SCREEN, bootScreenItem);
            pageMenu.addWithPosition(bootScreenItem, pos++);
            menuItems[IDX_BOOT_SCREEN] = bootScreenItem;

            MenuItemController bootAnimationItem = combo(terminal, IDX_BOOT_ANIMATION,
                TEXT3_BASE + 4,
                new int[]{TEXT3_BASE + 5, TEXT3_BASE + 6},
                TEXT3_BASE + 7, 2509970);
            register(screen, IDX_BOOT_ANIMATION, bootAnimationItem);
            pageMenu.addWithPosition(bootAnimationItem, pos++);
            menuItems[IDX_BOOT_ANIMATION] = bootAnimationItem;

            MenuItemController bootVoiceItem = combo(terminal, IDX_BOOT_VOICE,
                TEXT3_BASE + 8,
                new int[]{TEXT3_BASE + 9, TEXT3_BASE + 10, TEXT3_BASE + 11},
                TEXT3_BASE + 12, 2509971);
            register(screen, IDX_BOOT_VOICE, bootVoiceItem);
            pageMenu.addWithPosition(bootVoiceItem, pos++);
            menuItems[IDX_BOOT_VOICE] = bootVoiceItem;

            MenuItemController customPackItem = combo(terminal, IDX_CUSTOM_PACK,
                TEXT2_BASE, new int[]{TEXT2_BASE + 1, TEXT2_BASE + 2},
                TEXT2_BASE + 3, 2509961);
            register(screen, IDX_CUSTOM_PACK, customPackItem);
            pageMenu.addWithPosition(customPackItem, pos++);
            menuItems[IDX_CUSTOM_PACK] = customPackItem;

            MenuItemController rgiStyleItem = combo(terminal, IDX_RGI_STYLE,
                TEXT2_BASE + 70, new int[]{TEXT2_BASE + 71, TEXT2_BASE + 72,
                    TEXT2_BASE + 73, TEXT2_BASE + 74, TEXT2_BASE + 75,
                    TEXT2_BASE + 76}, TEXT2_BASE + 77, 2509984);
            register(screen, IDX_RGI_STYLE, rgiStyleItem);
            pageMenu.addWithPosition(rgiStyleItem, pos++);
            menuItems[IDX_RGI_STYLE] = rgiStyleItem;

            MenuItemController customDayItem = rotary(terminal, IDX_CUSTOM_DAY,
                TEXT2_BASE + 4, TEXT2_BASE + 12, 2509962);
            register(screen, IDX_CUSTOM_DAY, customDayItem);
            pageMenu.addWithPosition(customDayItem, pos++);
            menuItems[IDX_CUSTOM_DAY] = customDayItem;

            MenuItemController customNightItem = rotary(terminal, IDX_CUSTOM_NIGHT,
                TEXT2_BASE + 13, TEXT2_BASE + 21, 2509963);
            register(screen, IDX_CUSTOM_NIGHT, customNightItem);
            pageMenu.addWithPosition(customNightItem, pos++);
            menuItems[IDX_CUSTOM_NIGHT] = customNightItem;

            MenuItemController scaleClassicBigItem = rotary(terminal,
                IDX_SCALE_CLASSIC_BIG, TEXT2_BASE + 56, TEXT2_BASE + 60, 2509972);
            register(screen, IDX_SCALE_CLASSIC_BIG, scaleClassicBigItem);
            pageMenu.addWithPosition(scaleClassicBigItem, pos++);
            menuItems[IDX_SCALE_CLASSIC_BIG] = scaleClassicBigItem;

            MenuItemController scaleSportBigItem = rotary(terminal,
                IDX_SCALE_SPORT_BIG, TEXT2_BASE + 57, TEXT2_BASE + 60, 2509973);
            register(screen, IDX_SCALE_SPORT_BIG, scaleSportBigItem);
            pageMenu.addWithPosition(scaleSportBigItem, pos++);
            menuItems[IDX_SCALE_SPORT_BIG] = scaleSportBigItem;

            MenuItemController scaleClassicSmallItem = rotary(terminal,
                IDX_SCALE_CLASSIC_SMALL, TEXT2_BASE + 58, TEXT2_BASE + 60, 2509974);
            register(screen, IDX_SCALE_CLASSIC_SMALL, scaleClassicSmallItem);
            pageMenu.addWithPosition(scaleClassicSmallItem, pos++);
            menuItems[IDX_SCALE_CLASSIC_SMALL] = scaleClassicSmallItem;

            MenuItemController scaleSportSmallItem = rotary(terminal,
                IDX_SCALE_SPORT_SMALL, TEXT2_BASE + 59, TEXT2_BASE + 60, 2509975);
            register(screen, IDX_SCALE_SPORT_SMALL, scaleSportSmallItem);
            pageMenu.addWithPosition(scaleSportSmallItem, pos++);
            menuItems[IDX_SCALE_SPORT_SMALL] = scaleSportSmallItem;

            MenuItemController rgiXClassicBigItem = rotary(terminal,
                IDX_RGI_X_CLASSIC_BIG, TEXT2_BASE + 61, TEXT2_BASE + 69, 2509976);
            register(screen, IDX_RGI_X_CLASSIC_BIG, rgiXClassicBigItem);
            pageMenu.addWithPosition(rgiXClassicBigItem, pos++);
            menuItems[IDX_RGI_X_CLASSIC_BIG] = rgiXClassicBigItem;

            MenuItemController rgiYClassicBigItem = rotary(terminal,
                IDX_RGI_Y_CLASSIC_BIG, TEXT2_BASE + 62, TEXT2_BASE + 69, 2509977);
            register(screen, IDX_RGI_Y_CLASSIC_BIG, rgiYClassicBigItem);
            pageMenu.addWithPosition(rgiYClassicBigItem, pos++);
            menuItems[IDX_RGI_Y_CLASSIC_BIG] = rgiYClassicBigItem;

            MenuItemController rgiXSportBigItem = rotary(terminal,
                IDX_RGI_X_SPORT_BIG, TEXT2_BASE + 63, TEXT2_BASE + 69, 2509978);
            register(screen, IDX_RGI_X_SPORT_BIG, rgiXSportBigItem);
            pageMenu.addWithPosition(rgiXSportBigItem, pos++);
            menuItems[IDX_RGI_X_SPORT_BIG] = rgiXSportBigItem;

            MenuItemController rgiYSportBigItem = rotary(terminal,
                IDX_RGI_Y_SPORT_BIG, TEXT2_BASE + 64, TEXT2_BASE + 69, 2509979);
            register(screen, IDX_RGI_Y_SPORT_BIG, rgiYSportBigItem);
            pageMenu.addWithPosition(rgiYSportBigItem, pos++);
            menuItems[IDX_RGI_Y_SPORT_BIG] = rgiYSportBigItem;

            MenuItemController rgiXClassicSmallItem = rotary(terminal,
                IDX_RGI_X_CLASSIC_SMALL, TEXT2_BASE + 65, TEXT2_BASE + 69, 2509980);
            register(screen, IDX_RGI_X_CLASSIC_SMALL, rgiXClassicSmallItem);
            pageMenu.addWithPosition(rgiXClassicSmallItem, pos++);
            menuItems[IDX_RGI_X_CLASSIC_SMALL] = rgiXClassicSmallItem;

            MenuItemController rgiYClassicSmallItem = rotary(terminal,
                IDX_RGI_Y_CLASSIC_SMALL, TEXT2_BASE + 66, TEXT2_BASE + 69, 2509981);
            register(screen, IDX_RGI_Y_CLASSIC_SMALL, rgiYClassicSmallItem);
            pageMenu.addWithPosition(rgiYClassicSmallItem, pos++);
            menuItems[IDX_RGI_Y_CLASSIC_SMALL] = rgiYClassicSmallItem;

            MenuItemController rgiXSportSmallItem = rotary(terminal,
                IDX_RGI_X_SPORT_SMALL, TEXT2_BASE + 67, TEXT2_BASE + 69, 2509982);
            register(screen, IDX_RGI_X_SPORT_SMALL, rgiXSportSmallItem);
            pageMenu.addWithPosition(rgiXSportSmallItem, pos++);
            menuItems[IDX_RGI_X_SPORT_SMALL] = rgiXSportSmallItem;

            MenuItemController rgiYSportSmallItem = rotary(terminal,
                IDX_RGI_Y_SPORT_SMALL, TEXT2_BASE + 68, TEXT2_BASE + 69, 2509983);
            register(screen, IDX_RGI_Y_SPORT_SMALL, rgiYSportSmallItem);
            pageMenu.addWithPosition(rgiYSportSmallItem, pos++);
            menuItems[IDX_RGI_Y_SPORT_SMALL] = rgiYSportSmallItem;

            int[] placeOptions = new int[]{
                TEXT2_BASE + 23, TEXT2_BASE + 24, TEXT2_BASE + 25,
                TEXT2_BASE + 26, TEXT2_BASE + 27
            };
            MenuItemController classicBigItem = combo(terminal,
                IDX_CUSTOM_CLASSIC_BIG, TEXT2_BASE + 22, placeOptions,
                TEXT2_BASE + 28, 2509964);
            register(screen, IDX_CUSTOM_CLASSIC_BIG, classicBigItem);
            pageMenu.addWithPosition(classicBigItem, pos++);
            menuItems[IDX_CUSTOM_CLASSIC_BIG] = classicBigItem;

            MenuItemController sportBigItem = combo(terminal,
                IDX_CUSTOM_SPORT_BIG, TEXT2_BASE + 29,
                new int[]{TEXT2_BASE + 30, TEXT2_BASE + 31, TEXT2_BASE + 32,
                    TEXT2_BASE + 33, TEXT2_BASE + 34},
                TEXT2_BASE + 35, 2509965);
            register(screen, IDX_CUSTOM_SPORT_BIG, sportBigItem);
            pageMenu.addWithPosition(sportBigItem, pos++);
            menuItems[IDX_CUSTOM_SPORT_BIG] = sportBigItem;

            MenuItemController classicSmallItem = combo(terminal,
                IDX_CUSTOM_CLASSIC_SMALL, TEXT2_BASE + 36,
                new int[]{TEXT2_BASE + 37, TEXT2_BASE + 38, TEXT2_BASE + 39,
                    TEXT2_BASE + 40, TEXT2_BASE + 41},
                TEXT2_BASE + 42, 2509966);
            register(screen, IDX_CUSTOM_CLASSIC_SMALL, classicSmallItem);
            pageMenu.addWithPosition(classicSmallItem, pos++);
            menuItems[IDX_CUSTOM_CLASSIC_SMALL] = classicSmallItem;

            MenuItemController sportSmallItem = combo(terminal,
                IDX_CUSTOM_SPORT_SMALL, TEXT2_BASE + 43,
                new int[]{TEXT2_BASE + 44, TEXT2_BASE + 45, TEXT2_BASE + 46,
                    TEXT2_BASE + 47, TEXT2_BASE + 48},
                TEXT2_BASE + 49, 2509967);
            register(screen, IDX_CUSTOM_SPORT_SMALL, sportSmallItem);
            pageMenu.addWithPosition(sportSmallItem, pos++);
            menuItems[IDX_CUSTOM_SPORT_SMALL] = sportSmallItem;

            MenuItemController linkBigItem = combo(terminal,
                IDX_CUSTOM_LINK_BIG, TEXT2_BASE + 50,
                new int[]{TEXT2_BASE + 51, TEXT2_BASE + 52},
                TEXT2_BASE + 53, 2509968);
            register(screen, IDX_CUSTOM_LINK_BIG, linkBigItem);
            pageMenu.addWithPosition(linkBigItem, pos++);
            menuItems[IDX_CUSTOM_LINK_BIG] = linkBigItem;

            MenuItemController statusItem = new MenuItemController();
            CompositeRendererHigh statusRenderer =
                new CompositeRendererHigh(statusItem);
            statusItem.setRenderer(statusRenderer);
            statusRenderer.setFonts(FontFactory.getFonts(0, terminal, getFramework()));
            statusItem.setLabelId(TEXT_BASE + 44);
            statusItem.setGlassplateInsetsBottom(6);
            statusItem.setGlassplateInsetsTop(7);
            statusItem.setInternalID(2509960);
            statusItem.setType(MenuItemController.TYPE_LABEL);
            statusItem.setWidgetID(1);
            CarPlayConfigUi.statusItem = statusItem;
            pageMenu.addWithPosition(statusItem, pos++);

            showAll();
        }

        private void register(AbstractScreenWidget screen, int index, HMIView item) {
            registerView(screen, MODELS[index], item);
        }

        private void updateScreenTitle(AbstractScreenWidget screen, int titleTextId) {
            for (int i = 0; i < screen.getChildrenSize(); i++) {
                AbstractWidget child = screen.getChild(i);
                if (child.getRole() == 2 && child instanceof AbstractWidgetController) {
                    AbstractWidgetController titleArea = (AbstractWidgetController) child;
                    if (titleArea.getChildrenSize() > 0
                            && titleArea.getChild(0) instanceof AbstractWidgetController) {
                        AbstractWidgetController titleBar =
                            (AbstractWidgetController) titleArea.getChild(0);
                        for (int j = 0; j < titleBar.getChildrenSize(); j++) {
                            AbstractWidget widget = titleBar.getChild(j);
                            if (widget instanceof LabelController && widget.getRole() == 0) {
                                ((LabelController) widget).setTextIds(new int[]{titleTextId});
                                return;
                            }
                        }
                    }
                }
            }
        }

        private void registerView(AbstractScreenWidget screen, int modelId, HMIView item) {
            int[] ids = screen.getViewIDs();
            if (ids == null) ids = new int[0];
            HMIView[][] views = new HMIView[ids.length + 1][];
            int[] newIds = new int[ids.length + 1];
            int out = 0;
            boolean placed = false;
            for (int i = 0; i < ids.length; i++) {
                if (!placed && ids[i] > modelId) {
                    newIds[out] = modelId;
                    views[out++] = new HMIView[]{item};
                    placed = true;
                }
                newIds[out] = ids[i];
                views[out++] = screen.findViews(ids[i]);
            }
            if (!placed) {
                newIds[out] = modelId;
                views[out] = new HMIView[]{item};
            }
            screen.setViews(newIds, views);
        }
    }
}
