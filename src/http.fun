// HTTP routes with Effect's HttpRouter and FunScript effect blocks.
import { Effect, Layer, Option, Schema } from "effect"
import { HttpRouter, HttpServerRequest, HttpServerResponse } from "effect/http"
import { Auth } from "./auth.js"
import { LoginCredentials, RegisterCredentials, SessionToken } from "./domain.js"
import { ValidationError } from "./errors.js"
import { errorPage, homePage, loginPage, secretPage } from "./pages.js"

htmlResponse = (body: String) =>
  HttpServerResponse.text(body, { contentType: "text/html; charset=utf-8" })

statusResponse = (body: String, status: Number) =>
  HttpServerResponse.setStatus(htmlResponse(body), status)

formFields = HttpServerRequest.schemaBodyUrlParams(Schema.Struct({
  username: Schema.optional(Schema.String)
  password: Schema.optional(Schema.String)
}))

invalidForm = (cause: Unknown) => ValidationError({ message: "Invalid form submission." })

readRegisterForm = effect {
  fields <- formFields |> Effect.mapError(invalidForm)
  credentials <- Schema.decodeUnknownEffect(RegisterCredentials)({
    username: (fields.username or "").trim()
    password: fields.password or ""
  }) |> Effect.mapError(invalidForm)
  => credentials
}

readLoginForm = effect {
  fields <- formFields |> Effect.mapError(invalidForm)
  credentials <- Schema.decodeUnknownEffect(LoginCredentials)({
    username: (fields.username or "").trim()
    password: fields.password or ""
  }) |> Effect.mapError(invalidForm)
  => credentials
}

sessionToken = (request: HttpServerRequest.HttpServerRequest) =>
  Schema.decodeUnknownOption(SessionToken)(request.cookies.session)

withSession = (location: String, token: SessionToken) =>
  Effect.orDie(HttpServerResponse.setCookie(
    HttpServerResponse.redirect(location, { status: 303 }),
    "session",
    token,
    { httpOnly: true, sameSite: "lax", path: "/", maxAge: "7 days" }
  ))

expireSession = () =>
  Effect.orDie(HttpServerResponse.expireCookie(
    HttpServerResponse.redirect("/login", { status: 303 }),
    "session",
    { path: "/" }
  ))

registerHandler = (effect {
  credentials <- readRegisterForm
  session <- Auth.register(credentials)
  response <- withSession("/secret", session.token)
  => response
}) |> Effect.catchTags({
  ValidationError: (cause) => Effect.sync(() => statusResponse(loginPage(cause.message), 400))
  UsernameTaken: () => Effect.sync(() => statusResponse(loginPage("That username is already taken."), 409))
  InvalidCredentials: () => Effect.sync(() => statusResponse(loginPage("Invalid username or password."), 401))
  DatabaseError: () => Effect.sync(() => statusResponse(errorPage("Unexpected server error."), 500))
  CryptoError: () => Effect.sync(() => statusResponse(errorPage("Unexpected server error."), 500))
})

loginHandler = (effect {
  credentials <- readLoginForm
  session <- Auth.login(credentials)
  response <- withSession("/secret", session.token)
  => response
}) |> Effect.catchTags({
  ValidationError: (cause) => Effect.sync(() => statusResponse(loginPage(cause.message), 400))
  UsernameTaken: () => Effect.sync(() => statusResponse(loginPage("That username is already taken."), 409))
  InvalidCredentials: () => Effect.sync(() => statusResponse(loginPage("Invalid username or password."), 401))
  DatabaseError: () => Effect.sync(() => statusResponse(errorPage("Unexpected server error."), 500))
  CryptoError: () => Effect.sync(() => statusResponse(errorPage("Unexpected server error."), 500))
})

logoutHandler = effect {
  auth <- Auth
  request <- HttpServerRequest.HttpServerRequest
  token = sessionToken(request)
  _ <- Option.match(token, {
    onNone: () => Effect.void
    onSome: (value) => auth.logout(value) |> Effect.catchTag("DatabaseError", () => Effect.logWarning("Could not delete the session"))
  })
  response <- expireSession()
  => response
}

secretHandler = (effect {
  auth <- Auth
  request <- HttpServerRequest.HttpServerRequest
  token = sessionToken(request)
  current <- Option.match(token, {
    onNone: () => Effect.succeed(Option.none())
    onSome: (value) => auth.currentUser(value)
  })
  => Option.match(current, {
    onNone: () => HttpServerResponse.redirect("/login", { status: 303 })
    onSome: (user) => htmlResponse(secretPage(user.username))
  })
}) |> Effect.catchTag("DatabaseError", () =>
  Effect.sync(() => statusResponse(errorPage("Unexpected server error."), 500))
)

export routes = Layer.mergeAll(
  HttpRouter.add("GET", "/", htmlResponse(homePage())),
  HttpRouter.add("GET", "/login", htmlResponse(loginPage(""))),
  HttpRouter.add("POST", "/register", registerHandler),
  HttpRouter.add("POST", "/login", loginHandler),
  HttpRouter.add("POST", "/logout", logoutHandler),
  HttpRouter.add("GET", "/secret", secretHandler)
)
