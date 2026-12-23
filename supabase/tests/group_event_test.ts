import assert from "node:assert/strict";
import { groupEvent } from "../functions/_shared/group_events.ts";

Deno.test("publication checks staff and fans out only public events with a stable retry key", async () => {
  const id = crypto.randomUUID();
  const session = {
    verified: true,
    token: "fixture",
    email: "admin@example.invalid",
  };
  const values = {
    SUPABASE_URL: "https://local.invalid",
    SUPABASE_SERVICE_ROLE_KEY: "fixture",
  };
  const old = globalThis.fetch;
  const previous = Object.keys(values).map((k) => [k, Deno.env.get(k)]);
  for (const [k, v] of Object.entries(values)) Deno.env.set(k, v);
  let admin = false, marked = false;
  const sent: string[] = [];
  try {
    globalThis.fetch = (input, init) => {
      const path = String(input);
      const b = JSON.parse(String(init?.body));
      let result;
      if (path.endsWith("/staff")) {
        result = { access: admin ? "admin" : "member" };
      } else if (path.endsWith("/mobile-push")) {
        assert.equal(b.all, true);
        assert.ok(
          b.body.includes("RSVP now! https://app.xchangehub.in/?event=" + id),
        );
        sent.push(b.id);
        result = { more: sent.length === 1 };
      } else if (path.endsWith("/rpc/group_event")) {
        assert.equal(b.staff, true);
        if (b.cmd.op === "notified") marked = true;
        if (b.cmd.immediate) {
          assert.ok(Math.abs(Date.parse(b.cmd.starts) - Date.now()) < 5000);
          assert.equal(
            Date.parse(b.cmd.ends) - Date.parse(b.cmd.starts),
            3600000,
          );
        }
        result = { title: "Flutter", notify: b.cmd.audience === "All" };
      } else throw Error("Unexpected network call");
      return Promise.resolve(Response.json(result));
    };
    const publish = (audience: string) =>
      groupEvent("actor", session, {
        op: "publish",
        id,
        audience,
        starts: new Date(Date.now() + 60000).toISOString(),
      });
    assert.equal((await publish("All")).status, 403);
    admin = true;
    assert.equal(
      (await groupEvent("actor", session, {
        op: "publish",
        id,
        immediate: true,
        minutes: 60,
        audience: "Premium",
      })).status,
      200,
    );
    assert.equal(
      (await groupEvent("actor", session, {
        op: "publish",
        id,
        immediate: true,
        minutes: 0,
      })).status,
      400,
    );
    assert.equal((await publish("Premium")).status, 200);
    assert.equal(sent.length, 0);
    assert.equal((await publish("All")).status, 200);
    assert.deepEqual(sent, [id.replaceAll("-", ""), id.replaceAll("-", "")]);
    assert.ok(marked);
  } finally {
    globalThis.fetch = old;
    for (const [k, v] of previous) {
      if (k) {
        if (v === undefined) Deno.env.delete(k);
        else Deno.env.set(k, v);
      }
    }
  }
});

Deno.test("public links expose only the public invitation fields and require a UUID", async () => {
  const { handler } = await import("../functions/learning/index.ts");
  const previous = globalThis.fetch;
  let queried = false;
  try {
    globalThis.fetch = (input) => {
      const path = String(input);
      assert.ok(
        path.includes(
          "select=title,starts,mode,kind&state=eq.published&audience=eq.All&ends=gt.now&id=eq.",
        ),
      );
      queried = true;
      return Promise.resolve(
        Response.json([{
          title: "Open talk",
          kind: "Conference",
          mode: "Virtual",
          starts: new Date(),
        }]),
      );
    };
    const preview = (id: string) =>
      handler(new Request("https://local.invalid/?event=" + id));
    assert.equal((await preview("bad")).status, 400);
    assert.equal(queried, false);
    assert.equal(
      (await (await preview(crypto.randomUUID())).json()).title,
      "Open talk",
    );
    assert.equal(queried, true);
  } finally {
    globalThis.fetch = previous;
  }
});

