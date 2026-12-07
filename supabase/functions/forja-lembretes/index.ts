// @ts-nocheck
// Forja: lembretes no celular (Supabase Edge Function).
// O pg_cron chama esta função a cada 15 minutos. Ela olha o dia de cada jogador que ativou os lembretes
// e envia no máximo 3 notificações por dia, só quando faz sentido (água abaixo da meta, sem treino, etc.).
// Também atende o botão "Enviar teste" do app (POST {action:"test"} com o login do jogador).
// Implementa Web Push (RFC 8291, aes128gcm) e VAPID (RFC 8292) só com WebCrypto, sem bibliotecas.

const env = (k) => (typeof Deno !== "undefined" ? Deno.env.get(k) : globalThis.process?.env?.[k]) || "";
const SB_URL = env("SUPABASE_URL");
const SB_KEY = env("SUPABASE_SERVICE_ROLE_KEY");
const APP_URL = "https://a-forja-app.github.io/forja/";
const enc = new TextEncoder();

// ---------- utilidades ----------
export const b64u = (buf) => {
  const b = buf instanceof Uint8Array ? buf : new Uint8Array(buf);
  let s = "";
  for (const x of b) s += String.fromCharCode(x);
  return btoa(s).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
};
export const ub64 = (str) => {
  str = String(str).replace(/-/g, "+").replace(/_/g, "/");
  while (str.length % 4) str += "=";
  const bin = atob(str);
  const out = new Uint8Array(bin.length);
  for (let i = 0; i < bin.length; i++) out[i] = bin.charCodeAt(i);
  return out;
};
const concat = (...arrs) => {
  const out = new Uint8Array(arrs.reduce((a, x) => a + x.length, 0));
  let i = 0;
  for (const a of arrs) { out.set(a, i); i += a.length; }
  return out;
};
async function hkdf(salt, ikm, info, len) {
  const key = await crypto.subtle.importKey("raw", ikm, "HKDF", false, ["deriveBits"]);
  return new Uint8Array(await crypto.subtle.deriveBits({ name: "HKDF", hash: "SHA-256", salt, info }, key, len * 8));
}

// ---------- VAPID ----------
export async function generateVapid() {
  const kp = await crypto.subtle.generateKey({ name: "ECDSA", namedCurve: "P-256" }, true, ["sign", "verify"]);
  const privateJwk = await crypto.subtle.exportKey("jwk", kp.privateKey);
  const raw = new Uint8Array(await crypto.subtle.exportKey("raw", kp.publicKey));
  return { publicKey: b64u(raw), privateJwk };
}
export async function vapidAuth(endpoint, vapid, subject) {
  const aud = new URL(endpoint).origin;
  const header = b64u(enc.encode(JSON.stringify({ typ: "JWT", alg: "ES256" })));
  const claims = b64u(enc.encode(JSON.stringify({ aud, exp: Math.floor(Date.now() / 1000) + 12 * 3600, sub: subject })));
  const key = await crypto.subtle.importKey("jwk", vapid.privateJwk, { name: "ECDSA", namedCurve: "P-256" }, false, ["sign"]);
  const sig = new Uint8Array(await crypto.subtle.sign({ name: "ECDSA", hash: "SHA-256" }, key, enc.encode(`${header}.${claims}`)));
  return `vapid t=${header}.${claims}.${b64u(sig)}, k=${vapid.publicKey}`;
}

// ---------- criptografia da mensagem (aes128gcm) ----------
export async function encryptPayload(text, p256dh, auth) {
  const uaPub = ub64(p256dh), authSecret = ub64(auth);
  const as = await crypto.subtle.generateKey({ name: "ECDH", namedCurve: "P-256" }, true, ["deriveBits"]);
  const asPub = new Uint8Array(await crypto.subtle.exportKey("raw", as.publicKey));
  const uaKey = await crypto.subtle.importKey("raw", uaPub, { name: "ECDH", namedCurve: "P-256" }, false, []);
  const shared = new Uint8Array(await crypto.subtle.deriveBits({ name: "ECDH", public: uaKey }, as.privateKey, 256));
  const ikm = await hkdf(authSecret, shared, concat(enc.encode("WebPush: info\0"), uaPub, asPub), 32);
  const salt = crypto.getRandomValues(new Uint8Array(16));
  const cek = await hkdf(salt, ikm, enc.encode("Content-Encoding: aes128gcm\0"), 16);
  const nonce = await hkdf(salt, ikm, enc.encode("Content-Encoding: nonce\0"), 12);
  const key = await crypto.subtle.importKey("raw", cek, "AES-GCM", false, ["encrypt"]);
  const ct = new Uint8Array(await crypto.subtle.encrypt({ name: "AES-GCM", iv: nonce }, key, concat(enc.encode(text), new Uint8Array([2]))));
  const rs = new Uint8Array(4);
  new DataView(rs.buffer).setUint32(0, 4096);
  return concat(salt, rs, new Uint8Array([asPub.length]), asPub, ct);
}
export async function sendPush(sub, payload, vapid, fetcher = fetch) {
  const body = await encryptPayload(JSON.stringify(payload), sub.p256dh, sub.auth);
  const res = await fetcher(sub.endpoint, {
    method: "POST",
    headers: {
      "Content-Encoding": "aes128gcm",
      "Content-Type": "application/octet-stream",
      TTL: "43200",
      Urgency: "normal",
      Authorization: await vapidAuth(sub.endpoint, vapid, APP_URL),
    },
    body,
  });
  return res.status;
}

