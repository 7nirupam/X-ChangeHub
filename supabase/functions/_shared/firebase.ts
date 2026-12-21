// Firebase signs the upstream identity. The gateway must pass the Firebase JWT
// to this verifier, which accepts only the original project's ID tokens.
import { createRemoteJWKSet, jwtVerify } from "npm:jose@6.1.3";
import { firebaseProject } from "./environment.ts";
export const project = firebaseProject(
  Deno.env.get("SUPABASE_URL"),
  Deno.env.get("XCH_FIREBASE_PROJECT"),
);
const keys = createRemoteJWKSet(
  new URL(
    "https://www.googleapis.com/service_accounts/v1/jwk/securetoken@system.gserviceaccount.com",
  ),
);
const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization,content-type",
  "Access-Control-Allow-Methods": "POST,OPTIONS",
  "Cache-Control": "no-store",
};
const reply = (status: number, body: unknown = { error: "Request rejected" }) =>
  Response.json(body, { status, headers: cors });
type Row = Record<string, unknown>;
async function api(path: string, method = "GET", body?: Row) {
  const key = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
  const res = await fetch(Deno.env.get("SUPABASE_URL") + path, {
    method,
    headers: {
      apikey: key,
      Authorization: "Bearer " + key,
      "Content-Type": "application/json",
      Prefer: "return=representation",
    },
    body: body ? JSON.stringify(body) : undefined,
    signal: AbortSignal.timeout(5000),
  });
  if (!res.ok) throw Error("Backend unavailable");
  return await res.json();
}
export async function identity(req: Request) {
  const token = req.headers.get("authorization")?.match(/^Bearer ([\w.-]+)$/)
    ?.[1];
  if (!token || token.length > 8192) return null;
  let uid: string, email: string, verified = false, totp = false;
  try {
    const { payload } = await jwtVerify(token, keys, {
      algorithms: ["RS256"],
      issuer: "https://securetoken.google.com/" + project,
      audience: project,
      requiredClaims: ["sub", "iat", "exp", "auth_time"],
    });
    if (
      !payload.sub || !/^[A-Za-z0-9_-]{1,128}$/.test(payload.sub) ||
      typeof payload.email !== "string" ||
      (payload.firebase as Row)?.sign_in_provider !== "password"
    ) return null;
    uid = payload.sub;
    email = payload.email;
    verified = payload.email_verified === true;
    totp = (payload.firebase as Row)?.sign_in_second_factor === "totp";
  } catch {
    return null;
  }
  return { uid, email, token, verified, totp };
}
export { api, cors, reply };
export type { Row };
