// Entry point: compose layers and launch the Effect HTTP server.
import { createServer } from "node:http"
import { Config, Layer } from "effect"
import { HttpRouter } from "effect/http"
import { NodeFileSystem, NodeHttpServer, NodeRuntime } from "@effect/platform-node"
import { AuthDefault } from "./auth.fun"
import { routes } from "./http.fun"

serverConfig = Config.all({
  host: Config.String("HOST") |> withDefault("127.0.0.1")
  port: Config.Port("PORT") |> withDefault(3000)
})

serverLayer =
  HttpRouter.serve(routes)
  |> provide(Layer.merge(AuthDefault, NodeFileSystem.layer))

appLayer = Layer.provide(serverLayer, NodeHttpServer.layerConfig(createServer, serverConfig))

export main = Layer.launch(appLayer) |> NodeRuntime.runMain
