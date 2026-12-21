import { observe } from "../_shared/operations.ts";
import { suspension } from "../_shared/study.ts";
import { project } from "../_shared/firebase.ts";
import { api, cors, identity, reply, type Row } from "../_shared/firebase.ts";
const allowed = ["display_name", "bio", "avatar_path", "teaches", "learns"];
export function valid(p: Row) {
  return Object.keys(p).every((k) => {
    if (!allowed.includes(k)) return false;
    const v = p[k];
    if (k === "teaches" || k === "learns") {
      return Array.isArray(v) && v.length <= 100 &&
        v.every((s) => typeof s === "string" && s.length <= 150);
    }
    if (k === "display_name") {
      return typeof v === "string" && v.trim().length > 0 && v.length <= 200;
    }
    return v === null || typeof v === "string" && v.length <= 4096;
  });
}
export async function handler(req: Request) {
  const start = performance.now();
  if (req.method === "OPTIONS") return new Response(null, { headers: cors });
  if (req.method !== "POST") return reply(405);
  const user = await identity(req);
  if (!user) return reply(401);
  return observe("Profile", start, async () => {
    const { uid, email } = user;
    const text = await req.text();
    if (text.length > 32768) return reply(413);
    let patch: Row;
    try {
      patch = JSON.parse(text);
      if (
        !patch || typeof patch !== "object" || Array.isArray(patch) ||
        !valid(patch)
      ) return reply(400);
    } catch {
      return reply(400);
    }
    try {
      const [link] = await api(
        "/rest/v1/identity_map?select=user_id&firebase_uid=eq." + uid,
      );
      let id = link?.user_id;
      if (id && await suspension(id)) return reply(423);
      if (!id) {
        // Never link by email. Existing or conflicting addresses fail closed.
        if (!patch.display_name) return reply(404);
        const account = await api("/auth/v1/admin/users", "POST", {
          email,
          password: crypto.randomUUID() + "Aa1!",
          email_confirm: false,
          app_metadata: { firebase_project: project, firebase_uid: uid },
        });
        id = account.id;
        await api("/rest/v1/profiles", "POST", { ...patch, id });
        await api("/rest/v1/identity_map", "POST", {
          user_id: id,
          firebase_uid: uid,
        });
      }
      const path = "/rest/v1/profiles?id=eq." + id + "&select=" +
        allowed.join(",");
      const [profile] = link && Object.keys(patch).length
        ? await api(path, "PATCH", patch)
        : await api(path);
      if (!profile) return reply(404);
      return reply(200, { uid, profile });
    } catch {
      return reply(503);
    }
  });
}
if (import.meta.main) Deno.serve(handler);
