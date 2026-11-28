#!/usr/bin/env node
// One-shot QA push trigger. Credentials arrive on stdin and are never logged.
import { randomUUID } from 'node:crypto';
import { execFileSync } from 'node:child_process';
import { pathToFileURL } from 'node:url';

const TIMEOUT_MS = 15_000;
const BASE_URL = 'https://snsqb.duckdns.org/api/v1';
const wait = ms => new Promise(resolve => setTimeout(resolve, ms));

export function parseArgs(argv) {
  const args = { phase: undefined, holdSeconds: 45, output: undefined };
  for (let i = 0; i < argv.length; i++) {
    const value = argv[i + 1];
    if (argv[i] === '--phase') { args.phase = value; i++; }
    else if (argv[i] === '--hold-seconds') {
      if (!/^\d+$/.test(value ?? '')) throw new Error('invalid_hold_seconds');
      args.holdSeconds = Number(value); i++;
    } else if (argv[i] === '--output') { args.output = value; i++; }
    else throw new Error('invalid_arguments');
  }
  if (!['foreground', 'background', 'killed'].includes(args.phase)) throw new Error('invalid_phase');
  if (!Number.isInteger(args.holdSeconds) || args.holdSeconds < 1 || args.holdSeconds > 60) throw new Error('invalid_hold_seconds');
  if (!args.output) throw new Error('output_required');
  return args;
}

export function stompFrame(command, headers = {}, body = '') {
  const lines = Object.entries(headers).map(([key, value]) => `${key}:${value}`).join('\n');
  return `${command}\n${lines}${lines ? '\n' : ''}\n${body}\0`;
}

export function parseStompFrame(raw) {
  const normalized = String(raw).replace(/\r\n/g, '\n');
  const end = normalized.indexOf('\n\n');
  if (end < 0) throw new Error('malformed_frame');
  const [command, ...headerLines] = normalized.slice(0, end).split('\n');
  const headers = {};
  for (const line of headerLines) {
    const split = line.indexOf(':');
    if (split > 0) headers[line.slice(0, split)] = line.slice(split + 1);
  }
  return { command, headers, body: normalized.slice(end + 2).replace(/\0$/, '') };
}

function apiUrl(path) { return `${BASE_URL}${path}`; }
function dataOf(payload) { return payload?.data ?? payload; }
function isSuccess(response) {
  return response.status >= 200 && response.status < 300 && ['0000', '1000'].includes(response.code);
}
function rowsOf(payload) {
  const data = dataOf(payload);
  return Array.isArray(data?.messages) ? data.messages : [];
}
function safeCode(payload) {
  const code = payload?.code == null ? '' : String(payload.code);
  return /^\d{4}$/.test(code) ? code : undefined;
}
async function fetchJson(fetchImpl, path, options = {}) {
  const response = await fetchImpl(apiUrl(path), {
    ...options,
    redirect: 'error',
    signal: AbortSignal.timeout(TIMEOUT_MS),
    headers: { Accept: 'application/json', ...(options.headers ?? {}) },
  });
  let payload;
  try { payload = await response.json(); } catch { payload = undefined; }
  return { status: response.status, payload, code: safeCode(payload) };
}

