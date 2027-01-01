// Pengganti Caddy: /ws/* ke gateway (4000), selain itu ke web (3000).
import http from "node:http";
import net from "node:net";

const LISTEN = Number(process.env.PROXY_PORT || 8080);
const HOST = "127.0.0.1";
const WEB = 3000;
const GATEWAY = 4000;

const targetFor = (url) => (url.startsWith("/ws/") ? GATEWAY : WEB);

function forwardedHeaders(req) {
  return {
    "x-forwarded-for": req.socket.remoteAddress || "",
    "x-forwarded-proto": "https",
    "x-forwarded-host": req.headers.host || "",
  };
}

const server = http.createServer((req, res) => {
  const headers = { ...req.headers, ...forwardedHeaders(req) };
  const up = http.request(
    { host: HOST, port: targetFor(req.url), path: req.url, method: req.method, headers },
    (upRes) => {
      res.writeHead(upRes.statusCode || 502, upRes.headers);
      upRes.pipe(res);
    },
  );
  up.on("error", () => {
    if (!res.headersSent) res.writeHead(502, { "content-type": "text/plain" });
    res.end("bad gateway");
  });
  req.pipe(up);
});

// WebSocket: teruskan koneksi mentah.
server.on("upgrade", (req, socket, head) => {
  const upSocket = net.connect(targetFor(req.url), HOST, () => {
    const headers = { ...forwardedHeaders(req) };
    let raw = `${req.method} ${req.url} HTTP/${req.httpVersion}\r\n`;
    for (let i = 0; i < req.rawHeaders.length; i += 2) {
      raw += `${req.rawHeaders[i]}: ${req.rawHeaders[i + 1]}\r\n`;
    }
    for (const [k, v] of Object.entries(headers)) raw += `${k}: ${v}\r\n`;
    upSocket.write(raw + "\r\n");
    if (head && head.length) upSocket.write(head);
    socket.pipe(upSocket).pipe(socket);
  });
  upSocket.on("error", () => socket.destroy());
  socket.on("error", () => upSocket.destroy());
});

server.listen(LISTEN, HOST, () => console.log(`proxy ${HOST}:${LISTEN}`));
