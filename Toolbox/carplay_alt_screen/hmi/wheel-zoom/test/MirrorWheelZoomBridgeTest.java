import com.luka.carplay.cluster.WheelZoomBridge;

import java.io.File;
import java.io.FileInputStream;
import java.io.ByteArrayOutputStream;

public final class MirrorWheelZoomBridgeTest {
    private MirrorWheelZoomBridgeTest() {}

    public static void main(String[] args) throws Exception {
        File queue = new File("/tmp/mmi-mirror-wheel-zoom.events");
        queue.delete();

        WheelZoomBridge.onMagnificationChanged(0);
        WheelZoomBridge.onMagnificationChanged(2);

        String text = "";
        long deadline = System.currentTimeMillis() + 3000L;
        while (System.currentTimeMillis() < deadline) {
            text = read(queue);
            if (text.indexOf("model=OEM_STEPS_V1") >= 0 &&
                text.indexOf("delta=2") >= 0 &&
                text.indexOf("direction=1") >= 0) {
                WheelZoomBridge.reset();
                queue.delete();
                System.out.println("MIRROR_WHEEL_ZOOM_SMOKE=PASS");
                return;
            }
            Thread.sleep(25L);
        }

        WheelZoomBridge.reset();
        queue.delete();
        System.err.println("MIRROR_WHEEL_ZOOM_SMOKE=FAIL queue=" + text);
        System.exit(1);
    }

    private static String read(File file) throws Exception {
        if (!file.isFile()) return "";
        FileInputStream in = new FileInputStream(file);
        try {
            ByteArrayOutputStream out = new ByteArrayOutputStream();
            byte[] buffer = new byte[1024];
            int count;
            while ((count = in.read(buffer)) >= 0) {
                if (count > 0) out.write(buffer, 0, count);
            }
            return new String(out.toByteArray(), "UTF-8");
        } finally {
            in.close();
        }
    }
}
