// Authentication workflows: FunScript services using Effect-native APIs.
import { Effect, Layer, Option } from "effect"
import { SecureRandom } from "effect/crypto"
import { Base64Url } from "effect/encoding"
import { NodeCrypto } from "@effect/platform-node"
import { Database, DatabaseLive } from "./database.js"
import { CurrentUser, LoginCredentials, RegisterCredentials, Session, SessionToken, SessionTokenFromUnknown } from "./domain.js"
import { AppError, DatabaseError, InvalidCredentials } from "./errors.js"
import { PasswordHasher, PasswordHasherLive } from "./password.js"

invalidCredentials = () => Effect.fail(InvalidCredentials({ message: "Invalid username or password." }))

export service Auth
  register: (credentials: RegisterCredentials) => Effect<Session, AppError>
  login: (credentials: LoginCredentials) => Effect<Session, AppError>
  currentUser: (token: SessionToken) => Effect<Option<CurrentUser>, DatabaseError>
  logout: (token: SessionToken) => Effect<Void, DatabaseError>

AuthCore = Layer.effect(Auth, effect {
  database <- Database
  passwords <- PasswordHasher
  random <- SecureRandom.SecureRandom
  createSession = (user: CurrentUser) =>
    (effect {
      tokenBytes <- random.randomBytes(32)
      token = SessionTokenFromUnknown(Base64Url.encode(tokenBytes))
      _ <- database.createSession(token, user.id)
      => { user, token }
    })
  => {
    register: (credentials: RegisterCredentials) =>
      (effect {
        hash <- passwords.hash(credentials.password)
        user <- database.createUser(credentials.username, hash)
        session <- createSession(user)
        => session
      })
    login: (credentials: LoginCredentials) =>
      (effect {
        maybeUser <- database.findUserByUsername(credentials.username)
        user <- Option.match(maybeUser, {
          onNone: () => invalidCredentials()
          onSome: (found) => Effect.succeed(found)
        })
        valid <- passwords.verify(credentials.password, user.passwordHash)
        session <- match valid
          | true => createSession({ id: user.id, username: user.username })
          | false => invalidCredentials()
        => session
      })
    currentUser: (token: SessionToken) => database.findUserBySession(token)
    logout: (token: SessionToken) => database.deleteSession(token)
  }
})

export AuthDefault = Layer.provide(AuthCore, Layer.mergeAll(DatabaseLive, PasswordHasherLive, NodeCrypto.layer))
