// Run against the two local development servers sharing a disposable database.
import assert from "node:assert/strict";

const node = `http://127.0.0.1:${process.env.NODE_PORT ?? 3000}`;
const bun = `http://127.0.0.1:${process.env.BUN_PORT ?? 3001}`;
assert.notEqual(node, bun, "Start each server on a different port");
const username = "demo-" + crypto.randomUUID().slice(0, 16);
const form = new URLSearchParams({ username, password: crypto.randomUUID() });

async function request(server, path, status, { body, cookie } = {}) {
  const response = await fetch(server + path, {
    method: body === undefined ? "GET" : "POST",
    body,
    headers: cookie ? { cookie } : {},
    redirect: "manual",
    signal: AbortSignal.timeout(10000),
  });
  const html = await response.text();
  assert.equal(response.status, status, `${server}${path} returned ${response.status}`);
  if (path === "/secret" && status === 200) assert.ok(html.includes(username));
  if (path === "/secret" && status === 303) {
    assert.equal(response.headers.get("location"), "/login");
  }
  if (path === "/register" || path === "/login") {
    const session = response.headers.get("set-cookie")?.split(";")[0];
    assert.ok(session?.startsWith("session="), "Expected a session cookie");
    return session;
  }
}

await request(bun, "/secret", 303);
const first = await request(bun, "/register", 303, { body: form });
await request(node, "/secret", 200, { cookie: first });
await request(node, "/logout", 303, { body: "", cookie: first });
await request(bun, "/secret", 303, { cookie: first });

const second = await request(node, "/login", 303, { body: form });
await request(bun, "/secret", 200, { cookie: second });
await request(bun, "/logout", 303, { body: "", cookie: second });
await request(node, "/secret", 303, { cookie: second });
console.log("Both servers accepted and revoked each other's sessions.");
