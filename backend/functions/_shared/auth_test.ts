import { assertEquals, assertRejects } from "https://deno.land/std@0.224.0/assert/mod.ts";
import { generateKeyPair, SignJWT } from "https://deno.land/x/jose@v5.2.0/index.ts";
import { AuthError, requireAuth, RORK_ISSUER } from "./auth.ts";

const good = await generateKeyPair("RS256");
const other = await generateKeyPair("RS256");
const opts = { key: good.publicKey, issuer: RORK_ISSUER };

async function sign(
  { key = good.privateKey, iss = RORK_ISSUER, exp = "1h", sub = "user-123" } = {},
): Promise<string> {
  let jwt = new SignJWT({ email: "a@example.com", name: "A" })
    .setProtectedHeader({ alg: "RS256" })
    .setIssuer(iss)
    .setIssuedAt()
    .setExpirationTime(exp);
  if (sub) jwt = jwt.setSubject(sub);
  return await jwt.sign(key);
}

function reqWith(auth?: string): Request {
  const headers = new Headers();
  if (auth !== undefined) headers.set("Authorization", auth);
  return new Request("https://example.test/fn", { method: "POST", headers });
}

Deno.test("auth: valid token returns the sub", async () => {
  const user = await requireAuth(reqWith(`Bearer ${await sign()}`), opts);
  assertEquals(user.userId, "user-123");
  assertEquals(user.email, "a@example.com");
});

Deno.test("auth: key resolver form is accepted", async () => {
  const user = await requireAuth(reqWith(`Bearer ${await sign()}`), {
    key: async () => good.publicKey,
  });
  assertEquals(user.userId, "user-123");
});

Deno.test("auth: missing header throws AuthError", async () => {
  await assertRejects(() => requireAuth(reqWith(), opts), AuthError);
  await assertRejects(() => requireAuth(reqWith("Bearer "), opts), AuthError);
});

Deno.test("auth: malformed token throws AuthError", async () => {
  await assertRejects(() => requireAuth(reqWith("Bearer not.a.jwt"), opts), AuthError);
  await assertRejects(() => requireAuth(reqWith("Basic abc"), opts), AuthError);
});

Deno.test("auth: expired token throws AuthError", async () => {
  const token = await sign({ exp: Math.floor(Date.now() / 1000) - 60 } as never);
  await assertRejects(() => requireAuth(reqWith(`Bearer ${token}`), opts), AuthError);
});

Deno.test("auth: token signed by another key throws AuthError", async () => {
  const token = await sign({ key: other.privateKey });
  await assertRejects(() => requireAuth(reqWith(`Bearer ${token}`), opts), AuthError);
});

Deno.test("auth: token from another issuer throws AuthError", async () => {
  const token = await sign({ iss: "https://evil.example.com" });
  await assertRejects(() => requireAuth(reqWith(`Bearer ${token}`), opts), AuthError);
});

Deno.test("auth: token without sub throws AuthError", async () => {
  const token = await sign({ sub: "" });
  await assertRejects(() => requireAuth(reqWith(`Bearer ${token}`), opts), AuthError);
});
