/*
 * Touchpad drag for the custom-RGI glass card.
 *
 * The old free-position feature shifted the renderer's GL viewport. Under
 * format 2 the renderer window IS the card canvas and every pack has zero
 * horizontal slack, so shifting clipped the card instead of moving it. This
 * moves the real window through ClusterLayerController instead.
 *
 * CursorController.setPointerInput is public, so the stock touchpoint engine
 * is wrapped rather than replaced: every callback is forwarded unless the
 * glass card is actually up, and the original input is restored on disarm.
 *
 * ClusterLayerController is reached reflectively because the MMI Mirror and
 * RGI builds ship an older version without the glass API.
 */
package com.luka.carplay.connectivity;

import com.luka.carplay.cursor.CursorController;
import java.lang.reflect.Field;
import java.lang.reflect.Method;

public final class RgiCardDrag {

    private static final String CLUSTER =
        "com.luka.carplay.cluster.ClusterLayerController";
    private static final long MIN_STEP_MS = 30L;

    private static Method isGlassLayout;
    private static Method maneuverViewport;
    private static Method reapply;
    private static Field glassX;
    private static Field glassY;
    private static Field glassW;
    private static Field glassH;
    private static Field glassHoldUntil;

    private static CursorController.PointerInput original;
    private static boolean installed;
    private static boolean haveLast;
    private static int lastX;
    private static int lastY;
    private static long lastStepAt;
    private static String unsupported;

    private RgiCardDrag() {}

    public static synchronized boolean arm() {
        if (installed) return true;
        if (unsupported != null) return false;
        try {
            Class c = Class.forName(CLUSTER);
            isGlassLayout = c.getMethod("isGlassLayout", new Class[0]);
            maneuverViewport = c.getMethod("maneuverViewport", new Class[0]);
            reapply = c.getMethod("reapply", new Class[0]);
            glassX = field(c, "glassX");
            glassY = field(c, "glassY");
            glassW = field(c, "glassW");
            glassH = field(c, "glassH");
            glassHoldUntil = field(c, "glassHoldUntil");
        } catch (Throwable t) {
            unsupported = "no glass API: " + t;
            return false;
        }
        try {
            CursorController cc = CursorController.getInstance();
            if (cc == null) {
                unsupported = "no CursorController";
                return false;
            }
            Field f = CursorController.class.getDeclaredField("pointer");
            f.setAccessible(true);
            original = (CursorController.PointerInput) f.get(cc);
            cc.setPointerInput(new Drag(original));
            installed = true;
            haveLast = false;
            return true;
        } catch (Throwable t) {
            unsupported = "install failed: " + t;
            return false;
        }
    }

    public static synchronized void disarm() {
        if (!installed) return;
        installed = false;
        haveLast = false;
        try {
            CursorController cc = CursorController.getInstance();
            if (cc != null) cc.setPointerInput(original);
        } catch (Throwable t) {
            // Leaving the wrapper in place is safe: it forwards everything.
        }
        original = null;
    }

    public static synchronized boolean armed() {
        return installed;
    }

    public static synchronized String status() {
        if (installed) return "armed";
        return unsupported == null ? "idle" : unsupported;
    }

    private static Field field(Class c, String name) throws Exception {
        Field f = c.getDeclaredField(name);
        f.setAccessible(true);
        return f;
    }

    private static boolean glassUp() {
        try {
            return ((Boolean) isGlassLayout.invoke(null, new Object[0]))
                .booleanValue();
        } catch (Throwable t) {
            return false;
        }
    }

    /** Shifts all four layout slots so the active one moves with the finger. */
    private static void step(int dx, int dy) {
        long now = System.currentTimeMillis();
        if (now - lastStepAt < MIN_STEP_MS) return;
        lastStepAt = now;
        try {
            int[] xs = (int[]) glassX.get(null);
            int[] ys = (int[]) glassY.get(null);
            if (xs == null || ys == null || xs.length != ys.length) return;
            int w = glassW.getInt(null);
            int h = glassH.getInt(null);

            int[] vp = (int[]) maneuverViewport.invoke(null, new Object[0]);
            int minX = 0;
            int minY = 0;
            int maxX = Integer.MAX_VALUE;
            int maxY = Integer.MAX_VALUE;
            if (vp != null && vp.length == 4 && vp[2] > 0 && vp[3] > 0) {
                minX = vp[0];
                minY = vp[1];
                maxX = vp[0] + vp[2] - w;
                maxY = vp[1] + vp[3] - h;
            }
            if (maxX < minX || maxY < minY) return;

            int[] nx = new int[xs.length];
            int[] ny = new int[ys.length];
            boolean moved = false;
            for (int i = 0; i < xs.length; i++) {
                int x = xs[i] + dx;
                int y = ys[i] + dy;
                if (x < minX) x = minX;
                if (x > maxX) x = maxX;
                if (y < minY) y = minY;
                if (y > maxY) y = maxY;
                nx[i] = x;
                ny[i] = y;
                if (x != xs[i] || y != ys[i]) moved = true;
            }
            if (!moved) return;

            glassX.set(null, nx);
            glassY.set(null, ny);
            // setGlassLayout would arm a 600 ms opacity hold and flash the card;
            // writing the arrays and reapplying once keeps the drag fade-free.
            glassHoldUntil.setLong(null, 0L);
            reapply.invoke(null, new Object[0]);
        } catch (Throwable t) {
            // A failed step must not break the forwarded touch input.
        }
    }

    static final class Drag implements CursorController.PointerInput {
        private final CursorController.PointerInput delegate;

        Drag(CursorController.PointerInput delegate) {
            this.delegate = delegate;
        }

        public void onPointer(int x, int y) {
            if (installed && glassUp()) {
                if (haveLast) {
                    int dx = x - lastX;
                    int dy = y - lastY;
                    if (dx != 0 || dy != 0) step(dx, dy);
                }
                lastX = x;
                lastY = y;
                haveLast = true;
                return;
            }
            haveLast = false;
            if (delegate != null) delegate.onPointer(x, y);
        }

        public void onPointerEnd() {
            haveLast = false;
            if (delegate != null) delegate.onPointerEnd();
        }

        public boolean live() {
            return delegate != null && delegate.live();
        }

        public void modeChanged(int mode) {
            haveLast = false;
            if (delegate != null) delegate.modeChanged(mode);
        }
    }
}