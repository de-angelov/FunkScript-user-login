# FunkScript User Login (Bun)

The [entry point](src/main.fun) runs the Effect router with `BunHttpServer`
and `BunRuntime`. The server layer supplies the file system for the CSS route.
[Password hashing](src/password.fun) and [session tokens](src/auth.fun) use
`BunCrypto`. PostgreSQL stores users and sessions in the same format as the
[Node.js app](../node/).

## Run from this folder

Install Bun 1.4.4+, Node.js 22 for the compiler, and Docker Compose.

```sh
docker compose -f ../docker-compose.yaml up -d --wait db
bun install --frozen-lockfile
bun run dev
```

Open <http://127.0.0.1:3000/login>. Register with a username of 3–32
characters and a password of 8–128 characters. After registration the server
redirects to `/secret`. Signing out invalidates the session.

`bun run verify` runs the FunkScript checks and builds the application.
`bun run build` emits TypeScript in `ts-dist/` and compiles it into `js-dist/`.
`bun run start` runs that JavaScript with Bun. Rebuild after source changes.

Set `HOST`, `PORT` or `DATABASE_URL` in the environment or a local `.env`
based on [.env.example](.env.example). Defaults use 127.0.0.1, port 3000
and the repository's PostgreSQL service. Run from this folder so the
server can read `public/styles.css`.

This local example lacks CSRF protection, rate limiting and password reset.
