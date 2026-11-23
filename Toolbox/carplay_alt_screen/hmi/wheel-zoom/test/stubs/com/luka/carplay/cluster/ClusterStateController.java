package com.luka.carplay.cluster;

public final class ClusterStateController {
    private ClusterStateController() {}

    public static boolean isClusterOwned() {
        return true;
    }
}
