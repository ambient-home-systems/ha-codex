// CI-only Supervisor response. No real Home Assistant instance or credentials.
//
// Serves the add-on options to bashio and, for the control tests, a minimal
// Home Assistant Core API that requires FIXTURE_TOKEN as its bearer token.
// GET /fixture/calls lists the Core API calls accepted so far.
const http = require('node:http');
const fs = require('node:fs');

const token = process.env.FIXTURE_TOKEN || '';
const calls = [];

http.createServer((request, response) => {
  response.setHeader('Content-Type', 'application/json');
  const send = (status, body) => {
    response.writeHead(status);
    response.end(JSON.stringify(body));
  };

  if (request.method === 'GET' && request.url === '/addons/self/options/config') {
    const options = JSON.parse(fs.readFileSync('/data/options.json', 'utf8'));
    send(200, { result: 'ok', data: options });
    return;
  }
  if (request.method === 'GET' && request.url === '/fixture/calls') {
    send(200, calls);
    return;
  }
  if (request.url.startsWith('/core/api/')) {
    if (!token || request.headers.authorization !== `Bearer ${token}`) {
      send(401, { message: 'Unauthorized' });
      return;
    }
    calls.push(`${request.method} ${request.url}`);
    if (request.method === 'GET' && request.url === '/core/api/') {
      send(200, { message: 'API running.' });
    } else if (request.method === 'POST' && request.url === '/core/api/config/core/check_config') {
      send(200, { result: 'valid', errors: null });
    } else if (request.method === 'POST' && request.url.startsWith('/core/api/services/')) {
      send(200, []);
    } else {
      send(404, { message: 'Unknown fixture route' });
    }
    return;
  }
  send(404, { result: 'error', message: 'Unknown fixture route' });
}).listen(80, '0.0.0.0');
