// HTTP routes with Effect's HttpRouter and FunScript effect blocks.
import { Effect, FileSystem, Layer, Option, Schema, String } from "effect"
import { HttpRouter, HttpServerRequest, HttpServerResponse } from "effect/http"
import { Auth } from "./auth.js"
import { LoginCredentials, RegisterCredentials, SessionToken } from "./domain.js"
import { AppError, ValidationError } from "./errors.js"
import { errorPage, homePage, loginPage, secretPage } from "./pages.js"

htmlResponse = (body: String) =>
  HttpServerResponse.text(body, { contentType: "text/html; charset=utf-8" })

statusResponse = (body: String, status: Number) =>
  HttpServerResponse.setStatus(htmlResponse(body), status)

formFields = HttpServerRequest.schemaBodyUrlParams(Schema.Struct({
  username: Schema.String |> Schema.withDecodingDefault(Effect.succeed(""))
  password: Schema.String |> Schema.withDecodingDefault(Effect.succeed(""))
}))

invalidForm = (cause: Unknown) => ValidationError({ message: "Invalid form submission." })

readRegisterForm = effect {
  fields <- formFields |> mapError(invalidForm)
  credentials <- Schema.decodeUnknownEffect(RegisterCredentials)({
    username: fields.username |> String.trim
    password: fields.password
  }) |> mapError(invalidForm)
  => credentials
}

readLoginForm = effect {
  fields <- formFields |> mapError(invalidForm)
  credentials <- Schema.decodeUnknownEffect(LoginCredentials)({
    username: fields.username |> String.trim
    password: fields.password
  }) |> mapError(invalidForm)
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

handleAuthErrors = <R>(operation: Effect<HttpServerResponse.HttpServerResponse, AppError, R>) =>
  operation
  |> catch
    | ValidationError(cause) => statusResponse(loginPage(cause.message), 400) |>> sync
    | UsernameTaken => statusResponse(loginPage("That username is already taken."), 409) |>> sync
    | InvalidCredentials => statusResponse(loginPage("Invalid username or password."), 401) |>> sync
    | DatabaseError => statusResponse(errorPage("Unexpected server error."), 500) |>> sync
    | CryptoError => statusResponse(errorPage("Unexpected server error."), 500) |>> sync

registerHandler = effect {
  credentials <- readRegisterForm
  session <- Auth.register(credentials)
  response <- withSession("/secret", session.token)
  => response
}
|> handleAuthErrors

loginHandler = effect {
  credentials <- readLoginForm
  session <- Auth.login(credentials)
  response <- withSession("/secret", session.token)
  => response
}
|> handleAuthErrors

logoutHandler = effect {
  auth <- Auth
  request <- HttpServerRequest.HttpServerRequest
  token = sessionToken(request)
  _ <- match token
    | None => Effect.void
    | Some(value) => auth.logout(value) |> catch
        | DatabaseError => Effect.logWarning("Could not delete the session")
  response <- expireSession()
  => response
}

secretHandler = effect {
  auth <- Auth
  request <- HttpServerRequest.HttpServerRequest
  token = sessionToken(request)
  current <- match token
    | None => Effect.succeed(Option.none())
    | Some(value) => auth.currentUser(value)
  => match current
    | None => HttpServerResponse.redirect("/login", { status: 303 })
    | Some(user) => htmlResponse(secretPage(user.username))
}
|> catch
  | DatabaseError => statusResponse(errorPage("Unexpected server error."), 500) |>> sync

stylesHandler = effect {
  fs <- FileSystem.FileSystem
  css <- fs.readFileString("public/styles.css") |> orDie
  => HttpServerResponse.text(css, { contentType: "text/css; charset=utf-8" })
}

export routes = Layer.mergeAll(
  HttpRouter.add("GET", "/", htmlResponse(homePage())),
  HttpRouter.add("GET", "/styles.css", stylesHandler),
  HttpRouter.add("GET", "/login", htmlResponse(loginPage(""))),
  HttpRouter.add("POST", "/register", registerHandler),
  HttpRouter.add("POST", "/login", loginHandler),
  HttpRouter.add("POST", "/logout", logoutHandler),
  HttpRouter.add("GET", "/secret", secretHandler)
)
