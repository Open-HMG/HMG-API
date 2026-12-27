package hmgapi.engine;

import java.io.File;
import java.io.IOException;
import java.io.RandomAccessFile;
import java.util.ArrayDeque;
import java.util.ArrayList;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;

/**
 * The libraries Android can't start without (#629): what the programs init starts, the
 * zygote and system_server link or load, and what those link in turn. Two lists together:
 * LINKED, read once from a stock build, and linked(), read from this unit's own files when
 * a mod changes a stock library, so other firmware is covered too. A damaged library
 * only shortens the second list.
 *
 * BootLibs <mod folder> says what Engine.guard() would refuse in a mod's patches.json, for
 * the catalogue (tools/catalog.py): "refused  <why>" and "warning  <why>" lines. It has no
 * unit to read, so it knows the fixed lists only.
 */
final class BootLibs {
    private BootLibs() {}

    /** The fixed list: the US EV6's 260903 build (lib<name>.so; those Engine.CRITICAL has aren't repeated). */
    static final String LINKED =
        "ETC1 GLES_trace GLESv1_CM HDCP2api LLVM OMX.TCC.VPUDec OMX.TCC.VPUEnc OMX.TCC.base OpenSLES RS RScpp "
        + "TCCInterSubtitle TCC_CDK_LIB TCC_CDK_WRAPPER TCCsubtitle android android_servers androidfw audioflinger "
        + "audioutils autoframework_jni avnspdifsound bcc bcinfo btsound ca_interface camera_client camera_metadata "
        + "cameraservice check_androidreset common_time_client connectivitymanager corkscrew cryptfs_ca diskconfig "
        + "drmframework drmframework_jni effects exif ext2_blkid ext2_com_err ext2_e2p ext2_profile ext2_quota "
        + "ext2_uuid ext2fs ext4_utils ft2 gabi++ gccdemangle glib hardware_legacy harfbuzz_ng hwui input "
        + "inputservice ion javacore javacrypto jnigraphics jpeg keystore_binder logwrap mdnssd media media_jni "
        + "medialogservice mediaplayerservice memtrack mtp nbaio netutils pixelflinger pmap png power powermanager "
        + "rearcamera_client rearcameraservice rs_jni sensorservice skia softkeymaster sonivox soundpool sparse "
        + "spdifsound speexresampler stagefright stagefright_amrnb_common stagefright_enc_common "
        + "stagefright_foundation stagefright_httplive stagefright_omx stagefright_wfd stagefright_yuv stlport "
        + "surfaceflinger suspend sync sysutils tcc.video.call.direct.interface teec tinyalsa tsm_ask_server "
        + "tsm_securestorage usbhost voipsound vorbisidec webviewchromium webviewchromium_plat_support wilhelm "
        + "wpa_client";

    /** The programs that must run for Android to come up (app_process: the stock one, wherever HMG-API's wrapper keeps it). */
    static final String[] PROGRAMS = { "app_process", "app_process.real", "app_process.hmgapi-stock", "servicemanager",
        "surfaceflinger", "vold", "netd", "mediaserver", "installd", "dexopt", "e2fsck", "sh", "mksh", "toolbox", "logwrapper" };
    /**
     * Libraries loaded by name, which no program links: Dalvik's and system_server's own, those of the
     * classes the zygote preloads (javacrypto also checks every app's signature), and the boot class
     * path's Mobis half.
     */
    static final String[] LOADED = { "dvm", "javacore", "android_runtime", "android_servers", "javacrypto", "media_jni", "soundpool",
        "drmframework_jni", "rs_jni", "webviewchromium", "webviewchromium_plat_support", "autoframework_jni" };
    /** Where Android looks for a library, in its order (init's LD_LIBRARY_PATH). */
    static final String[] LIB_DIRS = { "/system/vendor/lib/", "/system/lib/" };

    static final Set<String> FIXED = new HashSet<String>();
    static {
        for (String n : LINKED.split(" ")) FIXED.add("/system/lib/lib" + n + ".so");
    }

    /** The boot-critical libraries of the unit under root, as /system/lib paths, from what its files link now. */
    static Set<String> linked(String root) {
        Set<String> found = new HashSet<String>();
        ArrayDeque<File> todo = new ArrayDeque<File>();
        for (String p : PROGRAMS) todo.add(new File(root + "/system/bin/" + p));
        for (String n : LOADED) add("lib" + n + ".so", root, found, todo);
        for (String d : LIB_DIRS) {
            for (String sub : new String[] { "hw", "egl" }) {   // critical as whole folders: only what they link
                File[] fs = new File(root + d + sub).listFiles();
                if (fs != null) for (File f : fs) todo.add(f);
            }
        }
        while (!todo.isEmpty()) for (String n : needed(todo.remove())) add(n, root, found, todo);
        return found;
    }

    private static void add(String name, String root, Set<String> found, ArrayDeque<File> todo) {
        if (name.indexOf('/') >= 0 || !found.add("/system/lib/" + name)) return;
        for (String d : LIB_DIRS) {
            File f = new File(root + d + name);
            if (!f.isFile()) continue;
            todo.add(f);
            return;
        }
        found.remove("/system/lib/" + name);   // not on this unit, so it starts without it
    }