// ---------- quando lembrar ----------
export function localParts(tz, now = new Date()) {
  let f;
  try { f = new Intl.DateTimeFormat("en-CA", { timeZone: tz || "America/Sao_Paulo", year: "numeric", month: "2-digit", day: "2-digit", hour: "2-digit", minute: "2-digit", hour12: false }); }
  catch (_) { f = new Intl.DateTimeFormat("en-CA", { timeZone: "America/Sao_Paulo", year: "numeric", month: "2-digit", day: "2-digit", hour: "2-digit", minute: "2-digit", hour12: false }); }
  const p = Object.fromEntries(f.formatToParts(now).map((x) => [x.type, x.value]));
  return { date: `${p.year}-${p.month}-${p.day}`, mins: (Number(p.hour) % 24) * 60 + Number(p.minute) };
}
const daysBetween = (a, b) => Math.round((Date.parse(b + "T00:00:00Z") - Date.parse(a + "T00:00:00Z")) / 864e5);
const litros = (ml) => (ml / 1000).toLocaleString("pt-BR", { maximumFractionDigits: 2 }) + " L";

export function decide(sub, data, now = new Date()) {
  if (!data || !data.today || !data.today.d) return null;
  const { date, mins } = localParts(sub.tz, now);
  const prefs = { agua: true, treino: true, noite: true, saudade: true, ...(sub.prefs || {}) };
  const sent = sub.sent && sub.sent.date === date ? sub.sent.slots || [] : [];
  if (sent.length >= 3) return null;
  const t = data.today, gap = daysBetween(t.d, date), opened = gap === 0;
  const kg = data.weights && data.weights.length ? Number(data.weights[data.weights.length - 1].kg) || 70 : 70;
  const goal = Math.round((kg * 35) / 250) * 250;
  const water = opened ? Number(t.waterMl) || 0 : 0;
  // só conta exercício marcado como feito (✓); linhas antigas sem o campo contam
  const trained = opened && ((t.ex || []).some((e) => e.done !== false && e.reps > 0 && (e.kg > 0 || e.bw)) || (Number(t.cardio) || 0) >= 20);
  const rest = opened && !!t.rest;
  const meals = opened ? Object.values(t.meals || {}).filter((a) => Array.isArray(a) && a.length).length : 0;
  const g = data.game || {};
  const streak = Number(g.streak) || 0, shields = Math.max(0, Math.min(2, Number(g.shields) || 0));
  // o dia conta para o streak? treino, descanso (até 2 seguidos) ou "dia cuidado" (meta de água + 2 refeições)
  const counts = trained || (rest && (Number(g.restRun) || 0) < 2) || (water >= goal && meals >= 2);
  const url = "./?src=push";
  const slots = [
    { key: "agua1", from: 600, to: 720, ok: prefs.agua && gap < 2 && water < goal * 0.3,
      msg: { title: "💧 Hora do primeiro copo", body: "Seu personagem acordou com sede. Registre 500 ml e ele já fica mais disposto." } },
    { key: "agua2", from: 900, to: 1020, ok: prefs.agua && gap < 2 && water < goal * 0.6,
      msg: { title: "💧 Como está a água hoje?", body: `Você está em ${litros(water)} de ${litros(goal)}. Mais um copo e seu personagem agradece.` } },
    // a partir das 19h, streak de 3+ dias e o dia ainda não conta
    { key: "streak", from: 1140, to: 1380, ok: prefs.treino && gap < 2 && streak >= 3 && !counts,
      msg: shields > 0
        ? { title: `🛡️ Seu streak de ${streak} dias vai gastar um escudo`, body: "Treine, marque descanso ou bata a água + 2 refeições para guardar o escudo." }
        : { title: `🔥 Seu streak de ${streak} dias acaba hoje`, body: "Treine, marque descanso ou bata a meta de água + 2 refeições para manter a sequência." } },
    { key: "treino", from: 1080, to: 1200, ok: prefs.treino && gap < 2 && !trained && !rest && streak < 3,
      msg: streak >= 2
        ? { title: `🔥 Seu streak de ${streak} dias está em jogo`, body: "Treine hoje ou marque descanso planejado para não perder a sequência." }
        : { title: "🏋️ Bora treinar hoje?", body: "Cada treino registrado deixa seu personagem mais forte. Até 20 minutos de cardio contam." } },
    { key: "saudade", from: 1140, to: 1260, ok: prefs.saudade && gap >= 2 && gap <= 14,
      msg: { title: "😴 Seu personagem está ficando apagado", body: `Faz ${gap} dias que vocês não se falam. Um copo d'água registrado já começa a reacender.` } },
    { key: "noite", from: 1260, to: 1350, ok: prefs.noite && gap < 2 && (meals < 2 || water < goal),
      msg: meals < 2
        ? { title: "🌙 Feche o dia com chave de ouro", body: "Registre suas refeições de hoje antes de dormir: elas valem XP e mudam o corpo do personagem." }
        : { title: "🌙 Falta pouco para a meta de água", body: `Você está em ${litros(water)} de ${litros(goal)}. Fecha o dia bem hidratado?` } },
  ];
  for (const s of slots) {
    if (!sent.includes(s.key) && mins >= s.from && mins < s.to && s.ok) {
      return { key: s.key, date, payload: { ...s.msg, url, tag: s.key }, sent: { date, slots: [...sent, s.key] } };
    }
  }
  return null;
}

