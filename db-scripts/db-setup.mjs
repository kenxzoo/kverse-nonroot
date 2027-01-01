// Dipakai installer non-root.
//   node db-setup.mjs role   -> membuat role & database kverse di PostgreSQL embedded
//   node db-setup.mjs admin  -> membuat/memperbarui akun admin (jalankan setelah db push)
import pg from "pg";
import { argon2id } from "hash-wasm";
import { randomBytes } from "node:crypto";

const mode = process.argv[2];

if (mode === "role") {
  const pw = process.env.DB_PASSWORD;
  const port = Number(process.env.PG_PORT || 5433);
  const c = new pg.Client({ host: "127.0.0.1", port, user: "postgres", password: pw, database: "postgres" });
  await c.connect();
  const role = await c.query("select 1 from pg_roles where rolname='kverse'");
  if (role.rowCount === 0) await c.query(`create role kverse login password '${pw}'`);
  else await c.query(`alter role kverse password '${pw}'`);
  const db = await c.query("select 1 from pg_database where datname='kverse'");
  if (db.rowCount === 0) await c.query("create database kverse owner kverse");
  await c.end();
  console.log("role & database kverse siap");
} else if (mode === "admin") {
  const { ADMIN_EMAIL: email, ADMIN_USER: username, ADMIN_PASS: password, DATABASE_URL } = process.env;
  // Parameter sama dengan apps/web/lib/password.ts
  const hash = await argon2id({
    password,
    salt: randomBytes(16),
    parallelism: 1,
    iterations: 2,
    memorySize: 19456,
    hashLength: 32,
    outputType: "encoded",
  });
  const c = new pg.Client({ connectionString: DATABASE_URL });
  await c.connect();
  await c.query(
    `update "User" set email=$1 where username=$2 and not exists (select 1 from "User" where email=$1)`,
    [email, username],
  );
  await c.query(
    `insert into "User"(id,email,username,"passwordHash",role,"updatedAt")
     values (gen_random_uuid(),$1,$2,$3,'ADMIN',now())
     on conflict (email) do update set "passwordHash"=excluded."passwordHash", role='ADMIN', "updatedAt"=now()`,
    [email, username, hash],
  );
  await c.end();
  console.log(`admin ${username} siap`);
} else {
  console.error("pakai: node db-setup.mjs role|admin");
  process.exit(1);
}
