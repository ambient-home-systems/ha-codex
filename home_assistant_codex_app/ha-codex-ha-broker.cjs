'use strict';
// Holds the Supervisor token for HA Codex's Home Assistant control actions.
//
// run.sh starts this only when "Allow Home Assistant control actions" is on.
// It runs under its own user ID and receives the token on stdin, so the token
// is never in a file or in the environment of Codex's terminal. Codex runs as
// root but without CAP_SYS_PTRACE, CAP_SETUID, CAP_SETGID, or CAP_KILL, so it
// cannot read this process's memory or environment, become its user, or signal
// it. The ha-codex-ha client asks for one of the allowlisted actions below over
// a UNIX socket; nothing else reaches the Home Assistant Core API.
//
// Only built-in modules are used, and nothing is loaded or executed after
// startup, so changing files on disk cannot change this running process.

const dns = require('node:dns');
const fs = require('node:fs');
const http = require('node:http');

const [socketPath, allowRestartArg] = process.argv.slice(2);
const allowRestart = allowRestartArg === 'true';
const SUPERVISOR_HOST = 'supervisor';
const CORE_API = '/core/api';
const REQUEST_TIMEOUT_MS = 60000;

const RELOADS = {
  automation: ['automation', 'reload'],
  script: ['script', 'reload'],
  scene: ['scene', 'reload'],
  group: ['group', 'reload'],
  template: ['template', 'reload'],
  core: ['homeassistant', 'reload_core_config'],
  'dashboard-resources': ['lovelace', 'reload_resources'],
};

let token = '';
let supervisorAddress = '';
let busy = false;

function log(message) {
  process.stderr.write(`[ha-codex-ha] ${message}\n`);
}

function coreApi(method, path, { allowDisconnect = false } = {}) {
  return new Promise((resolve, reject) => {
    const body = method === 'POST' ? '{}' : undefined;
    const request = http.request({
      host: supervisorAddress,
      port: 80,
      method,
      path: CORE_API + path,
      timeout: REQUEST_TIMEOUT_MS,
      headers: {
        Host: SUPERVISOR_HOST,
        Authorization: `Bearer ${token}`,
        'Content-Type': 'application/json',
        ...(body ? { 'Content-Length': Buffer.byteLength(body) } : {}),
      },
    }, (response) => {
      let text = '';
      response.setEncoding('utf8');
      response.on('data', (chunk) => { text += chunk; });
      response.on('end', () => {
        if (response.statusCode >= 200 && response.statusCode < 300) {
          resolve(text);
        } else {
          reject(new Error(`Home Assistant API returned HTTP ${response.statusCode}: ${text.slice(0, 2000)}`));
        }
      });
    });
    request.on('timeout', () => request.destroy(new Error('Home Assistant API did not respond in time.')));
    request.on('error', (error) => {
      // Core can close the connection while it restarts.
      if (allowDisconnect && ['ECONNRESET', 'EPIPE'].includes(error.code)) {
        resolve('');
      } else {
        reject(error);
      }
    });
    if (body) request.write(body);
    request.end();
  });
}

async function checkConfig() {
  const text = await coreApi('POST', '/config/core/check_config');
  let result;
  try {
    result = JSON.parse(text);
  } catch {
    throw new Error(`Unexpected configuration check response: ${text.slice(0, 2000)}`);
  }
  if (result.result !== 'valid') {
    const errors = typeof result.errors === 'string' ? result.errors : JSON.stringify(result.errors ?? result);
    const error = new Error(`Home Assistant configuration validation failed:\n${errors}`);
    error.status = 422;
    throw error;
  }
  return 'Home Assistant configuration is valid.';
}

async function callService(domain, service, options) {
  await coreApi('POST', `/services/${domain}/${service}`, options);
  return `Requested Home Assistant action: ${domain}.${service}.`;
}

async function perform(action, target) {
  switch (action) {
    case 'status':
      await coreApi('GET', '/');
      return 'Home Assistant Core API is reachable.';
    case 'check':
      return checkConfig();
    case 'reload': {
      const reload = Object.hasOwn(RELOADS, target ?? '') ? RELOADS[target] : undefined;
      if (!reload) {
        const error = new Error(`Unsupported reload target: ${target || '(none)'}. Supported: ${Object.keys(RELOADS).join(', ')}.`);
        error.status = 400;
        throw error;
      }
      const lines = [];
      if (target === 'core') lines.push(await checkConfig());
      lines.push(await callService(...reload));
      if (target === 'dashboard-resources') {
        lines.push('Dashboard resources were reloaded. Refresh the dashboard in the browser to load its current configuration.');
      }
      return lines.join('\n');
    }
    case 'restart': {
      if (!allowRestart) {
        const error = new Error('Core restart is disabled. Enable "Allow Home Assistant Core restart" in HA Codex Configuration, then restart the add-on.');
        error.status = 403;
        throw error;
      }
      const lines = [await checkConfig()];
      lines.push(await callService('homeassistant', 'restart', { allowDisconnect: true }));
      lines.push('Home Assistant Core is restarting. It may be unavailable briefly.');
      return lines.join('\n');
    }
    default: {
      const error = new Error(`Unsupported action: ${action || '(none)'}.`);
      error.status = 400;
      throw error;
    }
  }
}

function handle(request, response) {
  const reply = (status, text) => {
    response.writeHead(status, { 'Content-Type': 'text/plain; charset=utf-8' });
    response.end(`${text}\n`);
  };
  if (request.method !== 'POST') {
    reply(405, 'Use POST.');
    return;
  }
  const [action, target, extra] = request.url.split('?')[0].split('/').filter(Boolean);
  if (extra !== undefined) {
    reply(400, 'Unsupported request.');
    return;
  }
  if (busy) {
    reply(409, 'Another Home Assistant action is still running. Try again shortly.');
    return;
  }
  busy = true;
  log(`${action}${target ? ` ${target}` : ''} requested`);
  perform(action, target)
    .then((text) => reply(200, text))
    .catch((error) => {
      log(`${action}${target ? ` ${target}` : ''} failed: ${error.message.split('\n')[0]}`);
      reply(error.status || 502, error.message);
    })
    .finally(() => { busy = false; });
}

function start() {
  token = token.trim();
  if (!token) {
    log('No Supervisor token was provided; Home Assistant control actions are unavailable.');
    process.exit(78);
  }
  // Resolve the Supervisor once, before Codex starts, so that a later change
  // to /etc/hosts or /etc/resolv.conf cannot send the token elsewhere.
  dns.lookup(SUPERVISOR_HOST, { family: 4 }, (error, address) => {
    if (error) {
      log(`Could not resolve ${SUPERVISOR_HOST}: ${error.message}`);
      process.exit(1);
    }
    supervisorAddress = address;
    try {
      fs.unlinkSync(socketPath);
    } catch (unlinkError) {
      if (unlinkError.code !== 'ENOENT') throw unlinkError;
    }
    const server = http.createServer(handle);
    server.on('error', (serverError) => {
      log(`Control socket error: ${serverError.message}`);
      process.exit(1);
    });
    server.listen(socketPath, () => {
      fs.chmodSync(socketPath, 0o600);
      log(`Ready (Core restart ${allowRestart ? 'allowed' : 'disabled'}).`);
    });
  });
}

process.stdin.setEncoding('utf8');
process.stdin.on('data', (chunk) => { token += chunk; });
process.stdin.on('end', start);
