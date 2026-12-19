// The aThinkThings sync server.
//
// It keeps every operation any device has made and hands them out in the order
// it received them. It does not change, merge or interpret them: the apps do
// that, so this can stay small.
//
//   POST /events                   { "events": [ ... ] }  ->  { "added": n }
//   GET  /events?after=N&limit=M   ->  { "events": [ ... ], "next": N, "more": bool }
//
// Every request needs the header `Authorization: Bearer <SYNC_TOKEN>`.

/** Operations in one POST. Kept under the 50 queries a free Worker may make. */
const MAX_PUSH = 40;
const DEFAULT_PULL = 100;
const MAX_PULL = 200;
/** Characters of one operation's data (a note revision is the largest). */
const MAX_DATA = 1_000_000;

export default {
  async fetch(request, env) {
    try {
      return await handle(request, env);
    } catch (error) {
      console.error(error);
      return reply({ error: 'Internal error' }, 500);
    }
  },
};

async function handle(request, env) {
  // Without a token anyone could read the data, so refuse everything.
  if (!env.SYNC_TOKEN) {
    return reply({ error: 'The server has no SYNC_TOKEN set' }, 503);
  }
  if (!(await authorized(request, env.SYNC_TOKEN))) {
    return reply({ error: 'Wrong token' }, 401, { 'www-authenticate': 'Bearer' });
  }

  if (new URL(request.url).pathname !== '/events') {
    return reply({ error: 'Not found' }, 404);
  }
  if (request.method === 'GET') return pull(new URL(request.url), env.DB);
  if (request.method === 'POST') return push(request, env.DB);
  return reply({ error: 'Method not allowed' }, 405, { allow: 'GET, POST' });
}

/** Compares digests, so that the time taken does not tell how much matched. */
async function authorized(request, token) {
  const header = request.headers.get('authorization') ?? '';
  const given = header.startsWith('Bearer ') ? header.slice(7) : '';
  const [a, b] = await Promise.all([digest(given), digest(token)]);
  return crypto.subtle.timingSafeEqual(a, b);
}

const digest = (text) =>
  crypto.subtle.digest('SHA-256', new TextEncoder().encode(text));

async function pull(url, db) {
  const after = whole(url.searchParams.get('after') ?? '0');
  const limit = whole(url.searchParams.get('limit') ?? String(DEFAULT_PULL));
  if (after === null || limit === null || limit < 1) {
    return reply({ error: 'after and limit must be whole numbers' }, 400);
  }
  const count = Math.min(limit, MAX_PULL);

  // One more than asked for tells whether there is another page.
  const { results } = await db
    .prepare(
      'SELECT seq, id, at, zone, type, item_id, data FROM events ' +
        'WHERE seq > ?1 ORDER BY seq LIMIT ?2',
    )
    .bind(after, count + 1)
    .all();
  const rows = results.slice(0, count);
  const next = rows.length > 0 ? rows[rows.length - 1].seq : after;

  // `data` was checked to be JSON when it was stored, and a free Worker has only
  // 10 ms of CPU time, so it is not parsed and written out again.
  const events = rows
    .map(
      (r) =>
        `{"id":${JSON.stringify(r.id)},"at":${JSON.stringify(r.at)},` +
        `"tz":${JSON.stringify(r.zone)},"type":${JSON.stringify(r.type)},` +
        `"item":${JSON.stringify(r.item_id)},"data":${r.data}}`,
    )
    .join(',');
  return new Response(
    `{"events":[${events}],"next":${next},"more":${results.length > count}}`,
    { headers: JSON_HEADERS },
  );
}

async function push(request, db) {
  let body;
  try {
    body = await request.json();
  } catch {
    return reply({ error: 'The body is not JSON' }, 400);
  }
  const events = body?.events;
  if (!Array.isArray(events) || events.length < 1 || events.length > MAX_PUSH) {
    return reply({ error: `Send between 1 and ${MAX_PUSH} events` }, 400);
  }

  const rows = [];
  for (const event of events) {
    const row = check(event);
    if (typeof row === 'string') return reply({ error: row }, 400);
    rows.push(row);
  }

  // An operation already held is ignored, so a request can be sent again.
  const insert = db.prepare(
    'INSERT OR IGNORE INTO events(id, at, zone, type, item_id, data) ' +
      'VALUES (?1, ?2, ?3, ?4, ?5, ?6)',
  );
  const results = await db.batch(rows.map((row) => insert.bind(...row)));
  const added = results.reduce((sum, r) => sum + (r.meta.changes ?? 0), 0);
  return reply({ added });
}

/** The columns for an event, or a sentence saying what is wrong with it. */
function check(event) {
  if (event === null || typeof event !== 'object') {
    return 'An event is not an object';
  }
  const { id, at, tz, type, item, data } = event;
  const text = (value, max) =>
    typeof value === 'string' && value.length > 0 && value.length <= max;

  if (!text(id, 64)) return 'An event has no valid id';
  if (!text(at, 40) || Number.isNaN(Date.parse(at))) return `Bad time in ${id}`;
  if (!text(tz, 64)) return `Bad zone in ${id}`;
  if (!text(type, 64)) return `Bad type in ${id}`;
  if (!text(item, 64)) return `Bad item in ${id}`;
  if (data === null || typeof data !== 'object' || Array.isArray(data)) {
    return `Bad data in ${id}`;
  }
  const json = JSON.stringify(data);
  if (json.length > MAX_DATA) return `The data in ${id} is too large`;
  return [id, at, tz, type, item, json];
}

/** A non-negative whole number written out in digits, or null. */
const whole = (text) => (/^\d{1,15}$/.test(text) ? Number(text) : null);

const JSON_HEADERS = {
  'content-type': 'application/json',
  'cache-control': 'no-store',
};

const reply = (body, status = 200, headers = {}) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { ...JSON_HEADERS, ...headers },
  });
