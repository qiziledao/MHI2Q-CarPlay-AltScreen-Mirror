import java.lang.reflect.Field;
import java.lang.reflect.InvocationHandler;
import java.lang.reflect.Method;
import java.lang.reflect.Proxy;

public class MenuBankTest {
    public static void main(String[] args) throws Exception {
        Class ui = Class.forName(
            "com.luka.carplay.connectivity.CarPlayConfigUi");
        Method newBank = ui.getMethod("newBank", new Class[]{});
        Object bank = newBank.invoke(null, new Object[]{});

        Class bankClass = Class.forName(
            "com.luka.carplay.connectivity.CarPlayConfigUi$Bank");

        Class abstractBank = Class.forName(
            "de.audi.atip.hmi.model.AbstractModelBank");
        Field modelsField = abstractBank.getDeclaredField("models");
        modelsField.setAccessible(true);
        Object[] models = (Object[]) modelsField.get(bank);
        Class modelInterface = Class.forName("de.audi.atip.hmi.model.HMIModel");
        for (int index = 900; index <= 933; index++) {
            final int id = 2500000 + index;
            models[index] = Proxy.newProxyInstance(
                MenuBankTest.class.getClassLoader(),
                new Class[]{modelInterface},
                new InvocationHandler() {
                    public Object invoke(
                            Object proxy, Method method, Object[] args) {
                        if ("getID".equals(method.getName())) {
                            return Integer.valueOf(id);
                        }
                        Class type = method.getReturnType();
                        if (type == Boolean.TYPE) return Boolean.FALSE;
                        if (type == Integer.TYPE) return Integer.valueOf(0);
                        if (type == Long.TYPE) return Long.valueOf(0L);
                        return null;
                    }
                });
        }

        Method all = bankClass.getMethod(
            "getAllModelIds", new Class[]{});
        all.setAccessible(true);
        int[] ids = (int[]) all.invoke(bank, new Object[]{});
        int found = 0;
        for (int i = 0; i < ids.length; i++) {
            if (ids[i] >= 2500900 && ids[i] <= 2500933) found++;
        }
        if (found != 34) {
            throw new AssertionError(
                "expected 34 V6 models, found=" + found
                    + " ids=" + ids.length);
        }
        System.out.println("MENU_BANK=PASS ids=" + ids.length + " v6=" + found);
    }
}
