// Password hashing with Effect's crypto services (no raw Node APIs).
import { Effect, Layer, Option, Result, Schema } from "effect"
import { Digest, Kdf, SecureRandom } from "effect/crypto"
import { NodeCrypto } from "@effect/platform-node"
import { Hex } from "effect/encoding"
import { HashedPassword, HashedPasswordFromUnknown, Password } from "./domain.js"
import { CryptoError } from "./errors.js"

pbkdf2 = Kdf.pbkdf2({ hash: Digest.sha256, iterations: 120000 })

// Raw TypeScript gives us a UTF-8 byte view without Node APIs (FunScript has no `new` syntax).
encodeUtf8 = (value: String) => ts { new TextEncoder().encode(value) }

decodeHex = (value: String) =>
  Hex.decode(value)
  |> Result.getSuccess
  |> Option.getOrElse(() => Uint8Array.of())

export service PasswordHasher
  hash: (password: Password) => Effect<HashedPassword, CryptoError>
  verify: (password: String, stored: HashedPassword) => Effect<Boolean, CryptoError>

PasswordHasherCore = Layer.effect(PasswordHasher, effect {
  kdf <- Kdf.Kdf
  random <- SecureRandom.SecureRandom
  => {
    hash: (password: Password) =>
      (effect {
        salt <- random.randomBytes(16)
        secret = encodeUtf8(password)
        derived <- kdf.derive(pbkdf2, secret, { salt, length: 32 })
        => HashedPasswordFromUnknown("{Hex.encode(salt)}:{Hex.encode(derived)}")
      }
      |> Effect.mapError((cause) => CryptoError({ message: "Could not hash the password." })))
    verify: (password: String, stored: HashedPassword) =>
      (effect {
        parts = stored |> String.split(":")
        salt = parts[0] |> Option.getOrElse(() => "") |> decodeHex
        expected = parts[1] |> Option.getOrElse(() => "")
        secret = encodeUtf8(password)
        derived <- kdf.derive(pbkdf2, secret, { salt, length: 32 })
        => (derived |> Hex.encode) #= expected
      }
      |> Effect.mapError((cause) => CryptoError({ message: "Could not verify the password." })))
  }
})

export PasswordHasherLive = Layer.provide(PasswordHasherCore, NodeCrypto.layer)
