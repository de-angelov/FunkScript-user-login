// PostgreSQL repository written with Effect SQL and FunScript tagged templates.
import { Config, Effect, Layer, Option, Redacted, Schema } from "effect"
import { SqlClient } from "effect/sql"
import { PgClient } from "@effect/sql-pg"
import { CurrentUser, HashedPassword, HashedPasswordFromUnknown, SessionToken, UserId, UserIdFromUnknown, Username, UsernameFromUnknown } from "./domain.js"
import { DatabaseError, UsernameTaken } from "./errors.js"

export schema UserRow = {
  id: UserId
  username: Username
  passwordHash: HashedPassword
}

schema DbUserRow = {
  id: Int
  username: String
  password_hash: String
}

schema DbCurrentUserRow = {
  id: Int
  username: String
}

ts {
export const isUniqueViolationRaw = (value: unknown): boolean => {
  if (value === null || typeof value !== "object") return false;
  const err = value as {
    _tag?: string;
    reason?: { _tag?: string };
    cause?: { code?: string; _tag?: string; cause?: { code?: string } };
  };
  // Effect v4 sql-pg maps unique violations to a structured `UniqueViolation` reason.
  if (err.reason?._tag === "UniqueViolation") return true;
  if (err._tag === "UniqueViolation") return true;
  const cause = err.cause;
  if (cause?._tag === "UniqueViolation") return true;
  // Fallbacks: raw PostgreSQL `23505` at `cause.code` (v3-style) or nested `cause.cause.code`.
  if (cause?.code === "23505") return true;
  return cause?.cause?.code === "23505";
};
}

pgConfig = Config.Redacted("DATABASE_URL") |> Config.withDefault(Redacted.make("postgres://postgres:postgres@localhost:5432/effect_login")) |> Config.map((url) => ({ url: url }))
pgLayer = PgClient.layerConfig(pgConfig)

dbError = (cause: Unknown) => DatabaseError({ message: "Database query failed." })

isUniqueViolation = (cause: Unknown) => isUniqueViolationRaw(cause)

createUserResult = (raw: Unknown) =>
  effect {
    row <- Schema.decodeUnknownEffect(DbUserRow)(raw) |> Effect.mapError(dbError)
    => { id: UserIdFromUnknown(row.id), username: UsernameFromUnknown(row.username) }
  }

export service Database
  createUser: (username: Username, passwordHash: HashedPassword) => Effect<CurrentUser, UsernameTaken | DatabaseError>
  findUserByUsername: (username: String) => Effect<Option<UserRow>, DatabaseError>
  createSession: (token: SessionToken, userId: UserId) => Effect<Void, DatabaseError>
  findUserBySession: (token: SessionToken) => Effect<Option<CurrentUser>, DatabaseError>
  deleteSession: (token: SessionToken) => Effect<Void, DatabaseError>

DatabaseCore = Layer.effect(Database, effect {
  sql <- SqlClient.SqlClient
  createUsers = sql`
    CREATE TABLE IF NOT EXISTS users (
      id SERIAL PRIMARY KEY,
      username TEXT NOT NULL UNIQUE,
      password_hash TEXT NOT NULL,
      created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
    )
  `
  createSessions = sql`
    CREATE TABLE IF NOT EXISTS sessions (
      token TEXT PRIMARY KEY,
      user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
      expires_at TIMESTAMPTZ NOT NULL DEFAULT NOW() + INTERVAL '7 days'
    )
  `
  _ <- createUsers |> Effect.mapError(dbError)
  _ <- createSessions |> Effect.mapError(dbError)
  => {
    createUser: (username: Username, passwordHash: HashedPassword) =>
      (effect {
        insert = sql`
          INSERT INTO users (username, password_hash)
          VALUES (${username}, ${passwordHash})
          RETURNING id, username, password_hash
        `
        rows <- insert |> Effect.mapError((cause) =>
          match cause
            | value when isUniqueViolation(value) => UsernameTaken({ message: "That username is already taken." })
            | value => dbError(value)
        )
        user <- Option.match(rows[0], {
          onNone: () => Effect.fail(DatabaseError({ message: "Could not create the user." }))
          onSome: (raw) => createUserResult(raw)
        })
        => user
      })
    findUserByUsername: (username: String) =>
      (effect {
        select = sql`
          SELECT id, username, password_hash
          FROM users
          WHERE username = ${username}
          LIMIT 1
        `
        rows <- select |> Effect.mapError(dbError)
        => Option.match(rows[0], {
          onNone: () => Option.none()
          onSome: (raw) =>
            Schema.decodeUnknownOption(DbUserRow)(raw)
            |> Option.map((row) => ({
              id: UserIdFromUnknown(row.id)
              username: UsernameFromUnknown(row.username)
              passwordHash: HashedPasswordFromUnknown(row.password_hash)
            }))
        })
      })
    createSession: (token: SessionToken, userId: UserId) =>
      ((sql`INSERT INTO sessions (token, user_id) VALUES (${token}, ${userId})`) |> Effect.mapError(dbError) |> Effect.asVoid)
    findUserBySession: (token: SessionToken) =>
      (effect {
        select = sql`
          SELECT u.id, u.username
          FROM sessions s
          JOIN users u ON u.id = s.user_id
          WHERE s.token = ${token} AND s.expires_at > NOW()
          LIMIT 1
        `
        rows <- select |> Effect.mapError(dbError)
        => Option.match(rows[0], {
          onNone: () => Option.none()
          onSome: (raw) =>
            Schema.decodeUnknownOption(DbCurrentUserRow)(raw)
            |> Option.map((row) => ({
              id: UserIdFromUnknown(row.id)
              username: UsernameFromUnknown(row.username)
            }))
        })
      })
    deleteSession: (token: SessionToken) =>
      ((sql`DELETE FROM sessions WHERE token = ${token}`) |> Effect.mapError(dbError) |> Effect.asVoid)
  }
})

export DatabaseLive = Layer.provide(DatabaseCore, pgLayer)