class SenderSocket {
  constructor(url, token, WebSocketImpl) {
    this.ws = new WebSocketImpl(url);
    this.pending = '';
    this.frames = [];
    this.waiters = [];
    this.ready = new Promise((resolve, reject) => {
      const timer = setTimeout(() => reject(new Error('connect_timeout')), TIMEOUT_MS);
      this.ws.addEventListener('open', () => this.ws.send(stompFrame('CONNECT', {
        'accept-version': '1.2', 'heart-beat': '0,0', host: new URL(url).host,
        Authorization: `Bearer ${token}`,
      })));
      this.ws.addEventListener('message', event => {
        this.pending += String(event.data);
        let at;
        while ((at = this.pending.indexOf('\0')) >= 0) {
          const raw = this.pending.slice(0, at).replace(/^[\r\n]+/, '');
          this.pending = this.pending.slice(at + 1);
          if (!raw) continue;
          let frame;
          try { frame = parseStompFrame(raw); } catch { continue; }
          if (frame.command === 'CONNECTED') { clearTimeout(timer); resolve(); }
          if (frame.command === 'ERROR') { clearTimeout(timer); reject(new Error('stomp_error')); }
          this.frames.push(frame);
          for (const wake of this.waiters.splice(0)) wake();
        }
      });
      this.ws.addEventListener('error', () => { clearTimeout(timer); reject(new Error('websocket_error')); });
    });
  }
  send(command, headers, body = '') { this.ws.send(stompFrame(command, headers, body)); }
  subscribe(destination, id) { this.send('SUBSCRIBE', { id, destination, ack: 'auto' }); }
  close() { try { this.ws.close(); } catch {} }
}

function accountFor(input, alias) {
  const accounts = Array.isArray(input?.accounts) ? input.accounts : [];
  return accounts.find(a => String(a?.alias ?? '').toLowerCase() === alias);
}

function validateInput(input) {
  const base = String(input?.base_url ?? '').replace(/\/$/, '');
  if (base !== BASE_URL) return false;
  return ['son', 'nam'].every(alias => {
    const account = accountFor(input, alias);
    return account && typeof account.email === 'string' && account.email &&
      typeof account.password === 'string' && account.password;
  });
}

function messageRows(response) {
  if (!isSuccess(response)) return [];
  return rowsOf(response.payload);
}

async function readMarker(fetchImpl, token, conversationId, marker) {
  const response = await fetchJson(fetchImpl,
    `/conversations/${encodeURIComponent(conversationId)}/messages?limit=20`,
    { headers: { Authorization: `Bearer ${token}` } });
  const row = messageRows(response).find(item => item?.content === marker);
  return { response, row };
}

async function recoverMarker(fetchImpl, token, conversationId, marker, pause) {
  for (let attempt = 0; attempt < 5; attempt++) {
    try {
      const { row } = await readMarker(fetchImpl, token, conversationId, marker);
      const id = row?.message_id ?? row?.id;
      if (id != null) return String(id);
    } catch { /* retry without exposing response or request details */ }
    if (attempt < 4) await pause(500);
  }
  return undefined;
}

function reasonFor(error) {
  if (error?.message === 'connect_timeout') return 'websocket_connect_timeout';
  if (error?.message === 'websocket_error') return 'websocket_error';
  if (error?.message === 'stomp_error') return 'stomp_error_frame';
  if (error?.message === 'hold_interrupted') return 'hold_interrupted';
  return 'request_or_protocol_error';
}