// ---------- banco ----------
async function rest(path, opts = {}) {
  const r = await fetch(`${SB_URL}/rest/v1/${path}`, {
    ...opts,
    headers: { apikey: SB_KEY, Authorization: `Bearer ${SB_KEY}`, "Content-Type": "application/json", ...(opts.headers || {}) },
  });
  if (!r.ok) throw new Error(`${path.split("?")[0]}: ${r.status} ${await r.text()}`);
  const txt = await r.text();
  return txt ? JSON.parse(txt) : null;
}
async function getConfig() {
  const rows = await rest("push_config?id=eq.1&select=*");
  const cfg = rows && rows[0];
  if (!cfg) throw new Error("push_config vazio: rode o arquivo reminders.sql");
  if (!cfg.vapid_public || !cfg.vapid_private_jwk) {
    const v = await generateVapid();
    await rest("push_config?id=eq.1", { method: "PATCH", body: JSON.stringify({ vapid_public: v.publicKey, vapid_private_jwk: v.privateJwk }) });
    cfg.vapid_public = v.publicKey;
    cfg.vapid_private_jwk = v.privateJwk;
  }
  await rest("app_public", { method: "POST", headers: { Prefer: "resolution=merge-duplicates" }, body: JSON.stringify({ key: "vapid_public", value: cfg.vapid_public }) });
  return cfg;
}
const dropSub = (endpoint) => rest(`push_subs?endpoint=eq.${encodeURIComponent(endpoint)}`, { method: "DELETE" });

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type, x-cron-secret",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const json = (o, status = 200) => new Response(JSON.stringify(o), { status, headers: { ...cors, "Content-Type": "application/json" } });

export async function handle(req) {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  const cfg = await getConfig();
  const vapid = { publicKey: cfg.vapid_public, privateJwk: cfg.vapid_private_jwk };
  let body = {};
  try { body = await req.json(); } catch (_) { /* corpo vazio */ }

  // Botão "Enviar teste" do app
  if (body.action === "test") {
    const u = await fetch(`${SB_URL}/auth/v1/user`, { headers: { apikey: SB_KEY, Authorization: req.headers.get("Authorization") || "" } });
    if (!u.ok) return json({ error: "login necessário" }, 401);
    const user = await u.json();
    const subs = (await rest(`push_subs?user_id=eq.${user.id}&select=*`)) || [];
    let sent = 0;
    for (const s of subs) {
      const st = await sendPush(s, { title: "🔥 Lembretes ligados!", body: "É assim que a Forja vai te lembrar de cuidar do seu personagem.", url: "./?src=push", tag: "teste" }, vapid);
      if (st === 404 || st === 410) await dropSub(s.endpoint);
      else if (st < 300) sent++;
    }
    return json({ sent, devices: subs.length });
  }

  // Rodada automática (pg_cron)
  if (!cfg.cron_secret || req.headers.get("x-cron-secret") !== cfg.cron_secret) return json({ error: "não autorizado" }, 401);
  if (body.action === "setup") return json({ ok: true, vapid_public: cfg.vapid_public });
  const subs = (await rest("push_subs?select=*")) || [];
  if (!subs.length) return json({ checked: 0, sent: 0 });
  const ids = [...new Set(subs.map((s) => s.user_id))];
  const states = (await rest(`states?select=user_id,data&user_id=in.(${ids.join(",")})`)) || [];
  const byUser = Object.fromEntries(states.map((r) => [r.user_id, r.data]));
  let sent = 0, failed = 0;
  for (const s of subs) {
    const d = decide(s, byUser[s.user_id]);
    if (!d) continue;
    try {
      const st = await sendPush(s, d.payload, vapid);
      if (st === 404 || st === 410) { await dropSub(s.endpoint); continue; }
      if (st < 300) {
        sent++;
        await rest(`push_subs?endpoint=eq.${encodeURIComponent(s.endpoint)}`, { method: "PATCH", body: JSON.stringify({ sent: d.sent }) });
      } else failed++;
    } catch (_) { failed++; }
  }
  return json({ checked: subs.length, sent, failed });
}

if (typeof Deno !== "undefined") {
  Deno.serve((req) => handle(req).catch((e) => json({ error: String((e && e.message) || e) }, 500)));
}
