import { handle, type Inviter, type InviteDeps } from "./index.ts";

function assert(cond: unknown, msg: string): asserts cond {
  if (!cond) throw new Error(msg);
}

const BASE = "https://example.supabase.co/functions/v1/invite";

function deps(over: Partial<InviteDeps> = {}, inviter?: Inviter): InviteDeps & { calls: string[] } {
  const calls: string[] = [];
  return {
    calls,
    installUrl: "",
    lookupInviter: (id: string) => {
      calls.push(id);
      return Promise.resolve(
        inviter ?? {
          name: "Jordan",
          avatar: "https://cdn.example.com/a.png",
          username: "jordan_f",
        },
      );
    },
    ...over,
  };
}

Deno.test("invite: valid id renders name, photo, @username and Open FrisFocus", async () => {
  const d = deps();
  const res = await handle(new Request(`${BASE}?u=abc_123`), d);
  assert(res.status === 200, `status ${res.status}`);
  assert(res.headers.get("Content-Type")?.startsWith("text/html"), "html content type");
  const cc = res.headers.get("Cache-Control") ?? "";
  assert(/max-age=300\b/.test(cc), `cache-control: ${cc}`);
  const html = await res.text();
  assert(d.calls.length === 1 && d.calls[0] === "abc_123", `lookup calls ${d.calls}`);
  assert(html.includes("Jordan wants you in their corner"), "name heading");
  assert(html.includes(`<img class="avatar" src="https://cdn.example.com/a.png"`), "photo");
  assert(html.includes(`og:image" content="https://cdn.example.com/a.png"`), "og image");
  assert(html.includes("@jordan_f"), "@username");
  assert(
    html.includes(`<a class="open" href="frisfocus://add-friend?u=abc_123">Open FrisFocus</a>`),
    "open link",
  );
  assert(!html.includes("missing its code"), "not the missing page");
});

Deno.test("invite: inviter name with <script> and quotes is HTML-escaped", async () => {
  const evil = `<script>alert("x")</script>'O"Neil`;
  const d = deps({}, { name: evil, avatar: `https://x.example/"onerror="alert(1)`, username: null });
  const res = await handle(new Request(`${BASE}?u=u1`), d);
  const html = await res.text();
  assert(!html.includes("<script>"), "raw <script> must not appear");
  assert(!html.includes(`alert("x")`), "raw quotes must not appear");
  assert(
    html.includes("&lt;script&gt;alert(&quot;x&quot;)&lt;/script&gt;&#39;O&quot;Neil"),
    "escaped name present",
  );
  assert(!html.includes(`"onerror="`), "attribute breakout must be escaped");
  assert(html.includes("&quot;onerror=&quot;"), "escaped avatar attribute");
});

Deno.test("invite: missing or invalid id renders the 'missing its code' page without lookup", async () => {
  for (const url of [BASE, `${BASE}?u=`, `${BASE}?u=bad%20id%3Cscript%3E`, `${BASE}?u=${"a".repeat(129)}`]) {
    const d = deps();
    const res = await handle(new Request(url), d);
    assert(res.status === 200, `status ${res.status} for ${url}`);
    const html = await res.text();
    assert(html.includes("This invite link is missing its code"), `missing page for ${url}`);
    assert(!html.includes("Open FrisFocus</a>"), `no open link for ${url}`);
    assert(d.calls.length === 0, `no lookup for ${url}`);
    assert(/max-age=300\b/.test(res.headers.get("Cache-Control") ?? ""), "cache-control");
  }
});

Deno.test("invite: methods other than GET/HEAD get 405", async () => {
  for (const method of ["POST", "PUT", "DELETE", "PATCH"]) {
    const res = await handle(new Request(`${BASE}?u=abc`, { method }), deps());
    assert(res.status === 405, `${method} -> ${res.status}`);
    await res.body?.cancel();
  }
  const head = await handle(new Request(`${BASE}?u=abc`, { method: "HEAD" }), deps());
  assert(head.status === 200, `HEAD -> ${head.status}`);
});

Deno.test("invite install link: shown as 'Get FrisFocus' when INVITE_INSTALL_URL is set", async () => {
  const res = await handle(
    new Request(`${BASE}?u=abc`),
    deps({ installUrl: "https://testflight.apple.com/join/AbC&x=1" }),
  );
  const html = await res.text();
  assert(
    html.includes(
      `<a class="open install" href="https://testflight.apple.com/join/AbC&amp;x=1">Get FrisFocus</a>`,
    ),
    "install link present and escaped",
  );
});

Deno.test("invite install link: absent when INVITE_INSTALL_URL is unset", async () => {
  const res = await handle(new Request(`${BASE}?u=abc`), deps({ installUrl: "" }));
  const html = await res.text();
  assert(!html.includes("Get FrisFocus"), "no install link when unset");
  assert(html.includes("Open FrisFocus</a>"), "still has open link");
});

Deno.test("invite cors: OPTIONS preflight with no JWT returns 2xx with CORS headers", async () => {
  const d = deps();
  const res = await handle(
    new Request(`${BASE}?u=abc`, {
      method: "OPTIONS",
      headers: {
        Origin: "https://frisfocus.app",
        "Access-Control-Request-Method": "GET",
        "Access-Control-Request-Headers": "content-type",
      },
    }),
    d,
  );
  await res.body?.cancel();
  assert(res.status >= 200 && res.status < 300, `status ${res.status}`);
  assert(res.headers.get("Access-Control-Allow-Origin"), "Allow-Origin");
  assert(res.headers.get("Access-Control-Allow-Headers"), "Allow-Headers");
  const methods = res.headers.get("Access-Control-Allow-Methods") ?? "";
  assert(/GET/.test(methods), `Allow-Methods: ${methods}`);
  assert(d.calls.length === 0, "preflight does no lookup");
});