export async function runProbe({
  input, phase, holdSeconds = 45, sourceSha = 'UNAVAILABLE', command = '',
  fetchImpl = globalThis.fetch, WebSocketImpl = globalThis.WebSocket,
  onMilestone = () => {}, pause = wait, hold = pause,
}) {
  const marker = `QA_NATIVE_PUSH_${phase}_${randomUUID()}`;
  const results = [];
  const record = (step, status, fields = {}) => results.push({ step, status, ...fields });
  const sessions = {};
  let socket;
  let conversationId;
  let sendStarted = false;
  let serverAccepted = false;
  let messageId;
  let cleanupVerified = false;
  let sentWindow = false;
  let interrupted = false;
  if (!validateInput(input)) {
    record('SETUP', 'BLOCKED', { reason: 'need_expected_api_and_son_nam_accounts' });
  } else {
    try {
      for (const alias of ['son', 'nam']) {
        const account = accountFor(input, alias);
        const response = await fetchJson(fetchImpl, '/auth/login', {
          method: 'POST', headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({ email: account.email, password: account.password,
            device_id: randomUUID(), platform: 'ANDROID', device_name: 'QuizHub QA push trigger', app_version: '1.0.0' }),
        });
        const data = dataOf(response.payload);
        if (response.status !== 200 || !isSuccess(response) || !data?.access_token || !data?.user_id) {
          record(`LOGIN-${alias.toUpperCase()}`, 'BLOCKED', { http_status: response.status, ...(response.code ? { code: response.code } : {}) });
          throw new Error('login_failed');
        }
        sessions[alias] = { token: data.access_token, userId: data.user_id };
        record(`LOGIN-${alias.toUpperCase()}`, 'PASS', { http_status: response.status });
      }

      const direct = await fetchJson(fetchImpl, '/conversations/direct', {
        method: 'POST', headers: { Authorization: `Bearer ${sessions.nam.token}`, 'Content-Type': 'application/json' },
        body: JSON.stringify({ target_user_id: sessions.son.userId }),
      });
      conversationId = dataOf(direct.payload)?.conversation_id;
      if (!isSuccess(direct) || conversationId == null) {
        record('DIRECT', 'BLOCKED', { http_status: direct.status, ...(direct.code ? { code: direct.code } : {}) });
        throw new Error('direct_failed');
      }
      record('DIRECT', 'PASS', { http_status: direct.status, reused_or_created: true });

      // Only Nam opens a socket. Son is deliberately not subscribed during the push window.
      const wsUrl = `${new URL(BASE_URL).origin}/api/v1/ws/websocket`;
      socket = new SenderSocket(wsUrl, sessions.nam.token, WebSocketImpl);
      await socket.ready;
      socket.subscribe('/user/queue/messages', 'qa-native-sender');
      await pause(150);
      const body = JSON.stringify({ conversation_id: conversationId, content: marker,
        message_type: 'TEXT', media_urls: [], reply_to_message_id: null });
      sendStarted = true;
      socket.send('SEND', { destination: '/app/chat.send', 'content-type': 'application/json' }, body);
      record('SEND', 'ATTEMPTED', { transport: 'stomp' });

      // REST history from sender confirms server acceptance; it does not prove FCM delivery.
      messageId = await recoverMarker(fetchImpl, sessions.nam.token, conversationId, marker, pause);
      serverAccepted = messageId !== undefined;
      record('SERVER_ACCEPTANCE', serverAccepted ? 'PASS' : 'BLOCKED', { marker_found: serverAccepted });
      if (serverAccepted) {
        sentWindow = true;
        onMilestone({ kind: 'SENT_WINDOW', phase, marker });
        try { await hold(holdSeconds * 1000); }
        catch { interrupted = true; throw new Error('hold_interrupted'); }
      }
    } catch (error) {
      record('FLOW', 'BLOCKED', { reason: reasonFor(error) });
    } finally {
      socket?.close();
      if (sendStarted && conversationId != null && sessions.nam?.token) {
        messageId ??= await recoverMarker(fetchImpl, sessions.nam.token, conversationId, marker, pause);
        if (messageId !== undefined) {
          let deletion;
          try {
            deletion = await fetchJson(fetchImpl, `/messages/${encodeURIComponent(messageId)}`, {
              method: 'DELETE', headers: { Authorization: `Bearer ${sessions.nam.token}`, 'Content-Type': 'application/json' },
              body: JSON.stringify({ scope: 'EVERYONE' }),
            });
          } catch { deletion = undefined; }
          let verify;
          try { verify = await readMarker(fetchImpl, sessions.nam.token, conversationId, marker); } catch { verify = undefined; }
          const rowById = verify?.response && messageRows(verify.response)
            .find(item => String(item?.message_id ?? item?.id) === messageId);
          const markerAbsent = !rowById || rowById.content !== marker;
          cleanupVerified = Boolean(deletion && isSuccess(deletion) && verify && isSuccess(verify.response) && markerAbsent && (!rowById || rowById.revoked === true));
          record('CLEANUP', cleanupVerified ? 'PASS' : 'BLOCKED', {
            delete_http_status: deletion?.status ?? null,
            verify_http_status: verify?.response.status ?? null,
            revoked_or_absent: Boolean(!rowById || rowById.revoked === true),
            marker_content_absent: markerAbsent,
          });
        } else {
          record('CLEANUP', 'BLOCKED', { marker_id_recovered: false });
        }
      }
      for (const alias of ['son', 'nam']) {
        if (!sessions[alias]?.token) continue;
        try {
          const response = await fetchJson(fetchImpl, '/auth/logout', {
            method: 'POST', headers: { Authorization: `Bearer ${sessions[alias].token}` },
          });
          record(`LOGOUT-${alias.toUpperCase()}`, isSuccess(response) ? 'PASS' : 'BLOCKED', { http_status: response.status });
        } catch { record(`LOGOUT-${alias.toUpperCase()}`, 'BLOCKED', { reason: 'request_error' }); }
      }
    }
  }
  return {
    source_sha: sourceSha,
    api_host: BASE_URL,
    command,
    phase,
    marker,
    hold_seconds: holdSeconds,
    server_accepted: serverAccepted,
    sent_window: sentWindow,
    fcm_delivery_proven: false,
    cleanup_verified: cleanupVerified,
    interrupted,
    results,
  };
}

