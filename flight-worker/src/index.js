// OurSky flight worker
// ---------------------
// Looks up flights for the Visit card and keeps a travel-day Live Activity up to date.
//
//   GET    /v1/flight?ident=AC856&date=2026-12-12   → normalized flight (or {state:"too_early"})
//   POST   /v1/track   {faFlightId, pushToken, sandbox}  → start pushing Live Activity updates
//   DELETE /v1/track   {pushToken}                        → stop
//   cron (every 5 min)                                    → re-check tracked flights, push changes
//
// Every request needs the header  X-OurSky-Token: <APP_TOKEN>.
// Flight data comes from FlightAware AeroAPI (FLIGHT_PROVIDER = "flightaware"). The provider is
// isolated in `providers` so another one (e.g. AeroDataBox) can be added without touching the app.

const JSON_HEADERS = { "content-type": "application/json; charset=utf-8" };

export default {
  async fetch(request, env) {
    try {
      if (request.headers.get("x-oursky-token") !== env.APP_TOKEN) return json({ error: "unauthorized" }, 401);
      const url = new URL(request.url);

      if (url.pathname === "/v1/flight" && request.method === "GET") {
        return await getFlight(url, env);
      }
      if (url.pathname === "/v1/track" && request.method === "POST") {
        const body = await request.json();
        return await startTracking(body, env);
      }
      if (url.pathname === "/v1/track" && request.method === "DELETE") {
        const body = await request.json();
        if (body.pushToken) await env.FLIGHTS.delete(`track:${body.pushToken}`);
        return json({ ok: true });
      }
      return json({ error: "not found" }, 404);
    } catch (err) {
      console.error(err);
      return json({ error: "server error", detail: String(err) }, 500);
    }
  },

  async scheduled(_event, env, ctx) {
    ctx.waitUntil(checkTrackedFlights(env));
  },
};

// ───────────────────────── Lookup ─────────────────────────

async function getFlight(url, env) {
  const ident = (url.searchParams.get("ident") || "").toUpperCase().replace(/[^A-Z0-9]/g, "");
  const date = url.searchParams.get("date") || ""; // yyyy-MM-dd, the visit day
  if (!/^[A-Z0-9]{3,8}$/.test(ident) || !/^\d{4}-\d{2}-\d{2}$/.test(date)) {
    return json({ error: "bad request" }, 400);
  }

  // AeroAPI only knows flights from 10 days ago to 2 days ahead.
  const dayStart = Date.parse(`${date}T00:00:00Z`);
  const now = Date.now();
  const latestLookup = now + 2 * 86400e3;
  if (dayStart - 86400e3 > latestLookup) {
    return json({ state: "too_early", availableFrom: Math.floor((dayStart - 3 * 86400e3) / 1000) });
  }

  // Cache each lookup for 10 minutes so opening the app repeatedly doesn't cost anything.
  const cacheKey = `cache:${ident}:${date}`;
  const cached = await env.FLIGHTS.get(cacheKey, "json");
  if (cached) return json(cached);

  const provider = providers[env.FLIGHT_PROVIDER || "flightaware"];
  const flights = await provider.byIdent(ident, dayStart, env);
  const chosen = pickFlight(flights, date);
  const result = chosen ? { state: "found", flight: chosen } : { state: "not_found" };
  await env.FLIGHTS.put(cacheKey, JSON.stringify(result), { expirationTtl: 600 });
  return json(result);
}

// The visit day is usually the arrival day; fall back to the departure day, then the nearest.
function pickFlight(flights, date) {
  if (!flights.length) return null;
  const localDay = (epoch, tz) =>
    epoch ? new Intl.DateTimeFormat("en-CA", { timeZone: tz || "UTC" }).format(new Date(epoch * 1000)) : "";
  return (
    flights.find((f) => localDay(f.arrSched, f.destination.tz) === date) ||
    flights.find((f) => localDay(f.depSched, f.origin.tz) === date) ||
    flights.slice().sort((a, b) => Math.abs((a.depSched || 0) * 1000 - Date.parse(date)) - Math.abs((b.depSched || 0) * 1000 - Date.parse(date)))[0]
  );
}

// ───────────────────────── Tracking ─────────────────────────

async function startTracking(body, env) {
  const { faFlightId, pushToken } = body;
  if (!faFlightId || !pushToken) return json({ error: "bad request" }, 400);
  const record = {
    faFlightId,
    sandbox: !!body.sandbox,
    lastHash: "",
    nextCheck: 0,
    createdAt: Date.now(),
  };
  // Expires on its own after 3 days in case the app never says stop.
  await env.FLIGHTS.put(`track:${pushToken}`, JSON.stringify(record), { expirationTtl: 3 * 86400 });
  return json({ ok: true });
}

