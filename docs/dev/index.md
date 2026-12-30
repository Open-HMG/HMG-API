# Developing for HMG-API

HMG-API is a declarative mod platform for **Gen5W** navigation head units (Telechips `TCC803x` / `TCC897x`, Android 4.4.2 KitKat, Dalvik runtime, ARMv7).

A mod is a folder containing a **`mod.json`** manifest, signed with your author key. Everything your mod does — hooks, apps, launcher tiles, background services, buttons, vehicle commands, network rules, and file edits — is declared in `mod.json`, previewed to the owner in the plan before applying, coordinated cleanly with other mods, and undone byte-for-byte when removed.

---

## Platform Architecture

| Component | Path in Core | Role |
|---|---|---|
| **Root Daemon (`hmgapid`)** | `core/hmgapid/` | Freestanding static ARM daemon & CLI over abstract socket `@hmgapid`. Enforces per-UID access control so mod apps and services never need raw root. |
| **Zygote Wrapper** | `core/zygote/` | Wraps `/system/bin/app_process` (keeping stock as `app_process.hmgapi-stock`). Preloads the hook loader into Dalvik and enforces the self-healing boot guard. |
| **Native Hook Loader** | `core/loader/` | `libhmgapi_hook.so`: interposes `JNI_CreateJavaVM`, injects `hmgapi-hook.jar` before `ZygoteInit.main`, and provides Xposed-style Dalvik method hooking. |
| **Hook Runtime** | `core/runtime/` | `hmgapi-hook.jar`: `ModEntry`, `ModContext`, `LoadedApp`, `Points`, launcher/★-key extensions, and the declarative engine (`hmgapi.engine.*`). |
| **Client Library** | `core/client/` | `hmgapi-client.jar`: lightweight library bundled into your mod's own APK/services to talk to `hmgapid` (settings, profiles, services, vehicle readings/commands, USB folders, BLE). |
| **Hook Maps** | `core/hookpoints/`, `maps/` | **641 stable hook points** mapped across **55 car system builds** ([Hook points](../hook-points.md)) so your mod hooks by stable name instead of per-firmware obfuscated symbols. |

---

## Anatomy of a Mod

Most mods live in their own GitHub repository using the [HMG-API Mod SDK](sdk.md):

```text
my-mod-repo/
├── hmgapi-sdk.json          # Pins the HMG-API Mod SDK version + SHA-256
├── .github/workflows/
│   └── ci.yml               # Calls Open-HMG/HMG-API/.github/workflows/mod.yml
└── my-mod/                  # Folder named after your mod id
    ├── mod.json             # Declarative manifest (see mod-reference.md)
    ├── settings.json        # Settings Schema v2 (see settings.md)
    ├── src/                 # Java sources compiled into hooks.jar (Dalvik hooks)
    ├── app/                 # Optional Android 4.4 APK (UI / widgets / receivers)
    ├── svc/                 # Optional background service scripts or jars
    ├── recipes/             # Optional in-memory native recipes (.recipe / .sites)
    └── test.sh              # Off-car tests using $HMGAPI_SDK/test/lib.sh
```

> [!TIP]
> You don't have to assemble this layout by hand. Run `$HMGAPI_SDK/bin/hmgapi-mod new my-mod --name "My Mod"` to scaffold the entire repo, `mod.json`, entry class, `test.sh`, and CI workflow in one command. See [Using the Mod SDK](sdk.md).

---

## Writing Dalvik Hooks (`ModEntry`)

Hooks run inside target Android app processes using `hmgapi.hook.ModEntry`:

```java
package example.hello;

import hmgapi.hook.LoadedApp;
import hmgapi.hook.MethodHook;
import hmgapi.hook.ModContext;
import hmgapi.hook.ModEntry;
import hmgapi.hook.Points;

public final class Hello extends ModEntry {
    @Override
    public void zygoteInit(ModContext mod) {
        mod.log("zygote: " + mod.settingString("greeting", "hello") + " (v" + mod.version + ")");
    }

    @Override
    public void appLoaded(ModContext mod, LoadedApp app) {
        if ("com.android.launcher3".equals(app.packageName)) {
            mod.log("launcher started, profile=" + mod.profile());
        }
    }
}
```

### Hooking by Stable Point Name

Never hardcode obfuscated class or method names from one car's firmware. Instead, declare the hook points you use in `mod.json` under `"hooks": { "points": [...] }` and hook them through `ModContext` and `Points`:

```java
// Hook a mapped method point:
mod.hook(app.classLoader, "framework.navigation_cluster.update_tbt_info", new MethodHook() {
    @Override
    protected void before(Call call) {
        // Inspect or adjust call.args, or call.setResult(...)
    }
});

// Call or inspect mapped classes/fields/methods dynamically:
if (Points.has("some.optional.point")) {
    Object value = Points.get(targetObj, "some.optional.point");
}
```

