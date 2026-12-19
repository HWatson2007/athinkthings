// Starts the Worker with `wrangler dev`, on a local copy of D1 in a temporary
// directory, and talks to it over HTTP. Nothing leaves this machine.
import assert from 'node:assert/strict';
import { spawn } from 'node:child_process';
import { mkdtempSync, rmSync } from 'node:fs';
import { createServer } from 'node:net';
import { tmpdir } from 'node:os';
import { dirname, join } from 'node:path';
import { after, before, describe, test } from 'node:test';
import { fileURLToPath } from 'node:url';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const TOKEN = 'a-token-for-the-tests-only';
const env = { ...process.env, CI: 'true', WRANGLER_SEND_METRICS: 'false' };

const freePort = () =>
  new Promise((resolve, reject) => {
    const probe = createServer().unref().on('error', reject);
    probe.listen(0, '127.0.0.1', () => {
      const { port } = probe.address();
      probe.close(() => resolve(port));
    });
  });

function wrangler(args, options = {}) {
  return spawn('pnpm', ['exec', 'wrangler', ...args], {
    cwd: root,
    env,
    detached: true,
    stdio: ['ignore', 'pipe', 'pipe'],
    ...options,
  });
}

function finished(child) {
  return new Promise((resolve, reject) => {
    let output = '';
    child.stdout.on('data', (chunk) => (output += chunk));
    child.stderr.on('data', (chunk) => (output += chunk));
    child.on('exit', (code) =>
      code === 0 ? resolve(output) : reject(new Error(`exit ${code}\n${output}`)),
    );
  });
}

/** A running Worker. [token] null leaves SYNC_TOKEN unset. */
async function start(token) {
  const dir = mkdtempSync(join(tmpdir(), 'att-server-'));
  await finished(
    wrangler(['d1', 'execute', 'athinkthings', '--local', '--persist-to', dir, '--file', 'schema.sql']),
  );
  const port = await freePort();
  const args = ['dev', '--local', '--ip', '127.0.0.1', '--port', String(port), '--persist-to', dir];
  if (token) args.push('--var', `SYNC_TOKEN:${token}`);
  const child = wrangler(args);
  let log = '';
  child.stdout.on('data', (chunk) => (log += chunk));
  child.stderr.on('data', (chunk) => (log += chunk));

  const url = `http://127.0.0.1:${port}`;
  for (let tries = 0; ; tries++) {
    try {
      await fetch(`${url}/events`);
      break;
    } catch {
      if (tries > 120) throw new Error(`The Worker did not start:\n${log}`);
      await new Promise((resolve) => setTimeout(resolve, 500));
    }
  }
  return {
    url,
    stop() {
      try {
        process.kill(-child.pid, 'SIGTERM');
      } catch {}
      rmSync(dir, { recursive: true, force: true });
    },
  };
}

const event = (n, data = { kind: 'task', title: `Task ${n}` }) => ({
  id: `event-${String(n).padStart(3, '0')}`,
  at: `2026-11-27T01:00:00.${String(n).padStart(6, '0')}Z`,
  tz: 'Asia/Shanghai',
  type: 'item.create',
  item: `item-${n}`,
  data,
});

