const { db, run, all, one, check, limit } = require("./db");
const { can } = require("./payments");
db.exec(
  "CREATE TABLE IF NOT EXISTS support(uid TEXT,message TEXT,created INTEGER)",
);
function support({ uid, body: { message } }) {
  check(can(uid, "premium"), 403);
  check(
    typeof message === "string" && message.trim() && message.length <= 1000,
  );
  limit("support:" + uid, 3);
  run("INSERT INTO support VALUES(?,?,?)", uid, message, Date.now());
  return { ok: true };
}
function admin({ role, body }) {
  check(role === "admin", 403);
  const {
    op,
    id,
    title,
    kind,
    details,
    host,
    capacity,
    amount,
    venue,
    dates,
    days,
  } = body;
  if (op) {
    check(
      ["save", "delete"].includes(op) &&
        typeof id === "string" &&
        /^[a-z0-9-]{1,60}$/.test(id) &&
        id !== "free",
    );
    const plan = id === "premium" || id.startsWith("plan-");
    if (op === "delete") {
      if (plan) run("DELETE FROM plans WHERE id=?", id);
      else {
        check(!one("SELECT 1 FROM payments WHERE item=?", id), 409);
        run("DELETE FROM listings WHERE id=?", id);
      }
    } else {
      check(
        typeof title === "string" &&
          title.trim() &&
          title.length <= 100 &&
          Number.isInteger(amount) &&
          amount >= 100 &&
          amount <= 10000000,
      );
      if (plan) {
        check(Number.isInteger(days) && days > 0 && days <= 365);
        run(
          "INSERT OR REPLACE INTO plans VALUES(?,?,?,?)",
          id,
          title,
          amount,
          days,
        );
      } else {
        check(
          ["workshop", "training", "meetup", "mentor"].includes(kind) &&
            typeof details === "string" &&
            details.length <= 1000 &&
            typeof venue === "string" &&
            venue.length <= 250 &&
            typeof host === "string" &&
            ["mentor", "admin"].includes(
              one("SELECT role FROM members WHERE uid=?", host)?.role,
            ),
        );
        check(
          Number.isInteger(capacity) &&
            capacity > 0 &&
            capacity <= 10000 &&
            (kind !== "mentor" || (capacity === 1 && !venue)),
        );
        check(
          Array.isArray(dates) &&
            dates.length >= (kind === "training" ? 2 : 1) &&
            dates.length <= 50 &&
            dates.every(
              (d, i) =>
                typeof d === "string" &&
                Date.parse(d) > (i ? Date.parse(dates[i - 1]) : Date.now()),
            ),
        );
        const prior = one("SELECT * FROM listings WHERE id=?", id);
        if (prior && one("SELECT 1 FROM payments WHERE item=?", id))
          check(
            prior.kind === kind &&
              prior.host === host &&
              capacity >= prior.capacity,
            409,
          );
        run(
          "INSERT OR REPLACE INTO listings VALUES(?,?,?,?,?,?,?,?,?)",
          id,
          kind,
          title,
          details,
          host,
          capacity,
          amount,
          venue,
          JSON.stringify(dates),
        );
      }
    }
  }
  const metrics = one(
    `SELECT (SELECT count(*) FROM members) signups,count(distinct uid) paid,coalesce(sum(amount),0)/100.0 revenueINR,(SELECT count(*) FROM rooms) sessions,(SELECT coalesce(sum(seconds),0)/60.0 FROM visits) minutes FROM payments WHERE capture IS NOT NULL`,
  );
  metrics.conversion =
    ((100 * metrics.paid) / (metrics.signups || 1)).toFixed(1) + "%";
  return {
    metrics,
    queue: all("SELECT * FROM support ORDER BY created DESC LIMIT 100"),
    hosts: all("SELECT uid FROM members WHERE role!='user'"),
  };
}
module.exports = { support, admin };