Browse all 641 hook points in [Hook points](../hook-points.md), full manifest details in [mod.json reference](../mod-reference.md), and settings/driver profile details in [Settings](../settings.md).

---

## Talking to HMG-API From Your App or Service (`hmgapi-client.jar`)

Bundle `hmgapi-client.jar` (included in the SDK under `lib/`) inside your mod's APK or Java service to access HMG-API without needing root:

```java
import hmgapi.client.HmgApi;
import org.json.JSONObject;
import java.util.Map;

HmgApi api = HmgApi.connect();
if (api.available()) {
    int profile = api.profile(); // GUEST=0, PROFILE_1=1, PROFILE_2=2, NO_PROFILES=-2

    JSONObject settings = api.settings();
    settings.put("volume", 14);
    api.saveSettings(settings);

    Map<String, String> readings = api.vehicle("battery12v.soc", "gear.park", "hv.soc");
    api.command("seat_heat", "driver", "medium");

    api.restartService("engine");
    String log = api.serviceLog("engine");

    boolean onHomeWifi = HmgApi.homeWifiUp();
    HmgApi.toast(context, "Saved!");
}
```

`hmgapid` identifies your app by UID (and your service by session), so calls are scoped strictly to your own mod and its declared permissions.

### Broadcasts Your App Can Listen For

- `HmgApi.ACTION_STATE_CHANGED` (`hmgapi.intent.action.STATE_CHANGED`) — settings or active driver profile changed.
- `HmgApi.ACTION_USB_FOLDER` (`hmgapi.intent.action.USB_FOLDER`) — USB stick containing a declared `"usb"` folder mounted/unmounted.
- `HmgApi.ACTION_PROJECTION` (`hmgapi.intent.action.PROJECTION`) — Android Auto connection, focus, guidance, and navigation messages.
- `HmgApi.ACTION_CAR_EVENT` (`hmgapi.intent.action.CAR_EVENT`) — `parked`, `unparked`, `shutdown`, and `wake` events.

---

## Head Unit Shell & Environment Constraints

Gen5W runs **Android 4.4.2 (API 19)** with **mksh** and a minimal Android toolbox:

- **No GNU coreutils or BusyBox:** There is **no `sed`, `awk`, `tr`, `cut`, `head`, or `tail`** on the head unit. Write pure `mksh` shell loops or Java/native helpers instead.
- **Always run `hmgapi-mod check`** (or `bin/check-scripts.sh`): It statically checks every script in your mod against `unit-commands.txt`.
- **Java bytecode target:** Compile hooks and APKs with JDK 17 targeting `--min-api 19` via Android `d8` (`build-mod.sh` handles this automatically).
- **Logcat buffer is tiny (~10 seconds):** Log through `mod.log(...)` and inspect with `hmgapi-mod logs <id>`.
- **No manufacturer binaries in git:** Never commit stock APKs, `.odex`, `.so`, or OEM resources.

---

## Porting an Existing Gen5W or NEMESIS Package

Already have a Gen5W mod or NEMESIS package? Draft a starter `mod.json` automatically:

```sh
$HMGAPI_SDK/bin/mod-draft.py path/to/your/package --out my-mod
```

`mod-draft.py` reads your `NEMESIS.data` and scripts, generates `my-mod/mod.json` and `my-mod/DRAFT-NOTES.txt`, and copies your files unchanged.

---

## Reference Examples in the Ecosystem

| Repository | Great Example Of |
|---|---|
| [`HMG-API/mods/examples`](https://github.com/Open-HMG/HMG-API/tree/release/2.0/mods/examples) | Minimal `hello` hook, `hello-service`, `side-panel` split-screen widget, `hello-api` inter-mod API, `car-check` buttons/events |
| [`hmgapi-wireless-cp-aa`](../mods/wireless-carplay-aa.md) | Multi-car `system` lists, Wi-Fi hotspot & firewall rules, CarPlay/AA hooks, inter-mod contracts |
| [`projection-ev-routing`](../mods/projection-ev-routing.md) | Dual-variant builds (`egmp-aa-ev` + standalone), `native` & `native_sites` recipes, USB folder logging, vehicle commands |
| [`projection-tbt`](../mods/projection-tbt.md) | Instrument cluster & AR HUD turn-by-turn hooks, `conflicts`, settings import from another mod |
| [`hmgapi-car-sound`](../mods/car-sound.md) | Background Java service (`engine.jar`), Android 4.4 APK UI, audio effects, vehicle speed/amplifier integration |
