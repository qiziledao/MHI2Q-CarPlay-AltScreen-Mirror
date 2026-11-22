/*
 * Patched Connectivity HMI activator for the V6 MMI settings menu.
 * Any failure falls back to the stock model bank/factory.
 */
package de.audi.tghu.connectivity.hmi;

import com.luka.carplay.connectivity.CarPlayConfigUi;
import de.audi.atip.activator.AbstractHMIActivator;
import de.audi.atip.hmi.HMIConditionBank;
import de.audi.atip.hmi.view.AbstractScreenFactory;
import de.audi.atip.model.ConnectivityModelBank;
import de.audi.tghu.connectivity.hmi.evohigh.ConnectivityConditionBank;
import de.audi.tghu.connectivity.hmi.evohigh.ConnectivityScreenFactory;

public class Activator extends AbstractHMIActivator {
    private ConnectivityScreenFactory instance = null;
    private ConnectivityConditionBank conditionBank;

    public Activator() {
        super(25, "Connectivity",
            System.getProperty("variant.skin", "EvoHigh"), newBank());
    }

    private static ConnectivityModelBank newBank() {
        try {
            CarPlayConfigUi.mark("activator:newBank:begin");
            ConnectivityModelBank bank = CarPlayConfigUi.newBank();
            CarPlayConfigUi.mark("activator:newBank:ok");
            return bank;
        } catch (Throwable t) {
            CarPlayConfigUi.mark("activator:newBank:failed=" + t);
            return new ConnectivityModelBank();
        }
    }

    protected synchronized AbstractScreenFactory getScreenFactory() {
        if (this.instance == null) {
            try {
                CarPlayConfigUi.mark("activator:newFactory:begin");
                this.instance = CarPlayConfigUi.newFactory(this.getFramework());
                CarPlayConfigUi.mark("activator:newFactory:ok");
            } catch (Throwable t) {
                CarPlayConfigUi.mark("activator:newFactory:failed=" + t);
                this.instance = null;
            }
            if (this.instance == null) {
                this.instance = new ConnectivityScreenFactory(this.getFramework());
            }
        }
        return this.instance;
    }

    public HMIConditionBank getConditionBank() {
        if (this.conditionBank == null) {
            this.conditionBank = new ConnectivityConditionBank(
                (ConnectivityScreenFactory) this.getScreenFactory());
        }
        return this.conditionBank;
    }
}