    /** The libraries an ELF file links (DT_NEEDED). Reads only its headers; none for a file that isn't one, or is damaged. */
    static List<String> needed(File f) {
        List<String> out = new ArrayList<String>();
        if (!f.isFile()) return out;
        try {
            RandomAccessFile r = new RandomAccessFile(f, "r");
            try {
                byte[] h = read(r, 0, 0x34);
                if (h[0] != 0x7f || h[1] != 'E' || h[2] != 'L' || h[3] != 'F' || h[4] != 1 || h[5] != 1) return out;
                int phnum = SiteFind.u16(h, 0x2c);
                byte[] ph = read(r, SiteFind.u32(h, 0x1c), 32 * phnum);
                byte[] dyn = null;
                for (int p = 0; p < ph.length; p += 32) {   // PT_DYNAMIC
                    if (SiteFind.u32(ph, p) == 2) dyn = read(r, SiteFind.u32(ph, p + 4), Math.min(SiteFind.u32(ph, p + 16), 1 << 16));
                }
                if (dyn == null) return out;
                long strings = -1;
                for (int i = 0; i + 8 <= dyn.length && SiteFind.u32(dyn, i) != 0; i += 8) {   // DT_STRTAB: an address, to a file offset
                    if (SiteFind.u32(dyn, i) != 5) continue;
                    long va = SiteFind.u32(dyn, i + 4) & 0xffffffffL;
                    for (int p = 0; p < ph.length; p += 32) {   // PT_LOAD
                        long v = SiteFind.u32(ph, p + 8) & 0xffffffffL, size = SiteFind.u32(ph, p + 16) & 0xffffffffL;
                        if (SiteFind.u32(ph, p) == 1 && va >= v && va < v + size) strings = va - v + (SiteFind.u32(ph, p + 4) & 0xffffffffL);
                    }
                }
                if (strings < 0) return out;
                for (int i = 0; i + 8 <= dyn.length && SiteFind.u32(dyn, i) != 0; i += 8) {   // DT_NEEDED
                    if (SiteFind.u32(dyn, i) != 1) continue;
                    long at = strings + (SiteFind.u32(dyn, i + 4) & 0xffffffffL);
                    if (at < r.length()) out.add(SiteFind.cstr(read(r, at, (int) Math.min(128, r.length() - at)), 0));
                }
            } finally {
                r.close();
            }
        } catch (IOException e) {
            return out;   // cut short: what was read so far
        } catch (RuntimeException e) {
            return out;   // a damaged header
        }
        return out;
    }

    private static byte[] read(RandomAccessFile r, long at, int len) throws IOException {
        byte[] b = new byte[len];
        r.seek(at);
        r.readFully(b);
        return b;
    }

    // ---- a mod's patches.json, off the unit (the catalogue)

    @SuppressWarnings("unchecked")
    static int check(File mod) throws Exception {
        File pj = new File(mod, "patches.json");
        if (!pj.isFile()) return 0;
        Engine e = new Engine();
        Engine.Mod m = new Engine.Mod();
        m.id = String.valueOf(Json.object(Engine.read(new File(mod, "mod.json"))).get("id"));
        m.dir = mod;
        Map<String, Engine.Target> targets = new LinkedHashMap<String, Engine.Target>();
        Object list = Json.object(Engine.read(pj)).get("changes");
        if (list instanceof List) {
            for (Object o : (List<Object>) list) {
                Engine.Ch ch = new Engine.Ch();
                ch.mod = m;
                ch.c = (Map<String, Object>) o;
                ch.type = String.valueOf(ch.c.get("type"));
                if ("bind".equals(ch.type)) {
                    String target = String.valueOf(ch.c.get("target"));
                    String why = e.bindRefused("/data/hmgapi/mods/" + m.id + "/" + ch.c.get("src"), target, String.valueOf(ch.c.get("service")));
                    if (why != null) e.problems.add("bind " + target + ": " + why);
                }
                Object path = ch.c.get("path");
                if (path == null) continue;   // bind, prop, setting
                String p = String.valueOf(path).replace("{onebin}", "onebin");
                Engine.Target t = targets.get(p);
                if (t == null) targets.put(p, t = new Engine.Target());
                t.path = p;
                t.changes.add(ch);
                t.mods.add(m.id);
            }
        }
        for (Engine.Target t : targets.values()) {
            String why = Engine.systemPath(t.path) ? e.guard(t, null) : t.path + ": isn't a plain /system file path";
            if (why != null) e.problems.add(why);
        }
        for (String w : e.out) System.out.println("warning  " + w.replaceFirst("^WARNING: ", ""));
        for (String p : e.problems) System.out.println("refused  " + p);
        return e.problems.isEmpty() ? 0 : 3;
    }

    public static void main(String[] args) throws Exception {
        if (args.length != 1) {
            System.err.println("usage: BootLibs <mod folder>");
            System.exit(2);
        }
        System.exit(check(new File(args[0])));
    }
}
