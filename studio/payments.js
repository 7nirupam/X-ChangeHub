const { createHmac, timingSafeEqual, randomUUID } = require("node:crypto");
const { db, env, check, one, all, run, atomic, mock, limit } = require("./db");
db.exec(`
CREATE TABLE IF NOT EXISTS plans(id TEXT PRIMARY KEY,title TEXT,amount INTEGER,days INTEGER);
CREATE TABLE IF NOT EXISTS payments(id TEXT PRIMARY KEY,uid TEXT,item TEXT,amount INTEGER,days INTEGER,created INTEGER,capture TEXT UNIQUE,email TEXT);
CREATE TABLE IF NOT EXISTS subscriptions(uid TEXT PRIMARY KEY,expires INTEGER);
CREATE TABLE IF NOT EXISTS entitlements(uid TEXT,feature TEXT,expires INTEGER,PRIMARY KEY(uid,feature));
CREATE TABLE IF NOT EXISTS listings(id TEXT PRIMARY KEY,kind TEXT,title TEXT,details TEXT,host TEXT,capacity INTEGER,amount INTEGER,venue TEXT,dates TEXT);
CREATE TABLE IF NOT EXISTS bookings(uid TEXT,item TEXT,email TEXT,confirmed INTEGER DEFAULT 0,reminded INTEGER DEFAULT 0,PRIMARY KEY(uid,item));
`);
for (const [id, p] of Object.entries(require("./plans.json")))
  run(
    "INSERT OR IGNORE INTO plans VALUES(?,?,?,?)",
    id,
    p.title,
    p.amount,
    p.days || 0,
  );
const can = (uid, feature) =>
  !!one(
    "SELECT 1 FROM entitlements WHERE uid=? AND feature=? AND expires>?",
    uid,
    feature,
    Date.now(),
  );
const active = (item) =>
  one("SELECT count(*) n FROM bookings WHERE item=?", item).n;
const holds = new Map();
async function checkout({ uid, email, body: { item } }) {
  check(typeof item === "string");
  limit("orders:" + uid, 8);
  const p = one("SELECT * FROM plans WHERE id=? AND days>0", item);
  const l = one("SELECT * FROM listings WHERE id=?", item);
  check(p || l, 404);
  const amount = (p || l).amount;
  const key = env.RAZORPAY_KEY_ID;
  if (!mock)
    check(
      key?.startsWith("rzp_test_") &&
        env.RAZORPAY_KEY_SECRET &&
        env.RAZORPAY_WEBHOOK_SECRET,
      503,
    );
  if (l) {
    check(mock || email, 403);
    check(
      Date.parse(JSON.parse(l.dates)[0]) > Date.now() &&
        uid !== l.host &&
        !can(uid, item),
      409,
    );
    check(
      active(item) +
        (holds.get(item) || 0) +
        one(
          "SELECT count(*) n FROM payments WHERE item=? AND capture IS NULL AND created>?",
          item,
          Date.now() - 900000,
        ).n <
        l.capacity,
      409,
    );
  }
  holds.set(item, (holds.get(item) || 0) + 1);
  try {
    let id = "order_" + randomUUID();
    if (!mock) {
      const r = await fetch("https://api.razorpay.com/v1/orders", {
        method: "POST",
        signal: AbortSignal.timeout(10000),
        headers: {
          Authorization:
            "Basic " +
            Buffer.from(key + ":" + env.RAZORPAY_KEY_SECRET).toString("base64"),
          "Content-Type": "application/json",
        },
        body: JSON.stringify({
          amount,
          currency: "INR",
          receipt: randomUUID(),
        }),
      });
      check(r.ok, 502);
      id = (await r.json()).id;
    }
    run(
      "INSERT INTO payments VALUES(?,?,?,?,?,?,NULL,?)",
      id,
      uid,
      item,
      amount,
      p?.days || 0,
      Date.now(),
      email || null,
    );
    return { id, amount, key, mock, subscription: !!p };
  } finally {
    holds.set(item, holds.get(item) - 1);
  }
}
function fulfil({ id, order_id, amount, currency, status }) {
  check(
    typeof id === "string" &&
      id &&
      typeof order_id === "string" &&
      currency === "INR" &&
      status === "captured",
  );
  return atomic(() => {
    const p = one("SELECT * FROM payments WHERE id=?", order_id);
    check(p && p.amount === amount);
    if (p.capture) return { duplicate: true };
    const { uid, item, days } = p;
    let end = Number.MAX_SAFE_INTEGER;
    if (days) {
      end =
        Math.max(
          Date.now(),
          one("SELECT expires FROM subscriptions WHERE uid=?", uid)?.expires ||
            0,
        ) +
        days * 86400000;
      run("INSERT OR REPLACE INTO subscriptions VALUES(?,?)", uid, end);
    } else {
      const l = one("SELECT * FROM listings WHERE id=?", item);
      check(l && active(item) < l.capacity && !can(uid, item), 409);
      run(
        "INSERT INTO bookings(uid,item,email) VALUES(?,?,?)",
        uid,
        item,
        p.email,
      );
    }
    run(
      "INSERT OR REPLACE INTO entitlements VALUES(?,?,?)",
      uid,
      days ? "premium" : item,
      end,
    );
    run("UPDATE payments SET capture=? WHERE id=?", id, order_id);
    return { ok: true };
  });
}
function webhook(raw, sig) {
  check(
    env.RAZORPAY_WEBHOOK_SECRET &&
      typeof sig === "string" &&
      /^[a-f0-9]{64}$/.test(sig),
    401,
  );
  check(
    timingSafeEqual(
      createHmac("sha256", env.RAZORPAY_WEBHOOK_SECRET).update(raw).digest(),
      Buffer.from(sig, "hex"),
    ),
    401,
  );
  const data = JSON.parse(raw);
  return data.event === "payment.captured"
    ? fulfil(data.payload.payment.entity)
    : { ignored: true };
}
function simulate({ uid, body: { id } }) {
  check(mock, 403);
  const p = one("SELECT amount FROM payments WHERE uid=? AND id=?", uid, id);
  check(p, 404);
  return fulfil({
    id: randomUUID(),
    order_id: id,
    amount: p.amount,
    currency: "INR",
    status: "captured",
  });
}
async function account({ uid, role }) {
  const shared = require("./shared-video");
  return {
    uid,
    role,
    mock,
    plans: all("SELECT * FROM plans"),
    premium: can(uid, "premium"),
    remaining: shared.enabled
      ? await shared.accountVideo(uid)
      : require("./study").quota(uid).remaining,
    expires: one("SELECT expires FROM subscriptions WHERE uid=?", uid)?.expires,
  };
}
module.exports = { can, routes: { checkout, simulate, account, webhook } };
