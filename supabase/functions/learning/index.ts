import { groupEvent } from "../_shared/group_events.ts";
import { observe, service } from "../_shared/operations.ts";
import { mentor, quiz, rewards } from "../_shared/coach.ts";
import { enabled, isolated, purchase } from "../_shared/payments.ts";
import { suspension, tools } from "../_shared/study.ts";
import { api, cors, identity, project, reply } from "../_shared/firebase.ts";
import agora from "npm:agora-token@2.0.7";
const hash = async (s: string) =>
  Array.from(
    new Uint8Array(
      await crypto.subtle.digest("SHA-256", new TextEncoder().encode(s)),
    ),
    (n) => n.toString(16).padStart(2, "0"),
  ).join("");
export function roomKey(kind: string, id: string, f: any, uid: string) {
  const a = f?.requesterId?.stringValue,
    b = f?.teacherId?.stringValue,
    status = f?.status?.stringValue;
  if (
    kind === "exchange" && a && b && a !== b && (uid === a || uid === b) &&
    ["accepted", "inProgress"].includes(status)
  ) return JSON.stringify([kind, id, a, b]);
  if (
    kind === "batch" && ["open", "ongoing", "closed"].includes(status) &&
    f.tutorId?.stringValue &&
    (f.tutorId.stringValue === uid ||
      f.enrolledStudentIds?.arrayValue?.values?.some((v: any) =>
        v.stringValue === uid
      ))
  ) return JSON.stringify([kind, id, f.tutorId.stringValue]);
  return null;
}
async function video(
  id: string,
  kind: string,
  user: string,
  uid: string,
  token: string,
  body: Record<string, unknown>,
) {
  if (kind === "event" || kind === "mentor") {
    if (
      typeof id !== "string" ||
      !/^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$/i.test(id)
    ) return reply(400);
    const access = await api("/rest/v1/rpc/session_access", "POST", {
      actor: user,
      item: id,
      category: kind,
    });
    if (!access) return reply(403);
    const ttl = Math.min(120, access.expires - Math.floor(Date.now() / 1000));
    if (ttl < 1) return reply(403);
    const channel = (await hash("listing:" + id.toLowerCase())).slice(0, 40);
    const rtcUid = parseInt((await hash(user)).slice(0, 8), 16) || 1;
    const appId = Deno.env.get("AGORA_APP_ID")!,
      cert = Deno.env.get("AGORA_APP_CERTIFICATE")!;
    if (![appId, cert].every((s) => /^[a-f0-9]{32}$/i.test(s))) {
      return reply(502);
    }
    const role = access.host || kind === "mentor"
      ? agora.RtcRole.PUBLISHER
      : agora.RtcRole.SUBSCRIBER;
    const token = agora.RtcTokenBuilder.buildTokenWithUid(
      appId,
      cert,
      channel,
      rtcUid,
      role,
      ttl,
      ttl,
    );
    if (!token) return reply(502);
    return reply(200, {
      appId,
      rtcUid,
      channel,
      token,
      ttl,
      remaining: null,
      quality: "720p",
      live: kind === "event",
      host: access.host,
      mock: false,
    });
  }
  if (
    typeof id !== "string" || !/^[-\w]{1,100}$/.test(id) ||
    !["exchange", "batch"].includes(kind)
  ) return reply(400);
  const appId = Deno.env.get("AGORA_APP_ID")!,
    cert = Deno.env.get("AGORA_APP_CERTIFICATE")!;
  if (![appId, cert].every((s) => /^[a-f0-9]{32}$/i.test(s))) return reply(502);
  const collection = kind === "batch" ? "batches" : "skill_exchanges";
  const r = await fetch(
    "https://firestore.googleapis.com/v1/projects/" + project +
      "/databases/(default)/documents/" +
      collection + "/" + id,
    {
      headers: { Authorization: "Bearer " + token },
      signal: AbortSignal.timeout(7000),
    },
  );
  if (!r.ok) return reply([403, 404].includes(r.status) ? 403 : 502);
  const key = roomKey(kind, id, (await r.json()).fields, uid);
  if (!key) return reply(403);
  const channel = (await hash(key)).slice(0, 40),
    rtcUid = parseInt(
      (await hash(body.session ? user + ":" + body.session : user)).slice(
        0,
        8,
      ),
      16,
    ) || 1;
  const grant = await api("/rest/v1/rpc/reserve_firebase_video", "POST", {
    p_user: user,
    p_room: channel,
  });
  if (grant.status !== 200) return reply(grant.status);
  const ttl = Math.min(
    grant.ttl,
    grant.expires - Math.floor(Date.now() / 1000),
  );
  if (ttl <= 0) return reply(410);
  const signed = agora.RtcTokenBuilder.buildTokenWithUid(
    appId,
    cert,
    channel,
    rtcUid,
    agora.RtcRole.PUBLISHER,
    ttl,
    ttl,
  );
  if (!signed) return reply(502);
  if (kind === "exchange" && body.session) {
    await tools(user, {
      action: "presence",
      room: channel,
      session: body.session,
      rtc: rtcUid,
      consent: body.consent === true,
      expires: grant.expires,
    });
  }
  return reply(200, {
    appId,
    rtcUid,
    channel,
    token: signed,
    quality: grant.quality,
    remaining: grant.remaining,
    ttl,
    live: false,
    host: true,
    mock: false,
  });
}
export function quality(body: Record<string, unknown>) {
  const allowed: Record<string, number> = {
    joinMs: 60000,
    seconds: 86400,
    rejoins: 100,
    loss: 100,
    delay: 60000,
  };
  const stats: Record<string, unknown> = {
    joined: body.joined,
    sampled: body.sampled,
  };
  if (typeof body.joined !== "boolean" || typeof body.sampled !== "boolean") {
    return null;
  }
  for (const [k, max] of Object.entries(allowed)) {
    const v = body[k];
    if (typeof v !== "number" || !Number.isInteger(v) || v < 0 || v > max) {
      return null;
    }
    stats[k] = v;
  }
  return stats;
}
export async function handler(req: Request) {
  const start = performance.now();
  if (req.method === "OPTIONS") return new Response(null, { headers: cors });
  if (req.method === "GET") {
    const id = new URL(req.url).searchParams.get("event");
    if (!id || !/^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$/.test(id)) {
      return reply(400);
    }
    try {
      const [event] = await api(
        "/rest/v1/group_events?select=title,starts,mode,kind&state=eq.published&audience=eq.All&ends=gt.now&id=eq." + id,
      );
      return event ? reply(200, event) : reply(404);
    } catch {
      return reply(503);
    }
  }
  if (req.method !== "POST") return reply(405);
  const session = await identity(req);
  if (!session) return reply(401);
  const { uid, token } = session;
  const text = await req.text();
  if (text.length > 140000) return reply(413);
  let body;
  try {
    body = JSON.parse(text);
  } catch {
    return reply(400);
  }
  if (!body || typeof body.action !== "string") return reply(400);
  return observe(service(body.action, body.kind), start, async (sample) => {
    try {
      const [link] = await api(
        "/rest/v1/identity_map?select=user_id&firebase_uid=eq." + uid,
      );
      if (!link) return reply(409);
      const user = link.user_id;
      const own = (table: string, extra = "") =>
        api("/rest/v1/" + table + "?user_id=eq." + user + extra);
      if (await suspension(user)) return reply(423);
      if (body.action === "groupEvent") return await groupEvent(user, session, body);
      if (body.action === "callQuality") {
        const stats = quality(body);
        if (!stats) return reply(400);
        const result = await api("/rest/v1/rpc/ops_call", "POST", {
          actor: user,
          stats,
        });
        return reply(result.limited ? 429 : 200, result);
      }
      if (
        body.action === "checkout" &&
        await api("/rest/v1/rpc/ops_checkout", "POST", {}) !== true
      ) return reply(503);
      if (body.action === "mentor") return await mentor(user, body, sample);
      if (body.action === "dailyQuiz") return await quiz(user, body);
      if (body.action === "daily") {
        return reply(200, await rewards(user, "visit"));
      }
      if (
        ["peer", "report", "depart", "challenges", "attempt"].includes(
          body.action,
        )
      ) {
        if (
          body.audio !== undefined &&
          (typeof body.audio !== "string" || body.audio.length > 128000)
        ) return reply(400);
        const result = await tools(user, body);
        if (body.action === "peer" && result.peer) {
          await rewards(user, "exchange").catch(() => {});
        }
        if (result.blocked) return reply(423);
        if (result.missing) return reply(404);
        return reply(200, result);
      }
      if (body.action === "video") {
        return await video(body.id, body.kind, user, uid, token, body);
      }
      if (
        ["mySupport", "flagPost", "support", "network", "thread", "followUp"]
          .includes(
            body.action,
          )
      ) {
        if (
          body.offset !== undefined &&
          (!Number.isSafeInteger(body.offset) || body.offset < 0 ||
            body.offset > 1000000)
        ) return reply(400);
        if (
          body.id !== undefined &&
          (typeof body.id !== "string" ||
            !/^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$/i.test(body.id))
        ) return reply(400);
        if (
          body.message !== undefined &&
          (typeof body.message !== "string" || !body.message.trim() ||
            body.message.length > 1200)
        ) return reply(400);
        if (
          body.action === "followUp" && !Number.isSafeInteger(body.revision)
        ) {
          return reply(400);
        }
        const result = await api("/rest/v1/rpc/member_inbox", "POST", {
          actor: user,
          cmd: body,
        });
        if (result.denied) return reply(403);
        if (result.invalid) return reply(400);
        if (result.limited) return reply(429);
        if (result.missing) return reply(404);
        if (result.conflict) return reply(412);
        return reply(200, result);
      }
      const admin = isolated && enabled && session.verified &&
        (Deno.env.get("XCH_ADMIN_REQUIRE_TOTP") !== "true" || session.totp) &&
        session.email.toLowerCase() === "disabled-admin@example.invalid" &&
        ["account", "checkout", "syncPayment", "verifyPayment"].includes(
          body.action,
        ) &&
        (await api("/rest/v1/rpc/staff_console", "POST", {
            p_uid: uid,
            p_email: session.email,
            p_verified: true,
            p_command: { action: "access" },
          })).access === "admin";
      if (["checkout", "verifyPayment", "syncPayment"].includes(body.action)) {
        return await purchase(user, body, admin);
      }
      const [sub] = await own("subscriptions");
      const expires = sub ? Date.parse(sub.expires_at) : 0,
        premium = expires > Date.now();
      const day = new Date(Date.now() + 19800000).toISOString().slice(0, 10);
      if (body.action === "account") {
        const [plans, usage, items, paths, materials] = await Promise
          .all([
            api(
              "/rest/v1/plans?active=eq.true&days=gt.0&select=id,title,days,amount:amount_paise",
            ),
            own("study_time", "&day=eq." + day),
            api("/rest/v1/rpc/session_catalog", "POST", { actor: user }),
            premium
              ? own("career_paths", "&order=created_at.desc&limit=1")
              : [],
            premium
              ? api(
                "/rest/v1/premium_materials?published=eq.true&order=updated_at.desc&select=kind,title,details,url,starts_at",
              )
              : [],
          ]);
        const catalog = items.map((v: any) => ({
          id: v.id,
          kind: v.kind,
          title: v.title,
          details: v.description,
          amount: v.amount_paise,
          venue: "",
          dates: [v.starts_at],
          seats: v.seats,
          hosting: v.hosting,
          joinable: v.joinable,
          reserved: v.reserved,
          booked: v.booked,
        }));
        const q = usage[0],
          remaining = q
            ? Math.min(
              900,
              900 - q.used +
                Math.max(0, q.reserved_until - Math.floor(Date.now() / 1000)),
            )
            : 900;
        return reply(200, {
          uid,
          premium,
          expires,
          remaining,
          plans,
          daily: await rewards(user, "visit").catch(() => null),
          testCheckout: enabled && (!isolated || admin),
          adminSandbox: isolated,
          catalog,
          materials,
          path: paths[0]?.payload ?? null,
        });
      }
      if (body.action === "purchases") {
        return reply(
          200,
          (await own("payments", "&order=created_at.desc")).map((p: any) => ({
            id: p.id,
            title: p.admin_trial
              ? "Admin test · Premium"
              : p.plan_id ?? "Booking",
            amount: p.amount_paise,
            state: p.state,
            sandbox: p.sandbox,
            expired: p.hold_until && Date.parse(p.hold_until) <= Date.now(),
            created: Date.parse(p.created_at),
          })),
        );
      }
      if (!premium) return reply(403);
      const insert = (table: string, payload: object) =>
        api("/rest/v1/" + table, "POST", { user_id: user, payload });
      if (body.action === "path") {
        const { goal, hours, rank, level, feedback } = body;
        if (
          typeof goal !== "string" || !goal.trim() || goal.length > 300 ||
          !Number.isFinite(hours) || hours < 1 || hours > 168 ||
          !Array.isArray(rank) || rank.length !== 4 || rank.some((s: unknown) =>
            typeof s !== "string" || s.length > 60
          ) || typeof feedback !== "string" || feedback.length > 500 ||
          typeof level !== "string" || level.length > 50
        ) return reply(400);
        const topics = level === "beginner"
          ? [
            "key concepts",
            "tools",
            "a guided project",
            "a portfolio demonstration",
          ]
          : [
            "job requirements",
            "prototyping",
            "testing",
            "interview practice",
          ];
        const path = {
          profile: { goal, hours, rank, level },
          result: {
            gaps: [
              "Applied " + goal + " skills",
              "Evidence of impact",
              "Peer feedback",
            ],
            weeks: topics.map((t) => ({
              read: "Compare two " + goal + " job descriptions for " + t + ".",
              practice: "Use " + Math.round(hours * 30) + " minutes for " + t +
                " using " + rank[0] + ". " + feedback,
              project: "Build a " + goal + " example demonstrating " + t + ".",
              peer: "Request a review and document one improvement.",
            })),
          },
        };
        await insert("career_paths", path);
        return reply(200, path);
      }
      return reply(400);
    } catch {
      return reply(503);
    }
  });
}
if (import.meta.main) Deno.serve(handler);
