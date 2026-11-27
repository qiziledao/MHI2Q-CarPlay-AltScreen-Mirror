import de.audi.atip.model.ConnectivityModelBank;
import java.lang.reflect.Field;

public class ModelIdProbe {
    public static void main(String[] args) throws Exception {
        ConnectivityModelBank bank = new ConnectivityModelBank();
        Field modelsField = Class.forName(
            "de.audi.atip.hmi.model.AbstractModelBank").getDeclaredField("models");
        Field countField = Class.forName(
            "de.audi.atip.hmi.model.AbstractModelBank").getDeclaredField("modelCount");
        modelsField.setAccessible(true);
        countField.setAccessible(true);
        Object[] models = (Object[]) modelsField.get(bank);
        int modelCount = countField.getInt(bank);
        System.out.println("models_array_length=" + models.length
            + " model_count_field=" + modelCount);
        int[] ids = bank.getAllModelIds();
        int max = -1;
        for (int i = 0; i < ids.length; i++) {
            if (ids[i] > max) max = ids[i];
        }
        System.out.println("model_count=" + ids.length + " max_model_id=" + max);
        int collisions = 0;
        for (int candidate = 2500900; candidate <= 2500909; candidate++) {
            for (int i = 0; i < ids.length; i++) {
                if (ids[i] == candidate) {
                    collisions++;
                    System.out.println("collision=" + candidate);
                    break;
                }
            }
        }
        System.out.println("candidate_2500900_2500909_collisions=" + collisions);
    }
}