function sourceSha() {
  try { return execFileSync('git', ['rev-parse', 'HEAD'], { encoding: 'utf8' }).trim(); }
  catch { return /^[0-9a-f]{40}$/i.test(process.env.SOURCE_SHA ?? '') ? process.env.SOURCE_SHA : 'UNAVAILABLE'; }
}

function holdOrInterrupt(ms) {
  return new Promise((resolve, reject) => {
    const finish = interrupted => {
      clearTimeout(timer);
      process.off('SIGINT', onSignal);
      process.off('SIGTERM', onSignal);
      interrupted ? reject(new Error('hold_interrupted')) : resolve();
    };
    const onSignal = () => finish(true);
    const timer = setTimeout(() => finish(false), ms);
    process.once('SIGINT', onSignal);
    process.once('SIGTERM', onSignal);
  });
}

async function main() {
  let args;
  try { args = parseArgs(process.argv.slice(2)); }
  catch (error) {
    process.stderr.write(`BLOCKED reason=${error.message}\n`);
    process.exitCode = 2;
    return;
  }
  let input;
  try {
    let text = '';
    for await (const chunk of process.stdin) text += chunk;
    input = JSON.parse(text);
  } catch {
    const result = { source_sha: sourceSha(), api_host: BASE_URL, command: process.argv.join(' '), phase: args.phase,
      server_accepted: false, fcm_delivery_proven: false, cleanup_verified: false, results: [{ step: 'SETUP', status: 'BLOCKED', reason: 'invalid_stdin_json' }] };
    await writeOutput(args.output, result);
    process.exitCode = 2;
    return;
  }
  const onMilestone = ({ kind, phase, marker }) => {
    if (kind === 'SENT_WINDOW') process.stdout.write(`SENT_WINDOW phase=${phase} marker=${marker}\n`);
  };
  const output = await runProbe({ input, phase: args.phase, holdSeconds: args.holdSeconds,
    sourceSha: sourceSha(), command: process.argv.join(' '), onMilestone, pause: wait, hold: holdOrInterrupt });
  await writeOutput(args.output, output);
  const logoutOk = ['SON', 'NAM'].every(alias => output.results.some(r => r.step === `LOGOUT-${alias}` && r.status === 'PASS'));
  if (!output.server_accepted || !output.cleanup_verified || !logoutOk || output.interrupted) process.exitCode = 2;
}

async function writeOutput(path, output) {
  const { mkdir, writeFile } = await import('node:fs/promises');
  const { dirname } = await import('node:path');
  await mkdir(dirname(path), { recursive: true });
  await writeFile(path, `${JSON.stringify(output, null, 2)}\n`, { mode: 0o600 });
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  await main().catch(() => {
    process.stderr.write('BLOCKED reason=local_runner_error\n');
    process.exitCode = 2;
  });
}
