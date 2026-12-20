import { api, cors, identity, project, reply } from "../_shared/firebase.ts";
import { importPKCS8, SignJWT } from "npm:jose@6.1.3";
const url = Deno.env.get("SUPABASE_URL");
const post = (cmd: object) => api("/rest/v1/rpc/mobile_push", "POST", { cmd });
let cached = "", expires = 0;
async function access() {
  if (cached && expires > Date.now()) return cached;
  const c = JSON.parse(atob(Deno.env.get("XCH_FCM_CREDENTIAL") ?? ""));
  if (
    c.project_id !== project ||
    c.client_email !== "xch-push-sender@" + project + ".iam.gserviceaccount.com"
  ) throw Error("sender mismatch");
  const endpoint = "https://oauth2.googleapis.com/token";
  const assertion = await new SignJWT({
    scope: "https://www.googleapis.com/auth/firebase.messaging",
  })
    .setIssuer(c.client_email).setAudience(endpoint).setProtectedHeader({
      alg: "RS256",
      kid: c.private_key_id,
    }).setIssuedAt().setExpirationTime("10m").sign(
      await importPKCS8(c.private_key, "RS256"),
    );
  const r = await fetch(endpoint, {
    method: "POST",
    redirect: "error",
    body: new URLSearchParams({
      grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
      assertion,
    }),
    signal: AbortSignal.timeout(5000),
  });
  if (!r.ok) throw Error("OAuth unavailable");
  const result = await r.json();
  if (!result.access_token) throw Error("OAuth failed");
  expires = Date.now() + Math.min(3000, result.expires_in - 90) * 1000;
  return cached = result.access_token;
}
export function parseDraft(b: any) {
  if (
    typeof b?.id !== "string" || !/^[0-9a-f]{32}$/.test(b.id) ||
    typeof b.all !== "boolean" || !Array.isArray(b.emails) ||
    b.emails.length > 25 || b.all !== (b.emails.length === 0) ||
    b.emails.some((e: any) =>
      typeof e !== "string" || e.length > 254 ||
      !/^\S+@[^@\s]+\.[^@\s]+$/.test(e)
    )
  ) return;
  if (
    typeof b.title !== "string" || typeof b.body !== "string" ||
    !b.title.trim() || !b.body.trim() || b.title.length > 70 ||
    b.body.length > 300
  ) return;
  return {
    title: b.title.trim(),
    body: b.body.trim(),
    audience: b.all ? "all" : "emails",
    emails: [...new Set<string>(b.emails.map((e: string) => e.toLowerCase()))]
      .sort(),
  };
}
type Device = { uid: string; id: number; token: string };
export async function send(
  device: Device,
  data: Record<string, string>,
  bearer: string,
  validate = false,
) {
  const r = await fetch(
    "https://fcm.googleapis.com/v1/projects/" + project + "/messages:send",
    {
      method: "POST",
      redirect: "error",
      signal: AbortSignal.timeout(6500),
      headers: {
        Authorization: "Bearer " + bearer,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({
        validate_only: validate,
        message: {
          token: device.token,
          data: { ...data, uid: device.uid },
          android: { priority: "high", ttl: "86400s" },
        },
      }),
    },
  );
  const result = await r.json();
  if (r.ok && result.name) return "accepted";
  if (result.error?.details?.some((d: any) => d.errorCode === "UNREGISTERED")) {
    return "expired";
  }
  if (r.status === 401) expires = 0;
  return r.status >= 500 || [401, 403, 429].includes(r.status)
    ? "retry"
    : "failed";
}
export async function handler(req: Request) {
  if (req.method === "OPTIONS") return new Response(null, { headers: cors });
  if (req.method !== "POST") return reply(405);
  const actor = await identity(req);
  if (!actor) return reply(401);
  const raw = await req.text();
  if (raw.length > 10000) return reply(413);
  let b;
  try {
    b = JSON.parse(raw);
  } catch {
    return reply(400);
  }
  const { uid, email, verified, token } = actor;
  try {
    if (b?.action === "register") {
      if (
        typeof b.token !== "string" ||
        !/^[-a-zA-Z0-9_:]{32,4096}$/.test(b.token)
      ) return reply(400);
      return reply(
        200,
        await post({
          op: "register",
          uid,
          token: b.token,
          address: verified ? email.toLowerCase() : null,
        }),
      );
    }
    let job, draft;
    if (b?.action === "exchange") {
      if (typeof b.id !== "string" || !/^[a-f0-9-]{36}$/.test(b.id)) {
        return reply(400);
      }
      const row = await fetch(
        "https://firestore.googleapis.com/v1/projects/" + project +
          "/databases/(default)/documents/skill_exchanges/" + b.id,
        {
          headers: { Authorization: "Bearer " + token },
          signal: AbortSignal.timeout(5000),
          redirect: "error",
        },
      );
      if (!row.ok) return reply(403);
      const doc = await row.json(),
        f = doc.fields,
        target = f?.teacherId?.stringValue;
      if (
        f?.requesterId?.stringValue !== uid ||
        f?.status?.stringValue !== "pending" || !target || target === uid ||
        !(Date.parse(doc.createTime) > Date.now() - 600000)
      ) return reply(403);
      job = "exchange_" + b.id;
      draft = {
        title: "New exchange request",
        body: "Open XchangeHub to review your new skill exchange request.",
        audience: "exchange",
        target,
      };
    } else {
      if (b?.action !== "announce") return reply(400);
      if (!verified) return reply(403);
      draft = parseDraft(b);
      if (!draft) return reply(400);
      const gate = await fetch(url + "/functions/v1/staff", {
        method: "POST",
        headers: {
          Authorization: "Bearer " + token,
          "content-type": "application/json",
        },
        body: JSON.stringify({ action: "access" }),
        redirect: "error",
        signal: AbortSignal.timeout(6000),
      });
      if (gate.status >= 500) return reply(503);
      if (!gate.ok || (await gate.json()).access !== "admin") return reply(403);
      job = uid + "_" + b.id;
    }
    const fingerprint = Array.from(
      new Uint8Array(
        await crypto.subtle.digest(
          "SHA-256",
          new TextEncoder().encode(JSON.stringify(draft)),
        ),
      ),
    ).join(".");
    const bearer = await access();
    const claim = await post({ op: "claim", job, uid, fingerprint, ...draft });
    if (claim.empty) return reply(422);
    if (claim.conflict) return reply(409);
    if (claim.limited) return reply(429);
    if (claim.busy) return reply(425);
    if (!claim.page) return reply(200, claim);
    const done: number[] = [], expired: number[] = [];
    let accepted = 0;
    for (let i = 0; i < claim.page.length; i += 10) {
      await Promise.all(
        claim.page.slice(i, i + 10).map(async (d: Device) => {
          const state = await send(d, {
            event: job,
            title: draft.title,
            body: draft.body,
          }, bearer).catch(() => "retry");
          if (state === "retry") return;
          done.push(d.id);
          if (state === "accepted") accepted++;
          if (state === "expired") expired.push(d.id);
        }),
      );
    }
    const result = await post({
      op: "finish",
      job,
      uid,
      lease: claim.lease,
      done,
      expired,
      accepted,
      failed: done.length - accepted,
    });
    if (result.conflict) return reply(409);
    if (done.length < claim.page.length) return reply(503);
    return reply(200, result);
  } catch {
    return reply(503);
  }
}
if (import.meta.main) Deno.serve(handler);
