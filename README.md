# FunkScript User Login

Run the same server-rendered login flow on [Node.js](node/) or [Bun](bun/).
Both apps use [FunkScript](https://github.com/de-angelov/FunkScript), Effect,
PostgreSQL and JSX. Each folder contains a complete app with its own lockfile.

| | Node.js | Bun |
| --- | --- | --- |
| HTTP server | [NodeHttpServer](node/src/main.fun) | [BunHttpServer](bun/src/main.fun) |
| Password hashing | [NodeCrypto](node/src/password.fun) | [BunCrypto](bun/src/password.fun) |
| Session handling | [Node auth](node/src/auth.fun) | [Bun auth](bun/src/auth.fun) |
| HTTP routes | [Node routes](node/src/http.fun) | [Bun routes](bun/src/http.fun) |

## Run it

Start PostgreSQL once from the repository root with Docker Compose.

```sh
docker compose up -d --wait db
```

Choose one app and run its commands from the repository root.
The FunkScript compiler uses Node.js during the build.

### Node.js 22.19+

```sh
cd node
npm ci
npm run build
npm start
```

### Bun 1.4.4+

```sh
cd bun
bun install --frozen-lockfile
bun run build
bun run start
```

Open <http://127.0.0.1:3000/login>, register a user, visit `/secret`, then
log out and sign back in. The app creates its tables on startup.

To compare runtimes, leave Node running and start the built Bun app with
`PORT=3001 bun run start` from `bun/`. Both read the same database by default.
Cookies are shared across ports on the same host, so a session created on
one port also works on the other. Use separate browser profiles for
independent sessions.

See the [Node guide](node/README.md) and [Bun guide](bun/README.md) for
configuration. Compare with the [TypeScript version](https://github.com/de-angelov/effect-user-login).

This example is for local development. It lacks CSRF protection, rate limiting
and password reset. The database credentials in Compose are development defaults.

## Check shared sessions

With both apps running against the same disposable development database,
run `node tests/sessions.mjs` from the repository root. It creates one test
account and checks that each server accepts and revokes the other's sessions.
The account remains in the database. Override `NODE_PORT` (3000) or
`BUN_PORT` (3001) if needed.
