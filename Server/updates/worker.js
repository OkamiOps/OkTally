// Avisa os OkTally abertos no instante em que sai uma versão, para nenhum deles ficar procurando.
//
//   GitHub (webhook de release) → POST /github → Hub → WebSocket /live → cada OkTally
//
// O recado é só o número do build. Quem baixa e confere a assinatura continua sendo o Sparkle:
// um recado falso no máximo provoca uma busca à toa.
import { DurableObject } from "cloudflare:workers";

const FEED = "https://github.com/OkamiOps/OkTally/releases/latest/download/appcast.xml";
const TRIES = 30;
const RETRY_MS = 10_000;

export default {
  async fetch(request, env) {
    const { pathname } = new URL(request.url);
    const hub = env.HUB.get(env.HUB.idFromName("oktally"));

    if (pathname === "/live") {
      if (request.headers.get("Upgrade") !== "websocket") return new Response("WebSocket only", { status: 426 });
      return hub.fetch(request);
    }
    if (pathname === "/github" && request.method === "POST") {
      if (Number(request.headers.get("Content-Length") ?? 0) > 1_000_000) return new Response(null, { status: 413 });
      const body = await request.arrayBuffer();
      if (!(await isSigned(body, request.headers.get("X-Hub-Signature-256"), env.GITHUB_WEBHOOK_SECRET))) {
        return new Response(null, { status: 401 });
      }
      if (request.headers.get("X-GitHub-Event") !== "release") return new Response("ignored");
      await hub.releaseIsOut();
      return new Response("ok", { status: 202 });
    }
    return new Response(null, { status: 404 });
  },
};

async function isSigned(body, header, secret) {
  const hex = /^sha256=([0-9a-f]{64})$/.exec(header ?? "")?.[1];
  if (!hex || !secret) return false;
  const key = await crypto.subtle.importKey("raw", new TextEncoder().encode(secret), { name: "HMAC", hash: "SHA-256" }, false, ["verify"]);
  return crypto.subtle.verify("HMAC", key, Uint8Array.from(hex.match(/../g), (byte) => parseInt(byte, 16)), body);
}

export class Hub extends DurableObject {
  // Hiberna com as conexões abertas: parado, não gasta nada.
  async fetch() {
    const { 0: client, 1: server } = new WebSocketPair();
    this.ctx.acceptWebSocket(server);
    // Quem esteve fora do ar fica sabendo ao voltar.
    const build = await this.ctx.storage.get("build");
    if (build) server.send(String(build));
    return new Response(null, { status: 101, webSocket: client });
  }

  async releaseIsOut() {
    await this.ctx.storage.put("tries", TRIES);
    await this.look();
  }

  alarm() { return this.look(); }

  /// O webhook chega antes de o feed novo aparecer: só avisa depois de vê-lo no ar.
  async look() {
    const known = (await this.ctx.storage.get("build")) ?? 0;
    let build = 0;
    try {
      const feed = await fetch(FEED, { cache: "no-store" });
      if (feed.ok) build = Number(/<sparkle:version>(\d+)<\/sparkle:version>/.exec(await feed.text())?.[1] ?? 0);
    } catch {}
    if (build > known) {
      await this.ctx.storage.put({ build, tries: 0 });
      for (const socket of this.ctx.getWebSockets()) try { socket.send(String(build)); } catch {}
      return;
    }
    const tries = ((await this.ctx.storage.get("tries")) ?? 0) - 1;
    await this.ctx.storage.put("tries", tries);
    if (tries > 0) await this.ctx.storage.setAlarm(Date.now() + RETRY_MS);
  }

  webSocketMessage() {}
  webSocketClose(socket) { try { socket.close(); } catch {} }
}