describe('the sync server', () => {
  let server;
  before(async () => {
    server = await start(TOKEN);
  });
  after(() => server?.stop());

  const call = (path, { method = 'GET', body, token = TOKEN } = {}) =>
    fetch(server.url + path, {
      method,
      headers: {
        ...(token ? { authorization: `Bearer ${token}` } : {}),
        ...(body ? { 'content-type': 'application/json' } : {}),
      },
      body: body === undefined ? undefined : JSON.stringify(body),
    });
  const push = (events) => call('/events', { method: 'POST', body: { events } });

  test('refuses requests without the right token', async () => {
    for (const token of [null, 'wrong', TOKEN + 'x', TOKEN.slice(0, -1)]) {
      const response = await call('/events', { token });
      assert.equal(response.status, 401, `token ${token}`);
    }
    // A wrong token learns nothing about which paths exist.
    assert.equal((await call('/anything', { token: 'wrong' })).status, 401);
  });

  test('answers 404 and 405 to a request that is allowed', async () => {
    assert.equal((await call('/anything')).status, 404);
    assert.equal((await call('/events', { method: 'DELETE' })).status, 405);
  });

  test('keeps what is pushed and hands it out in the order received', async () => {
    const first = [event(1), event(2), event(3)];
    const response = await push(first);
    assert.equal(response.status, 200);
    assert.deepEqual(await response.json(), { added: 3 });

    const pulled = await (await call('/events?after=0')).json();
    assert.deepEqual(pulled.events, first);
    assert.equal(pulled.more, false);
    assert.ok(pulled.next >= 3);
  });

  test('ignores an operation it already holds', async () => {
    const again = await (await push([event(2), event(3), event(4)])).json();
    assert.deepEqual(again, { added: 1 });
    const pulled = await (await call('/events?after=0')).json();
    assert.deepEqual(
      pulled.events.map((e) => e.id),
      ['event-001', 'event-002', 'event-003', 'event-004'],
    );
  });

  test('pages through what is after a point', async () => {
    const seen = [];
    let after = 0;
    let more = true;
    let pages = 0;
    while (more) {
      const page = await (await call(`/events?after=${after}&limit=3`)).json();
      seen.push(...page.events.map((e) => e.id));
      assert.ok(page.next >= after);
      after = page.next;
      more = page.more;
      pages++;
    }
    assert.equal(pages, 2);
    assert.deepEqual(seen, ['event-001', 'event-002', 'event-003', 'event-004']);
    // Nothing new after the last one.
    const none = await (await call(`/events?after=${after}`)).json();
    assert.deepEqual(none, { events: [], next: after, more: false });
  });

  test('returns text and times exactly as they were sent', async () => {
    const note = '日本語 and emoji 😀 "quotes" \\ backslash\nnew line\u2028'.repeat(2000);
    const sent = event(10, { text: note });
    sent.at = '2026-11-27T01:02:03.456789Z';
    assert.equal((await push([sent])).status, 200);
    const pulled = await (await call('/events?after=0&limit=200')).json();
    const got = pulled.events.find((e) => e.id === sent.id);
    assert.deepEqual(got, sent);
  });

  test('rejects what it cannot store, and stores nothing of that request', async () => {
    const good = event(20);
    const bad = [
      { events: [] },
      { events: 'no' },
      { events: Array.from({ length: 41 }, (_, i) => event(100 + i)) },
      { events: [good, { ...event(21), id: '' }] },
      { events: [good, { ...event(22), at: 'yesterday' }] },
      { events: [good, { ...event(23), data: [] }] },
      { events: [good, { ...event(24), data: null }] },
      { events: [good, { ...event(25), item: 7 }] },
      { events: [good, { ...event(26), type: 'x'.repeat(65) }] },
      { events: [good, event(27, { text: 'x'.repeat(1_000_001) })] },
      { events: [good, 'not an object'] },
    ];
    for (const body of bad) {
      const response = await call('/events', { method: 'POST', body });
      assert.equal(response.status, 400, JSON.stringify(body).slice(0, 80));
      assert.equal(typeof (await response.json()).error, 'string');
    }
    const notJson = await fetch(`${server.url}/events`, {
      method: 'POST',
      headers: { authorization: `Bearer ${TOKEN}` },
      body: '{',
    });
    assert.equal(notJson.status, 400);

    const pulled = await (await call('/events?after=0&limit=200')).json();
    assert.ok(!pulled.events.some((e) => e.id === good.id));
  });

  test('rejects a bad after or limit', async () => {
    for (const query of ['after=-1', 'after=x', 'limit=0', 'limit=1.5', 'limit=']) {
      assert.equal((await call(`/events?${query}`)).status, 400, query);
    }
    // A limit that is too large is cut down, not refused.
    assert.equal((await call('/events?limit=100000')).status, 200);
  });
});

describe('a server without a token', () => {
  let server;
  before(async () => {
    server = await start(null);
  });
  after(() => server?.stop());

  test('serves nothing, whatever the request says', async () => {
    for (const token of [null, '', 'anything']) {
      const response = await fetch(`${server.url}/events`, {
        headers: token === null ? {} : { authorization: `Bearer ${token}` },
      });
      assert.equal(response.status, 503, `token ${token}`);
    }
  });
});
