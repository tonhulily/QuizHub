import assert from 'node:assert/strict';
import test from 'node:test';
import { parseArgs, parseStompFrame, runProbe, stompFrame } from './native_push_trigger.mjs';

test('CLI validates native phase and bounds the hold window', () => {
  assert.deepEqual(parseArgs(['--phase', 'background', '--output', '/tmp/result.json']), {
    phase: 'background', holdSeconds: 45, output: '/tmp/result.json',
  });
  assert.equal(parseArgs(['--phase', 'killed', '--hold-seconds', '60', '--output', '/tmp/result.json']).holdSeconds, 60);
  assert.throws(() => parseArgs(['--phase', 'recipient', '--output', '/tmp/result.json']), /invalid_phase/);
  assert.throws(() => parseArgs(['--phase', 'foreground', '--hold-seconds', '61', '--output', '/tmp/result.json']), /invalid_hold_seconds/);
});

test('STOMP frame parser round-trips headers/body without logging body', () => {
  const frame = parseStompFrame(stompFrame('MESSAGE', { destination: '/user/queue/messages' }, '{"content":"PRIVATE_SENTINEL"}'));
  assert.equal(frame.command, 'MESSAGE');
  assert.equal(frame.headers.destination, '/user/queue/messages');
  assert.equal(JSON.parse(frame.body).content, 'PRIVATE_SENTINEL');
});

test('trigger opens only Nam socket and cleans up after interrupted hold without leaking secrets', async () => {
  const state = { wsCount: 0, sent: false, deleted: false, marker: undefined, logout: [] };
  class FakeWebSocket {
    constructor() {
      state.wsCount++;
      this.readyState = 1;
      this.listeners = {};
      queueMicrotask(() => this.emit('open', {}));
    }
    addEventListener(type, callback) { (this.listeners[type] ??= []).push(callback); }
    emit(type, event) { for (const callback of this.listeners[type] ?? []) callback(event); }
    send(raw) {
      const frame = parseStompFrame(raw);
      if (frame.command === 'CONNECT') queueMicrotask(() => this.emit('message', { data: stompFrame('CONNECTED', { version: '1.2' }) }));
      if (frame.command === 'SEND') {
        state.sent = true;
        state.marker = JSON.parse(frame.body).content;
      }
    }
    close() { this.readyState = 3; }
  }
  const fetchImpl = async (url, options = {}) => {
    const path = new URL(url).pathname;
    const payload = (data, code = '0000') => ({ status: 200, async json() { return { code, data }; } });
    if (path.endsWith('/auth/login')) {
      const account = JSON.parse(options.body);
      const isSon = account.email.startsWith('son-');
      return payload({ access_token: isSon ? 'SON_TOKEN_SECRET' : 'NAM_TOKEN_SECRET', user_id: isSon ? 'son-id' : 'nam-id' });
    }
    if (path.endsWith('/conversations/direct')) return payload({ conversation_id: 'existing-conversation' });
    if (path.endsWith('/messages') && (options.method ?? 'GET') === 'GET') {
      const rows = state.sent ? [{ message_id: 'qa-message-id', content: state.deleted ? null : state.marker, revoked: state.deleted }] : [];
      return payload({ messages: rows });
    }
    if (/\/messages\/qa-message-id$/.test(path) && options.method === 'DELETE') {
      state.deleted = true;
      return payload({ success: true });
    }
    if (path.endsWith('/auth/logout')) {
      state.logout.push(options.headers.Authorization);
      return payload({ success: true });
    }
    throw new Error('unexpected fake request');
  };
  const milestones = [];
  const result = await runProbe({
    input: { base_url: 'https://snsqb.duckdns.org/api/v1', accounts: [
      { alias: 'son', email: 'son-secret@example.invalid', password: 'SON_PASSWORD_SECRET' },
      { alias: 'nam', email: 'nam-secret@example.invalid', password: 'NAM_PASSWORD_SECRET' },
    ] },
    phase: 'foreground', holdSeconds: 1, sourceSha: 'a'.repeat(40), command: 'node native_push_trigger.mjs --phase foreground',
    fetchImpl, WebSocketImpl: FakeWebSocket, onMilestone: event => milestones.push(event),
    pause: async () => {},
    hold: async () => { throw new Error('injected interrupted hold'); },
  });
  assert.equal(state.wsCount, 1, 'recipient must not open a WebSocket');
  assert.equal(state.sent, true);
  assert.equal(state.deleted, true, `finally must revoke after hold failure: ${JSON.stringify(result)}`);
  assert.equal(state.logout.length, 2);
  assert.equal(result.server_accepted, true);
  assert.equal(result.cleanup_verified, true);
  assert.equal(result.source_sha, 'a'.repeat(40));
  assert.equal(result.api_host, 'https://snsqb.duckdns.org/api/v1');
  assert.equal(result.phase, 'foreground');
  assert.equal(result.fcm_delivery_proven, false);
  assert.equal(result.interrupted, true);
  assert.equal(milestones.length, 1);
  assert.equal(milestones[0].kind, 'SENT_WINDOW');
  assert.match(milestones[0].marker, /^QA_NATIVE_PUSH_foreground_/);
  const safeOutput = JSON.stringify(result);
  for (const secret of ['SON_TOKEN_SECRET', 'NAM_TOKEN_SECRET', 'SON_PASSWORD_SECRET', 'NAM_PASSWORD_SECRET', '@example.invalid']) {
    assert.equal(safeOutput.includes(secret), false, `output leaked ${secret}`);
  }
});
