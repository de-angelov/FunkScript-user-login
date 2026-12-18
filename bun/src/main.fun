// Entry point: compose layers and launch the Effect HTTP server.
import { Config, Layer } from "effect"
import { HttpRouter } from "effect/http"
import { BunHttpServer, BunRuntime } from "@effect/platform-bun"
import { AuthDefault } from "./auth.fun"
import { routes } from "./http.fun"

serverConfig = Config.all({
  hostname: Config.String("HOST") |> withDefault("127.0.0.1")
  port: Config.Port("PORT") |> withDefault(3000)
})

serverLayer =
  HttpRouter.serve(routes)
  |> provide(AuthDefault)

appLayer = Layer.provide(serverLayer, BunHttpServer.layerConfig(serverConfig))

export main = Layer.launch(appLayer) |> BunRuntime.runMain
