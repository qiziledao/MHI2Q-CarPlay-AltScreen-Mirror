package com.luka.carplay.touchpoint;

import java.io.BufferedReader;
import java.io.FileInputStream;
import java.io.InputStreamReader;

/*
 * Pointer speed for the donated touchpoint engine.
 *
 * The engine builds a RawPadCursor calibration with a fixed pixels-per-pad-unit
 * value (0.5, i.e. a full 1024-unit pad swipe moves 512 screen pixels at gain
 * 1.0).  The build rewires those two constants to this method, which reads
 * [touchpad] speed from the in-car config.ini every time the engine attaches.
 *
 * speed is a percentage: 75 is the default, 50 keeps the original speed.
 */
public final class TouchpadSpeed {
    private static final String CONFIG_FILE =
        "/mnt/app/root/carplay-altscreen/config.ini";
    private static final double DEFAULT_PERCENT = 75.0;
    private static final double MIN_PERCENT = 20.0;
    private static final double MAX_PERCENT = 150.0;

    private TouchpadSpeed() {}

    public static double pixelsPerUnit() {
        double pct = DEFAULT_PERCENT;
        try {
            pct = readPercent();
        } catch (Throwable t) {
            pct = DEFAULT_PERCENT;
        }
        if (pct < MIN_PERCENT) pct = MIN_PERCENT;
        if (pct > MAX_PERCENT) pct = MAX_PERCENT;
        return pct / 100.0;
    }

    private static double readPercent() throws Exception {
        BufferedReader reader = new BufferedReader(new InputStreamReader(
            new FileInputStream(CONFIG_FILE), "UTF-8"));
        try {
            String section = "";
            String line;
            while ((line = reader.readLine()) != null) {
                int c = line.indexOf(';');
                if (c >= 0) line = line.substring(0, c);
                c = line.indexOf('#');
                if (c >= 0) line = line.substring(0, c);
                line = line.trim();
                if (line.length() == 0) continue;
                if (line.charAt(0) == '[') {
                    int end = line.lastIndexOf(']');
                    if (end > 0) {
                        section = line.substring(1, end).trim().toLowerCase();
                    }
                    continue;
                }
                if (!"touchpad".equals(section)) continue;
                int eq = line.indexOf('=');
                if (eq <= 0) continue;
                String key = line.substring(0, eq).trim().toLowerCase();
                if (!"speed".equals(key)) continue;
                try {
                    return Double.parseDouble(line.substring(eq + 1).trim());
                } catch (NumberFormatException e) {
                    return DEFAULT_PERCENT;
                }
            }
        } finally {
            try { reader.close(); } catch (Exception ignored) {}
        }
        return DEFAULT_PERCENT;
    }
}
