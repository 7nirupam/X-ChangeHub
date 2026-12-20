const { all, one, run, check, env, mock } = require("./db");
const { can } = require("./payments");
function catalog({ uid }) {
  return all("SELECT * FROM listings ORDER BY dates").map((l) => ({
    ...l,
    dates: JSON.parse(l.dates),
    booked: can(uid, l.id),
    hosting: l.host === uid,
    seats:
      l.capacity - one("SELECT count(*) n FROM bookings WHERE item=?", l.id).n,
  }));
}
function paidRoom(uid, kind, id) {
  const l = one("SELECT * FROM listings WHERE id=?", id);
  check(
    l && !l.venue && (l.kind === "mentor" ? "mentor" : "event") === kind,
    403,
  );
  const host = l.host === uid;
  check(host || can(uid, id), 403);
  return { host };
}
async function mail() {
  if (mock || !env.SMTP_URL) return;
  const transport = require("nodemailer").createTransport(env.SMTP_URL);
  for (const b of all(
    "SELECT b.*,l.title,l.dates,l.venue FROM bookings b JOIN listings l ON l.id=b.item WHERE b.email IS NOT NULL",
  )) {
    const dates = JSON.parse(b.dates);
    const field = !b.confirmed
      ? "confirmed"
      : b.reminded < dates.length &&
          Date.parse(dates[b.reminded]) - Date.now() < 86400000
        ? "reminded"
        : null;
    if (!field) continue;
    try {
      await transport.sendMail({
        from: env.SMTP_FROM,
        to: b.email,
        subject:
          (field === "confirmed" ? "Confirmed · " : "Reminder · ") + b.title,
        text:
          dates.join("\n") +
          "\n" +
          (b.venue ||
            "Open X-ChangeHub → Premium → My registrations or My sessions to join."),
      });
      run(
        "UPDATE bookings SET " +
          field +
          "=" +
          field +
          "+1 WHERE uid=? AND item=?",
        b.uid,
        b.item,
      );
    } catch {
      console.warn("Mail failed, retrying next cycle");
    }
  }
}
module.exports = { catalog, paidRoom, mail };
