import { PrismaClient } from "@prisma/client";
import { randomBytes, createHash } from "node:crypto";
import { writeFileSync } from "node:fs";
import os from "node:os";
const db = new PrismaClient();
const id = randomBytes(16).toString("hex"), secret = randomBytes(32).toString("base64url");
const auth = { tokenId: id, tokenHash: createHash("sha256").update(secret).digest("hex") };
const loc = await db.location.findFirst();
const node = await db.node.upsert({ where: { name: "lokal" }, update: auth,
  create: { name: "lokal", locationId: loc.id, memoryMb: Math.floor(os.totalmem() / 1048576), diskMb: 10240, ...auth } });
await db.allocation.createMany({ skipDuplicates: true,
  data: Array.from({ length: 10 }, (_, i) => ({ nodeId: node.id, ip: "0.0.0.0", port: 25565 + i })) });
writeFileSync(process.env.KV_ROOT+"/daemon.json", JSON.stringify({ panelUrl: "http://127.0.0.1:4000", token: `${id}.${secret}`, dataDir: process.env.KV_ROOT+"/data" }), { mode: 0o600 });
await db.$disconnect();
