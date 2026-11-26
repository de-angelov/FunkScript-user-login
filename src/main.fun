// Entry point: compose layers and launch the Effect HTTP server.
import { createServer } from "node:http"
import { Config, Layer } from "effect"
import { HttpRouter } from "effect/http"
import { NodeHttpServer, NodeRuntime } from "@effect/platform-node"
import { AuthDefault } from "./auth.js"
import { routes } from "./http.js"

serverConfig = Config.all({
  host: Config.String("HOST") |> Config.withDefault("127.0.0.1")
  port: Config.Port("PORT") |> Config.withDefault(3000)
})

serverLayer = HttpRouter.serve(routes) |> Layer.provide(AuthDefault)
appLayer = Layer.provide(serverLayer, NodeHttpServer.layerConfig(createServer, serverConfig))

export main = Layer.launch(appLayer) |> NodeRuntime.runMain