Deno.test("stage role is server-issued, unverified identities cannot claim presenter email", async () => {
  const id = crypto.randomUUID(), actor = crypto.randomUUID();
  const session = {
    token: "fixture",
    verified: false,
    email: "host@example.invalid",
  };
  const values = {
    SUPABASE_URL: "https://local.invalid",
    SUPABASE_SERVICE_ROLE_KEY: "fixture",
    AGORA_APP_ID: crypto.randomUUID().replaceAll("-", ""),
    AGORA_APP_CERTIFICATE: crypto.randomUUID().replaceAll("-", ""),
  };
  const prior = Object.keys(values).map((k) => [k, Deno.env.get(k)]);
  const old = globalThis.fetch;
  try {
    for (const [k, v] of Object.entries(values)) Deno.env.set(k, v);
    globalThis.fetch = (_, init) => {
      const request = JSON.parse(String(init?.body));
      assert.equal(request.staff, false);
      assert.equal(
        request.verified_email,
        session.verified ? session.email : "",
      );
      return Promise.resolve(
        Response.json({
          host: request.verified_email === session.email,
          expires: Math.floor(Date.now() / 1000) + 600,
        }),
      );
    };
    const grant = async () =>
      await (await groupEvent(actor, session, { op: "grant", host: true, id }))
        .json();
    const viewer = await grant();
    assert.equal(viewer.host, false);
    assert.equal(viewer.ttl, 30);
    assert.equal(viewer.live, true);
    assert.ok(viewer.token);
    session.verified = true;
    const host = await grant();
    assert.equal(host.host, true);
    assert.equal(viewer.channel, host.channel);
    assert.equal(
      (await groupEvent(actor, session, { op: "notified", id })).status,
      400,
    );
  } finally {
    globalThis.fetch = old;
    for (const [k, v] of prior) {
      if (k) {
        if (v === undefined) Deno.env.delete(k);
        else Deno.env.set(k, v);
      }
    }
  }
});

Deno.test("only staff can change roles and invitations target the assigned account", async () => {
  const prev = globalThis.fetch;
  const url = Deno.env.get("SUPABASE_URL"),
    key = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  Deno.env.set("SUPABASE_URL", "https://local.invalid");
  Deno.env.set("SUPABASE_SERVICE_ROLE_KEY", "fixture");
  let admin = false, count = 0;
  try {
    globalThis.fetch = async (path, init) => {
      if (String(path).endsWith("/staff")) {
        return Response.json({ access: admin ? "admin" : "member" });
      }
      if (String(path).endsWith("/group_event")) {
        return Response.json({
          invite: "selected@example.org",
          title: "Workshop",
        });
      }
      const body = JSON.parse(String(init?.body));
      assert.equal(body.all, false);
      assert.deepEqual(body.emails, ["selected@example.org"]);
      count++;
      return Response.json({ accepted: 1, more: false });
    };
    const session = {
      email: "staff@example.org",
      verified: true,
      token: "test",
    };
    const cmd = {
      op: "role",
      id: crypto.randomUUID(),
      member: crypto.randomUUID(),
      role: "speaker",
    };
    for (
      const op of [
        "cancel",
        "unpublish",
        "delete",
        "role",
        "manage",
        "directory",
      ]
    ) {
      assert.equal(
        (await groupEvent("actor", session, { ...cmd, op })).status,
        403,
      );
    }
    assert.equal(count, 0);
    admin = true;
    assert.equal(
      (await (await groupEvent("actor", session, cmd)).json()).invited,
      true,
    );
    assert.equal(count, 1);
  } finally {
    globalThis.fetch = prev;
    for (
      const [k, v] of Object.entries({
        SUPABASE_URL: url,
        SUPABASE_SERVICE_ROLE_KEY: key,
      })
    ) {
      if (v === undefined) Deno.env.delete(k);
      else Deno.env.set(k, v);
    }
  }
});
