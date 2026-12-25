import hmgapi.engine.Json;
import hmgapi.engine.Signing;

import java.io.File;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.security.KeyFactory;
import java.security.Signature;
import java.security.spec.X509EncodedKeySpec;
import java.util.ArrayList;
import java.util.Base64;
import java.util.List;
import java.util.Map;

/**
 * A mod's move to a new author key, checked for tools/catalog.py (host only, nothing of it ships):
 *   java -cp <engine classes> tools/catalog-handover.java <mod folder> <earlier key's uuid> [<replaced id>]
 * exits 0 when the folder verifies and its key-handover.json leads from that key to the one it is
 * signed with, for the mod's id or, given one, for the id of a mod it replaces.
 *
 * HMG-API 2.0's engine does the same (Signing handover-check), and head units follow handovers from 2.0
 * on; 1.x's engine doesn't, so it is here. When release/2.0 is merged into main, catalog.py's handover()
 * uses the engine's and this file goes.
 *
 * key-handover.json: {"format": 1, "steps": [{"id", "from", "from_key": <base64 X.509 public key>, "to",
 * "signature"}, ...]}, each signature the from key's SHA256withECDSA over text(id, from, to).
 */
class CatalogHandover {
    public static void main(String[] a) {
        if (a.length < 2) {
            System.err.println("usage: catalog-handover.java <mod folder> <earlier key's uuid> [<replaced id>]");
            System.exit(2);
        }
        File mod = new File(a[0]);
        Signing.Result r = Signing.verify(mod, null);
        String id = a.length > 2 ? a[2] : r.id;
        String why = r.ok ? chain(new File(mod, "key-handover.json"), id, a[1], r.uuid) : r.error;
        System.out.println(why == null ? "ok: " + r.id + " " + r.version + " key " + a[1] + " to " + r.uuid
                + (id.equals(r.id) ? "" : " (for " + id + ")") : "FAILED: " + why);
        System.exit(why == null ? 0 : 1);
    }

    static String text(String id, String from, String to) {
        return "HMG-API key handover\nid " + id + "\nfrom " + from + "\nto " + to + "\n";
    }

    static byte[] unb64(Object s) { return Base64.getDecoder().decode(String.valueOf(s).replaceAll("[^A-Za-z0-9+/]", "")); }

    /** null when f's steps lead from key from to key to for mod id, each signed by the key it leaves; else why not */
    static String chain(File f, String id, String from, String to) {
        String name = f.getName();
        try {
            if (!f.isFile()) return "no " + name;
            Object st = Json.object(new String(Files.readAllBytes(f.toPath()), StandardCharsets.UTF_8)).get("steps");
            List<?> steps = st instanceof List ? (List<?>) st : new ArrayList<Object>();
            String cur = from.toLowerCase();
            for (int hops = 0; hops < 16 && !cur.equalsIgnoreCase(to); hops++) {
                Map<?, ?> next = null;   // the step from cur for id; else any from cur (to say why not)
                for (Object o : steps) {
                    if (!(o instanceof Map) || !cur.equals(((Map<?, ?>) o).get("from"))) continue;
                    if (next == null || !id.equals(next.get("id"))) next = (Map<?, ?>) o;
                }
                if (next == null) return name + " has no step from key " + cur;
                if (!id.equals(next.get("id"))) return name + ": the step from " + cur + " is for " + next.get("id") + ", not " + id;
                byte[] key = unb64(next.get("from_key"));
                if (!cur.equals(Signing.uuid(key))) return name + ": the step from " + cur + " carries another key";
                String nx = String.valueOf(next.get("to"));
                Signature s = Signature.getInstance("SHA256withECDSA");
                s.initVerify(KeyFactory.getInstance("EC").generatePublic(new X509EncodedKeySpec(key)));
                s.update(text(id, cur, nx).getBytes(StandardCharsets.UTF_8));
                if (!s.verify(unb64(next.get("signature")))) return name + ": the step from " + cur + " isn't signed by that key";
                cur = nx.toLowerCase();
            }
            return cur.equalsIgnoreCase(to) ? null : name + " doesn't lead to key " + to;
        } catch (Exception x) {
            return name + ": " + x;
        }
    }
}
