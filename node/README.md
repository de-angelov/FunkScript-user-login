# FunkScript User Login (Node.js)

A small server-rendered login app, written in [FunkScript](https://github.com/de-angelov/FunkScript)
and compiled to TypeScript that runs on [Effect 4](https://effect.website).

It is the FunkScript counterpart to
[effect-user-login](https://github.com/de-angelov/effect-user-login),
[scala-user-login](https://github.com/de-angelov/scala-user-login) and
[servant-user-login](https://github.com/de-angelov/servant-user-login): the same small
application expressed with a different effect notation and web stack.

## What it includes

- Server-rendered HTML pages from `.funx` JSX (with `@kitajs/html` escaping)
- CSS served from `public/styles.css`
- Registration and login forms
- Schema-validated input with branded domain types
- Session cookies backed by PostgreSQL
- A protected `/secret` route
- Password hashing with Effect's `Kdf` (PBKDF2-SHA256) and `SecureRandom` services
- Effect services and layers, typed SQL tagged templates, and `HttpRouter` routes

## Stack

- **FunkScript** — indentation-based notation that emits readable TypeScript for Effect
- **Effect 4** — `Effect`, `Schema`, `Config`, `Layer`, services, error channels
- **effect/crypto** — `Kdf`, `SecureRandom`, and the Node platform crypto layer
- **effect/http** + **@effect/platform-node** — HTTP router and Node server
- **@effect/sql** + **@effect/sql-pg** — typed SQL queries against PostgreSQL
- **ts-pattern** and **mutative** — emitted by the FunkScript compiler for `match` and `mut`
- **PostgreSQL** — users and sessions

## Run it

Requires Node 22.19+ (Effect 4's Node HTTP server).

```bash
npm install
docker compose -f ../docker-compose.yaml up -d --wait db
npm run build     # emit TypeScript (without the checker) and compile it to js-dist/*.js
npm start
```

Open <http://localhost:3000>.

`npm run codegen` emits TypeScript in `ts-dist` without building JavaScript or re-running
the FunkScript checker. `npm run dev` builds and starts the app in one command.
`npm run check` type-checks the FunkScript source and runs the compiler's
idiomatic checks with source-mapped diagnostics. `npm run typecheck` also
type-checks the generated TypeScript.
Run `npm run verify` before merging or releasing to run both the FunkScript check and
the full build.

## Configuration

| Variable       | Default                                                    |
| -------------- | ---------------------------------------------------------- |
| `PORT`         | `3000`                                                     |
| `HOST`         | `127.0.0.1`                                                |
| `DATABASE_URL` | `postgres://postgres:postgres@localhost:5432/effect_login` |

## Routes

| Route            | Description                              |
| ---------------- | ---------------------------------------- |
| `GET /`          | Public home page                         |
| `GET /login`     | Login and registration forms             |
| `POST /login`    | Authenticate and set a session cookie    |
| `POST /register` | Create a user and set a session cookie   |
| `POST /logout`   | Delete the session and clear the cookie  |
| `GET /secret`    | Protected page; redirects when logged out |

## How the FunkScript maps to the original

| Original (`effect-user-login`) | Here |
| ------------------------------ | ---- |
| `src/domain.ts` branded `Schema`s | `src/domain.fun` `schema` aliases |
| `src/errors.ts` `Data.TaggedError`s | `src/errors.fun` `error` declarations |
| `src/password.ts` scrypt service | `src/password.fun` `service PasswordHasher` with Effect `Kdf`/`SecureRandom` |
| `src/database.ts` `SqlSchema` queries | `src/database.fun` Effect SQL tagged templates inside an `effect` block |
| `src/auth.ts` `Effect.Service` | `src/auth.fun` `service Auth` + `Layer.effect` |
| `src/pages.tsx` `@kitajs/html` JSX | `src/pages.funx` JSX with `safe` escaping |
| `src/http.ts` `HttpRouter` handlers | `src/http.fun` `HttpRouter.add` layers and pipeline `catch` |
| `src/main.ts` layer composition | `src/main.fun` `Layer.launch` + `NodeRuntime.runMain` |

`Auth`, `Database`, and `PasswordHasher` use FunkScript's native `service`
declarations with indented method signatures. Their implementations use
`Layer.effect` to acquire dependencies. PostgreSQL handles duplicate usernames
through `ON CONFLICT`, which the database service maps to `UsernameTaken`.

## Notes

This is a comparison example, not a production auth system. There is no CSRF
protection, rate limiting, or password reset. Sessions are stored for seven days.

The app uses the published [`funkscript`](https://www.npmjs.com/package/funkscript) package as a build-time compiler (`devDependencies`). Its version is pinned by `package-lock.json`. The generated code imports only runtime libraries such as `ts-pattern` and `mutative`; `funkscript` is not needed in production.
