import { api, reply } from "./firebase.ts";
const key = Deno.env.get("RAZORPAY_KEY_ID") ?? "";
const secret = Deno.env.get("RAZORPAY_KEY_SECRET") ?? "";
// A test capture must never grant real access in the connected production database.
export const isolated =
  Deno.env.get("SUPABASE_URL")?.includes("upctrgobbtdcuedvgauo") === true;
export const enabled = Deno.env.get("RAZORPAY_MODE") === "test" &&
  key.startsWith("rzp_test_") && !!secret &&
  !!Deno.env.get("RAZORPAY_WEBHOOK_SECRET") &&
  !!Deno.env.get("SUPABASE_URL");
const enc = new TextEncoder();
export async function signed(text: string, sig: string, credential: string) {
  if (!credential || !/^[a-f\d]{64}$/i.test(sig)) return false;
  const mac = await crypto.subtle.importKey(
    "raw",
    enc.encode(credential),
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["verify"],
  );
  return crypto.subtle.verify(
    "HMAC",
    mac,
    Uint8Array.from(sig.match(/../g)!, (v) => parseInt(v, 16)),
    enc.encode(text),
  );
}
async function gateway(path: string, payload?: object) {
  if (!enabled) throw Error("Checkout disabled");
  const r = await fetch("https://api.razorpay.com/v1/" + path, {
    method: payload ? "POST" : "GET",
    redirect: "error",
    headers: {
      Authorization: "Basic " + btoa(key + ":" + secret),
      "Content-Type": "application/json",
    },
    body: payload ? JSON.stringify(payload) : undefined,
    signal: AbortSignal.timeout(9000),
  });
  if (!r.ok) throw Error("Provider unavailable");
  return await r.json();
}
export async function settle(p: any, id: string) {
  if (isolated && !p.admin_trial) return { state: "unavailable" };
  if (!/^pay_[a-zA-Z0-9]+$/.test(id)) return { state: "pending" };
  const tx = await gateway("payments/" + id);
  if (
    tx.id !== id || tx.order_id !== p.provider_order ||
    tx.amount !== p.amount_paise || tx.currency !== "INR" ||
    tx.status !== "captured" || tx.captured !== true || tx.amount_refunded !== 0
  ) return { state: "pending" };
  return api("/rest/v1/rpc/finish_purchase", "POST", {
    actor: p.user_id,
    receipt: p.id,
    provider_id: p.provider_order,
    capture: id,
    amount: p.amount_paise,
  });
}
export async function purchase(user: string, b: any, admin = false) {
  if (b.action === "checkout") {
    if (
      typeof b.plan !== "boolean" || typeof b.product !== "string" ||
      !Number.isSafeInteger(b.quoted) || b.quoted < 0 ||
      !(b.plan ? /^[\w-]{1,80}$/ : /^[\da-f]{8}(-[\da-f]{4}){3}-[\da-f]{12}$/i)
        .test(b.product)
    ) return reply(400);
    // Reject outdated client quotes before reserving an order. Existing
    // payments are still verified against the amount on their receipt.
    if (b.plan && (b.product !== "premium" || b.quoted !== 29900)) {
      return reply(200, { state: "unavailable" });
    }
    const trial = isolated && admin && enabled && b.plan;
    const record = trial
      ? await api("/rest/v1/rpc/trial_order", "POST", {
        actor: user,
        product: b.product,
        quoted: b.quoted,
      })
      : await api("/rest/v1/rpc/start_purchase", "POST", {
        actor: user,
        product: b.product,
        is_plan: b.plan,
        quoted: b.quoted,
        allow_test: enabled && !isolated,
      });
    if (isolated && !trial && ["create", "checkout"].includes(record.state)) {
      return reply(403);
    }
    if (record.state === "limited") return reply(429);
    if (
      ["checkout", "create"].includes(record.state) &&
      record.amount !== b.quoted
    ) return reply(409);
    if (record.state === "checkout") return reply(200, { ...record, key });
    if (record.state !== "create") return reply(200, record);
    const order = await gateway("orders", {
      amount: record.amount,
      currency: "INR",
      receipt: record.id,
    });
    if (
      !/^order_[A-Za-z0-9]+$/.test(order.id) ||
      order.amount !== record.amount || order.currency !== "INR" ||
      order.receipt !== record.id
    ) return reply(502);
    const saved = await api(
      "/rest/v1/payments?id=eq." + record.id + "&user_id=eq." + user +
        "&provider_order=is.null&state=eq.pending&hold_until=gt." +
        encodeURIComponent(new Date().toISOString()),
      "PATCH",
      { provider_order: order.id },
    );
    if (saved.length !== 1) return reply(409);
    return reply(200, { ...record, state: "checkout", order: order.id, key });
  }
  if (isolated && !admin) return reply(403);
  if (!enabled || typeof b.id !== "string" || !/^[a-f\d-]{36}$/i.test(b.id)) {
    return reply(400);
  }
  const [p] = await api(
    "/rest/v1/payments?id=eq." + b.id + "&sandbox=eq.true&user_id=eq." + user,
  );
  if (!p || (isolated && !p.admin_trial)) return reply(404);
  if (p.state === "captured" && p.admin_trial) {
    return reply(200, { state: "sandbox" });
  }
  if (p.state !== "pending" || !p.provider_order) {
    return reply(200, { state: p.state });
  }
  if (b.action === "verifyPayment") {
    if (
      typeof b.payment !== "string" || typeof b.signature !== "string" ||
      !await signed(p.provider_order + "|" + b.payment, b.signature, secret)
    ) return reply(400);
    return reply(200, await settle(p, b.payment));
  }
  const response = await gateway("orders/" + p.provider_order + "/payments");
  const tx = response.items?.find((v: any) => v.status === "captured");
  return reply(200, tx ? await settle(p, tx.id) : { state: "pending" });
}
