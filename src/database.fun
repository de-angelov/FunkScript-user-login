// PostgreSQL repository written with Effect SqlSchema and FunScript tagged templates.
import { Config, Effect, Layer, Option, Redacted, Schema } from "effect"
import { SqlClient, SqlError, SqlSchema } from "effect/sql"
import { PgClient } from "@effect/sql-pg"
import { CurrentUser, HashedPassword, SessionToken, UserId, Username } from "./domain.js"
import { DatabaseError, UsernameTaken } from "./errors.js"

export schema UserRow = {
  id: UserId
  username: Username
  passwordHash: HashedPassword
}

schema DbUserRow = {
  id: UserId
  username: Username
  password_hash: HashedPassword
}

pgConfig = Config.Redacted("DATABASE_URL") |> Config.withDefault(Redacted.make("postgres://postgres:postgres@localhost:5432/effect_login")) |> Config.map((url) => ({ url: url }))
pgLayer = PgClient.layerConfig(pgConfig)

dbError = (cause: Unknown) => DatabaseError({ message: "Database query failed." })

isUniqueViolation = (cause: Unknown) =>
  SqlError.isSqlError(cause) and (cause.reason._tag #= "UniqueViolation")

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

  insertUser = SqlSchema.findOne({
    Request: Schema.Struct({ username: Username, passwordHash: HashedPassword })
    Result: CurrentUser
    execute: (req) => sql`
      INSERT INTO users (username, password_hash)
      VALUES (${req.username}, ${req.passwordHash})
      RETURNING id, username
    `
  })

  selectUserByUsername = SqlSchema.findOneOption({
    Request: Schema.String
    Result: DbUserRow
    execute: (username) => sql`
      SELECT id, username, password_hash
      FROM users
      WHERE username = ${username}
      LIMIT 1
    `
  })

  insertSession = SqlSchema.void({
    Request: Schema.Struct({ token: SessionToken, userId: UserId })
    execute: (req) => sql`
      INSERT INTO sessions (token, user_id)
      VALUES (${req.token}, ${req.userId})
    `
  })

  selectUserBySession = SqlSchema.findOneOption({
    Request: SessionToken
    Result: CurrentUser
    execute: (token) => sql`
      SELECT u.id, u.username
      FROM sessions s
      JOIN users u ON u.id = s.user_id
      WHERE s.token = ${token} AND s.expires_at > NOW()
      LIMIT 1
    `
  })

  deleteSessionByToken = SqlSchema.void({
    Request: SessionToken
    execute: (token) => sql`
      DELETE FROM sessions WHERE token = ${token}
    `
  })

  => {
    createUser: (username: Username, passwordHash: HashedPassword) =>
      insertUser({ username, passwordHash })
      |> Effect.mapError((cause) =>
        match isUniqueViolation(cause)
          | true => UsernameTaken({ message: "That username is already taken." })
          | false => dbError(cause)
      )
    findUserByUsername: (username: String) =>
      selectUserByUsername(username)
      |> Effect.map(Option.map((row) => ({
        id: row.id
        username: row.username
        passwordHash: row.password_hash
      })))
      |> Effect.mapError(dbError)
    createSession: (token: SessionToken, userId: UserId) =>
      insertSession({ token, userId }) |> Effect.mapError(dbError)
    findUserBySession: (token: SessionToken) =>
      selectUserBySession(token) |> Effect.mapError(dbError)
    deleteSession: (token: SessionToken) =>
      deleteSessionByToken(token) |> Effect.mapError(dbError)
  }
})

export DatabaseLive = Layer.provide(DatabaseCore, pgLayer)
