import { observe } from "../_shared/operations.ts";
import { api, reply } from "../_shared/firebase.ts";
import { enabled, settle, signed } from "../_shared/payments.ts";
export async function handler(req: Request) {
  const start = performance.now();
  if (req.method !== "POST" || !enabled) return reply(403);
  const raw = await req.text();
  if (
    raw.length > 65536 ||
    !await signed(
      raw,
      req.headers.get("x-razorpay-signature") ?? "",
      Deno.env.get("RAZORPAY_WEBHOOK_SECRET") ?? "",
    )
  ) return reply(403);
  return observe("Payment webhook", start, async () => {
    try {
      const event = JSON.parse(raw);
      if (event.event !== "payment.captured") {
        return reply(200, { ignored: true });
      }
      const tx = event.payload.payment.entity;
      if (!/^order_[a-zA-Z0-9]+$/.test(tx.order_id)) return reply(400);
      const [p] = await api(
        "/rest/v1/payments?sandbox=eq.true&provider_order=eq." + tx.order_id,
      );
      if (!p || p.state !== "pending") return reply(200, { ignored: true });
      const result = await settle(p, tx.id);
      return reply(result.state === "pending" ? 503 : 200, result);
    } catch {
      return reply(503);
    }
  });
}
if (import.meta.main) Deno.serve(handler);