async function checkTrackedFlights(env) {
  const provider = providers[env.FLIGHT_PROVIDER || "flightaware"];
  const now = Date.now();
  let cursor;
  // Several phones can follow the same flight: look each flight up once per run.
  const fetched = new Map();
  do {
    const page = await env.FLIGHTS.list({ prefix: "track:", cursor });
    cursor = page.list_complete ? undefined : page.cursor;
    for (const key of page.keys) {
      const pushToken = key.name.slice("track:".length);
      const record = await env.FLIGHTS.get(key.name, "json");
      if (!record || record.nextCheck > now) continue;

      if (!fetched.has(record.faFlightId)) {
        fetched.set(record.faFlightId, await provider.byId(record.faFlightId, env).catch(() => null));
      }
      const flight = fetched.get(record.faFlightId);
      if (!flight) {
        record.nextCheck = now + 10 * 60e3;
        await env.FLIGHTS.put(key.name, JSON.stringify(record), { expirationTtl: 3 * 86400 });
        continue;
      }

      const state = contentState(flight);
      const hash = JSON.stringify({ ...state, updatedAt: 0 });
      const finished = ["arrived", "cancelled"].includes(flight.phase) || (flight.phase === "landed" && flight.arrActual && now / 1000 - flight.arrActual > 1800);

      let status = 200;
      if (finished) {
        status = await pushLiveActivity(env, pushToken, record.sandbox, {
          event: "end",
          "content-state": state,
          "dismissal-date": Math.floor(now / 1000) + 2 * 3600,
          ...(hash !== record.lastHash ? { alert: alertFor(flight, record.lastHash) } : {}),
        });
        await env.FLIGHTS.delete(key.name);
        continue;
      }

      if (hash !== record.lastHash) {
        const alert = record.lastHash ? alertFor(flight, record.lastHash) : null;
        status = await pushLiveActivity(env, pushToken, record.sandbox, {
          event: "update",
          "content-state": state,
          "stale-date": Math.floor(now / 1000) + 45 * 60,
          ...(alert ? { alert } : {}),
        });
        record.lastHash = hash;
      }
      if (status === 410 || status === 400) {
        // The Live Activity is gone (ended by the user or expired).
        await env.FLIGHTS.delete(key.name);
        continue;
      }
      record.nextCheck = now + checkInterval(flight, now) * 60e3;
      await env.FLIGHTS.put(key.name, JSON.stringify(record), { expirationTtl: 3 * 86400 });
    }
  } while (cursor);
}

/// Minutes until the next check: often around takeoff and landing, rarely before.
function checkInterval(f, now) {
  const t = now / 1000;
  const dep = f.depActual || f.depEst || f.depSched || 0;
  const arr = f.arrEst || f.arrSched || 0;
  if (f.phase === "airborne" || f.phase === "departed") return Math.abs(arr - t) < 3600 ? 5 : 15;
  if (dep - t < 3 * 3600) return 5;
  return 30;
}

/// What the Live Activity shows. Keys must match FlightActivityAttributes.ContentState in the app.
function contentState(f) {
  return {
    phase: f.phase,
    status: f.status,
    depTime: f.depActual || f.depEst || f.depSched || 0,
    arrTime: f.arrActual || f.arrEst || f.arrSched || 0,
    gateDep: f.gateDep || null,
    gateArr: f.gateArr || null,
    termDep: f.termDep || null,
    progress: f.progress,
    delayMin: f.delayMin,
    updatedAt: Math.floor(Date.now() / 1000),
  };
}

/// A buzz only for changes people care about.
function alertFor(f, lastHash) {
  let prev = {};
  try { prev = JSON.parse(lastHash); } catch {}
  const route = `${f.origin.code} → ${f.destination.code}`;
  if (f.phase === "cancelled") return { title: `${f.ident} cancelled`, body: `${route} has been cancelled.` };
  if (prev.phase !== f.phase && (f.phase === "airborne" || f.phase === "departed")) return { title: `${f.ident} took off`, body: `${route} is in the air.` };
  if (prev.phase !== f.phase && (f.phase === "landed" || f.phase === "arrived")) return { title: `${f.ident} landed`, body: `Landed in ${f.destination.city || f.destination.code}.` };
  if (Math.abs((f.delayMin || 0) - (prev.delayMin || 0)) >= 15) return { title: `${f.ident} ${f.delayMin > 0 ? `delayed ${f.delayMin} min` : "back on time"}`, body: route };
  if (f.gateDep && prev.gateDep && f.gateDep !== prev.gateDep) return { title: `${f.ident} gate change`, body: `Now departing from gate ${f.gateDep}.` };
  return null;
}

// ───────────────────────── Providers ─────────────────────────

const providers = {
  flightaware: {
    async byIdent(ident, dayStart, env) {
      const now = Date.now();
      // Window around the visit day, clipped to what AeroAPI allows (−10 d … +2 d).
      const start = new Date(Math.max(dayStart - 86400e3, now - 9.9 * 86400e3)).toISOString().slice(0, 19) + "Z";
      const end = new Date(Math.min(dayStart + 2 * 86400e3, now + 1.99 * 86400e3)).toISOString().slice(0, 19) + "Z";
      const data = await aeroapi(`/flights/${encodeURIComponent(ident)}?ident_type=designator&start=${start}&end=${end}`, env);
      return (data.flights || []).map(normalizeFA);
    },
    async byId(faFlightId, env) {
      const data = await aeroapi(`/flights/${encodeURIComponent(faFlightId)}?ident_type=fa_flight_id`, env);
      const f = (data.flights || [])[0];
      return f ? normalizeFA(f) : null;
    },
  },
};

