import { api, reply } from "./firebase.ts";
import rtc from "npm:agora-token@2.0.7/src/AccessToken2.js";

const url = () => Deno.env.get("SUPABASE_URL") + "/functions/v1/";
const call = (name: string, token: string, body: object) =>
  fetch(url() + name, {
    method: "POST",
    headers: {
      Authorization: "Bearer " + token,
      "Content-Type": "application/json",
    },
    redirect: "error",
    body: JSON.stringify(body),
    signal: AbortSignal.timeout(25000),
  });
export async function groupEvent(
  actor: string,
  session: { verified: boolean; email: string; token: string },
  cmd: any,
) {
  const { op, id } = cmd;
  const adminOps = [
    "manage",
    "directory",
    "role",
    "cancel",
    "unpublish",
    "republish",
    "delete",
    "publish",
    "retry",
  ];
  if (
    ![
      ...adminOps,
      "hide",
      "list",
      "grant",
      "feed",
      "comment",
      "rsvp",
    ].includes(
      op,
    ) ||
    (((op !== "list" && op !== "manage") || id !== undefined) &&
      (typeof id !== "string" ||
        !/^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$/.test(id)))
  ) return reply(400);
  let staff = false;
  if (adminOps.includes(op)) {
    if (!session.verified) return reply(403);
    const gate = await call("staff", session.token, { action: "access" });
    if (!gate.ok || (await gate.json()).access !== "admin") return reply(403);
    staff = true;
    if (op === "publish" && cmd.immediate === true) {
      if (![30, 60, 90, 120, 180, 240].includes(cmd.minutes)) return reply(400);
      const now = Date.now();
      cmd = {
        ...cmd,
        starts: new Date(now).toISOString(),
        ends: new Date(now + cmd.minutes * 60000).toISOString(),
      };
    }
    if (
      op === "publish" &&
      (!Number.isFinite(Date.parse(cmd.starts)) ||
        Date.parse(cmd.starts) < Date.now() - 60000 ||
        (cmd.presenter && !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(cmd.presenter)))
    ) return reply(400);
  }
  const rpc = (data: object) =>
    api("/rest/v1/rpc/group_event", "POST", {
      actor,
      verified_email: session.verified ? session.email : "",
      staff,
      cmd: data,
    });
  const result = await rpc(cmd);
  if (result.status) return reply(result.status);
  if ((op === "role" || op === "publish") && result.invite) {
    let sent = false;
    try {
      const res = await call("mobile-push", session.token, {
        action: "announce",
        id: crypto.randomUUID().replaceAll("-", ""),
        all: false,
        emails: [result.invite],
        title: "Event invitation",
        body: "You’re invited as " + (op === "publish" ? "speaker" : cmd.role) +
          " for " + result.title +
          ". https://app.xchangehub.in/?event=" + id,
      });
      if (res.ok) {
        const report = await res.json();
        sent = report.accepted > 0 && !report.more;
      }
    } catch { /* role saved even if push is unavailable */ }
    if (op === "role") return reply(200, { ok: true, invited: sent });
    delete result.invite;
  }
  if (result.notify === true) {
    const notify = async () => {
      try {
        while (true) {
          const res = await call("mobile-push", session.token, {
            action: "announce",
            id: id.replaceAll("-", ""),
            all: true,
            emails: [],
            title: "New XchangeHub event",
            body: result.title +
              " is scheduled. RSVP now! https://app.xchangehub.in/?event=" + id,
          });
          if (!res.ok) return;
          if (!(await res.json()).more) {
            await rpc({ op: "notified", id });
            return;
          }
        }
      } catch { /* creator can resume the same campaign */ }
    };
    const runtime = (globalThis as any).EdgeRuntime;
    if (runtime) runtime.waitUntil(notify());
    else await notify();
  }
  if (op !== "grant") return reply(200, result);
  const ttl = Math.min(30, result.expires - Math.floor(Date.now() / 1000));
  if (!Number.isFinite(ttl) || ttl < 1 || typeof result.host !== "boolean") {
    return reply(403);
  }
  const appId = Deno.env.get("AGORA_APP_ID")!,
    cert = Deno.env.get("AGORA_APP_CERTIFICATE")!;
  if (![appId, cert].every((v) => /^[a-f0-9]{32}$/i.test(v))) return reply(503);
  const channel = "stage_" + id.replaceAll("-", "");
  const rtcUid = new DataView(
    await crypto.subtle.digest("SHA-256", new TextEncoder().encode(actor)),
  ).getUint32(0) || 1;
  const key = new rtc.AccessToken2(appId, cert, 0, ttl);
  const privileges = new rtc.ServiceRtc(channel, String(rtcUid));
  privileges.add_privilege(rtc.ServiceRtc.kPrivilegeJoinChannel, ttl);
  if (result.host) {
    privileges.add_privilege(rtc.ServiceRtc.kPrivilegePublishVideoStream, ttl);
    if (!result.muted) {
      privileges.add_privilege(
        rtc.ServiceRtc.kPrivilegePublishAudioStream,
        ttl,
      );
    }
  }
  key.add_service(privileges);
  const token = key.build();
  if (!token) return reply(503);
  return reply(200, {
    appId,
    channel,
    token,
    rtcUid,
    ttl,
    live: true,
    host: result.host,
    muted: result.muted === true,
    quality: "1080p",
  });
}
