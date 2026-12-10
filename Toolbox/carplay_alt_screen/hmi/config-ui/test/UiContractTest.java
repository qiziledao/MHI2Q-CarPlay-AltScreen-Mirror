import java.lang.reflect.Field;
import java.lang.reflect.Method;

public class UiContractTest {
    public static void main(String[] args) throws Exception {
        Class.forName(
            "de.audi.tghu.connectivity.hmi.evohigh.ConnectivityScreenFactory",
            false, UiContractTest.class.getClassLoader());
        Class ui = Class.forName("com.luka.carplay.connectivity.CarPlayConfigUi");

        Field textsField = ui.getDeclaredField("FALLBACK_TEXTS");
        textsField.setAccessible(true);
        String[] texts = (String[]) textsField.get(null);
        Field baseField = ui.getDeclaredField("TEXT_BASE");
        baseField.setAccessible(true);
        Field endField = ui.getDeclaredField("TEXT_END");
        endField.setAccessible(true);
        int declared = ((Integer) endField.get(null)).intValue()
            - ((Integer) baseField.get(null)).intValue() + 1;
        if (declared != texts.length) {
            throw new AssertionError("text slot mismatch");
        }

        Field valuesField = ui.getDeclaredField("VALUES");
        valuesField.setAccessible(true);
        int[] values = (int[]) valuesField.get(null);
        Field defaultsField = ui.getDeclaredField("DEFAULTS");
        defaultsField.setAccessible(true);
        int[] defaults = (int[]) defaultsField.get(null);
        if (values.length != defaults.length) {
            throw new AssertionError(
                "default mapping length mismatch values=" + values.length
                    + " defaults=" + defaults.length);
        }
        Method parse = ui.getDeclaredMethod(
            "parse", new Class[]{String.class, String.class, String.class});
        parse.setAccessible(true);
        parse.invoke(null, new Object[]{"screen", "resolution", "1920x607"});
        parse.invoke(null, new Object[]{"screen", "fps", "60"});
        parse.invoke(null, new Object[]{"screen", "physical_size", "292x110"});
        parse.invoke(null, new Object[]{"card", "enable", "false"});
        parse.invoke(null, new Object[]{"card", "position", "top"});
        parse.invoke(null, new Object[]{"rgi", "enable", "true"});
        parse.invoke(null, new Object[]{"rgi", "opacity", "0.6"});
        parse.invoke(null, new Object[]{"rgi", "black_frame", "0"});
        parse.invoke(null, new Object[]{"siri", "short_press", "false"});
        parse.invoke(null, new Object[]{"touchpad", "touchpoint", "false"});
        parse.invoke(null, new Object[]{"touchpad", "speed", "75"});
        parse.invoke(null, new Object[]{"startup_logo", "enabled", "false"});
        parse.invoke(null, new Object[]{"startup_logo", "animation", "audi"});
        parse.invoke(null, new Object[]{"startup_voice", "mode", "custom"});

        if (values[36] != 0) {
            throw new AssertionError("touchpoint mapping mismatch");
        }
        if (values[37] != 2) {
            throw new AssertionError("touchpoint speed mapping mismatch");
        }
        if (defaults[37] != 2) {
            throw new AssertionError("touchpoint speed default is not 75%");
        }
        if (defaults[38] != 0) {
            throw new AssertionError("RGI drag default is not off");
        }
        if (values[1] != 0 || values[2] != 2 || values[3] != 1
                || values[4] != 1 || values[5] != 1 || values[6] != 1
                || values[7] != 60 || values[8] != 0 || values[9] != 0
                || values.length < 21 || values[18] != 0 || values[19] != 0
                || values[20] != 2) {
            throw new AssertionError("config mapping mismatch");
        }
        System.out.println("UI_CONTRACT=PASS texts=" + texts.length);
    }
}
