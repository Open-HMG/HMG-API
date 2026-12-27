package com.hkmc.userprofile;

/**
 * Compile-only signature of the car's UserProfileListener (automotive.jar, on the boot
 * classpath): never in hmgapi-hook.jar; the car's own class is used at run time. Only the
 * callbacks HMG-API overrides (hook.ProfileSwitch).
 */
public class UserProfileListener {
    public UserProfileListener() {}

    /** userId: 0 Guest, 1 Profile 1, 2 Profile 2 (UserProfileConstants.UserID) */
    public void onUserSwitched(int userId, boolean isDoneByReset) {}

    /** every responder answered, or the car stopped waiting (3 s) */
    public void onAppsUserSwitchingCompleted(int userId) {}
}
