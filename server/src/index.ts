import { listen } from "@colyseus/tools";
import { server } from "./app.js";

const port = Number(process.env.PORT ?? 2567);
listen(server, port);
