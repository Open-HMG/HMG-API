package com.hkmc.userprofile;

/**
 * Compile-only signature of the car's UserProfileManager (automotive.jar, on the boot
 * classpath): never in hmgapi-hook.jar; the car's own class is used at run time. Only what
 * HMG-API calls (hook.ProfileSwitch).
 */
public class UserProfileManager {
    public UserProfileManager(android.content.Context context) {}

    /** 0 Guest, 1 Profile 1, 2 Profile 2, -1 none yet */
    public int getUserType() { return -1; }

    /** the car waits for each responder's notifyAppUserSwitchingCompleted after a switch (3 s at most) */
    public boolean registerAppUserSwitchingResponder(String name, UserProfileListener listener) { return false; }

    public void notifyAppUserSwitchingCompleted(String name, UserProfileListener listener) {}

    public void unregisterAppUserSwitchingResponder(String name, UserProfileListener listener) {}
}
