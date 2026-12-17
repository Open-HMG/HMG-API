package hmgapi.hook;

/**
 * Base class for a mod's hook code (the "entry" named in its mod.json).
 * HMG-API loads the mod's hooks.jar in the zygote and creates one instance.
 * Like an Xposed module: hook framework classes in {@link #zygoteInit}, and an
 * app's own classes in {@link #appLoaded} once its class loader exists.
 * Exceptions are caught and logged with the mod's id; they don't affect other mods.
 */
public abstract class ModEntry {
    /** Once, in the zygote, before any app starts. */
    public void zygoteInit(ModContext mod) throws Throwable {}

    /** In each app process, after its Application is created. */
    public void appLoaded(ModContext mod, LoadedApp app) throws Throwable {}

    /**
     * The owner changed this mod's settings (mod.setting() has the new values), in each
     * running app process. Without this, a setting change applies at the next start.
     */
    public void onSettingsChanged(ModContext mod) throws Throwable {}

    /** The mod was turned on or off while apps run (its hooks already pass through while off). */
    public void onEnabled(ModContext mod, boolean enabled) throws Throwable {}

    /**
     * The car's driver profile changed (mod.profile(): ModContext.GUEST, PROFILE_1, PROFILE_2),
     * in each running app process. Settings with "scope": "profile" already have the new
     * profile's values (onSettingsChanged came first if any changed). NO_PROFILES: the car
     * hasn't said a profile since it started, so per-profile settings are one value for everyone.
     */
    public void onProfileChanged(ModContext mod, int profile) throws Throwable {}

    /**
     * The car logged Guest off and put Guest's own settings back to defaults; HMG-API did the
     * same with this mod's Guest values (logged as "profile: Guest logged off"). If Guest is the
     * profile now, mod.setting() already has the defaults. Drop anything of your own that
     * belongs to Guest (files, caches) here.
     */
    public void onGuestCleared(ModContext mod) throws Throwable {}

    /**
     * The car copied Guest's settings to Profile 1 (the owner saved Guest as a profile); HMG-API
     * copied this mod's Guest values to Profile 1 too (logged as "profile: Guest copied to
     * Profile 1"). Copy anything of your own that belongs to Guest here.
     */
    public void onGuestCopiedToProfile1(ModContext mod) throws Throwable {}
}
