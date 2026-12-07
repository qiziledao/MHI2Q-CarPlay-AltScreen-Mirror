package com.luka.carplay.touchpoint;

import com.luka.carplay.cursor.CursorController;
import com.luka.carplay.framework.Log;

/*
 * Lifecycle bridge for the older MMI Mirror / RGI HMI builds.
 *
 * Their CarPlayHook has the CursorController calls but predates the donated
 * touchpoint wiring.  The build prepends these two calls to onActivate /
 * onDeactivate; every failure stays inside this class so the original hook
 * behaviour is never interrupted.
 */
public final class TouchpadLifecycle {
    private static final int MODE_POINT = 2;

    private TouchpadLifecycle() {}

    public static void onActivate() {
        try {
            CursorController.refreshMode("activate");
        } catch (Throwable t) {
            Log.e("InputCtrl", "TOUCHPAD_MODE_REFRESH_FAILED", t);
        }
    }

    public static void onDeactivate() {
        try {
            if (CursorController.mode() == MODE_POINT) {
                TouchPointEngine.onCarPlayDeactivate();
            }
        } catch (Throwable t) {
            Log.e("InputCtrl", "TOUCHPAD_DEACTIVATE_FAILED", t);
        }
    }
}