async function aeroapi(path, env) {
  const res = await fetch(`https://aeroapi.flightaware.com/aeroapi${path}`, {
    headers: { "x-apikey": env.AEROAPI_KEY, accept: "application/json" },
  });
  if (!res.ok) throw new Error(`AeroAPI ${res.status}: ${await res.text()}`);
  return res.json();
}

const epoch = (iso) => (iso ? Math.floor(Date.parse(iso) / 1000) : null);

function normalizeFA(f) {
  const airport = (a) => ({
    code: (a && (a.code_iata || a.code_icao || a.code)) || "",
    city: (a && a.city) || "",
    name: (a && a.name) || "",
    tz: (a && a.timezone) || "UTC",
  });
  const depActual = epoch(f.actual_out) || epoch(f.actual_off);
  const arrActual = epoch(f.actual_in) || epoch(f.actual_on);
  let phase = "scheduled";
  if (f.cancelled) phase = "cancelled";
  else if (f.diverted) phase = "diverted";
  else if (epoch(f.actual_in)) phase = "arrived";
  else if (epoch(f.actual_on)) phase = "landed";
  else if (epoch(f.actual_off)) phase = "airborne";
  else if (epoch(f.actual_out)) phase = "departed";
  const delaySec = phase === "scheduled" ? f.departure_delay : (f.arrival_delay ?? f.departure_delay);
  const ident = f.ident_iata ? f.ident_iata.replace(/^([A-Z0-9]{2})(\d+)$/, "$1 $2") : f.ident;
  return {
    ident,
    faFlightId: f.fa_flight_id,
    airline: f.operator_iata || f.operator || "",
    origin: airport(f.origin),
    destination: airport(f.destination),
    depSched: epoch(f.scheduled_out) || epoch(f.scheduled_off),
    depEst: epoch(f.estimated_out) || epoch(f.estimated_off),
    depActual,
    arrSched: epoch(f.scheduled_in) || epoch(f.scheduled_on),
    arrEst: epoch(f.estimated_in) || epoch(f.estimated_on),
    arrActual,
    gateDep: f.gate_origin || null,
    gateArr: f.gate_destination || null,
    termDep: f.terminal_origin || null,
    termArr: f.terminal_destination || null,
    baggage: f.baggage_claim || null,
    status: f.status || "",
    phase,
    progress: Math.max(0, Math.min(100, f.progress_percent || 0)),
    delayMin: Math.round((delaySec || 0) / 60),
  };
}

// ───────────────────────── APNs (Live Activity pushes) ─────────────────────────

async function pushLiveActivity(env, pushToken, sandbox, aps) {
  const host = sandbox ? "api.sandbox.push.apple.com" : "api.push.apple.com";
  const payload = { aps: { timestamp: Math.floor(Date.now() / 1000), ...aps } };
  const res = await fetch(`https://${host}/3/device/${pushToken}`, {
    method: "POST",
    headers: {
      authorization: `bearer ${await apnsJWT(env)}`,
      "apns-push-type": "liveactivity",
      "apns-topic": `${env.APNS_BUNDLE_ID}.push-type.liveactivity`,
      "apns-priority": aps.alert || aps.event === "end" ? "10" : "5",
      "content-type": "application/json",
    },
    body: JSON.stringify(payload),
  });
  if (!res.ok) console.error("APNs", res.status, await res.text());
  return res.status;
}

// APNs tokens are valid for up to an hour; reuse one for 50 minutes.
let cachedJWT = null;
async function apnsJWT(env) {
  const now = Math.floor(Date.now() / 1000);
  if (cachedJWT && now - cachedJWT.iat < 50 * 60) return cachedJWT.token;
  const enc = (obj) => b64url(new TextEncoder().encode(JSON.stringify(obj)));
  const unsigned = `${enc({ alg: "ES256", kid: env.APNS_KEY_ID })}.${enc({ iss: env.APNS_TEAM_ID, iat: now })}`;
  const pem = env.APNS_KEY.replace(/-----[^-]+-----/g, "").replace(/\s+/g, "");
  const der = Uint8Array.from(atob(pem), (c) => c.charCodeAt(0));
  const key = await crypto.subtle.importKey("pkcs8", der, { name: "ECDSA", namedCurve: "P-256" }, false, ["sign"]);
  const sig = await crypto.subtle.sign({ name: "ECDSA", hash: "SHA-256" }, key, new TextEncoder().encode(unsigned));
  const token = `${unsigned}.${b64url(new Uint8Array(sig))}`;
  cachedJWT = { token, iat: now };
  return token;
}

function b64url(bytes) {
  let s = "";
  for (const b of bytes) s += String.fromCharCode(b);
  return btoa(s).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

function json(obj, status = 200) {
  return new Response(JSON.stringify(obj), { status, headers: JSON_HEADERS });
}
