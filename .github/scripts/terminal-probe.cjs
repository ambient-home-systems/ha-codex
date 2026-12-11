// CI-only: run a script inside the HA Codex terminal, the same process tree
// Codex runs in, rather than through `docker exec`, which has the full
// container privileges and environment.
//
// Usage: node terminal-probe.cjs <ws-url> <base64-script>
// Connects to ttyd through the ingress proxy, leaves the sign-in menu (EOF
// drops the persistent session to its login shell), runs the script, and
// exits once the terminal prints the finish marker the script must echo last.
'use strict';

const [url, scriptBase64] = process.argv.slice(2);
const FINISH = 'PROBE_FINISHED';
const TIMEOUT_MS = 120000;

const encoder = new TextEncoder();
const decoder = new TextDecoder();
let output = '';
let stage = 'menu';

const plain = () => output
  .replace(/\x1b\[[0-9;?]*[ -/]*[@-~]/g, '')
  .replace(/\x1b[()][0-9A-Za-z]/g, '')
  .replace(/\x1b[=>]/g, '');

const fail = (message) => {
  console.error(message);
  console.error('--- terminal output ---');
  console.error(plain().slice(-4000));
  process.exit(1);
};

const timer = setTimeout(() => fail(`Timed out in stage "${stage}".`), TIMEOUT_MS);
const socket = new WebSocket(url, ['tty']);
socket.binaryType = 'arraybuffer';

const input = (text) => socket.send(encoder.encode(`0${text}`));

socket.addEventListener('open', () => {
  socket.send(encoder.encode(JSON.stringify({ AuthToken: '', columns: 200, rows: 50 })));
});

socket.addEventListener('message', (event) => {
  const data = typeof event.data === 'string' ? event.data : decoder.decode(event.data);
  if (data[0] !== '0') return;
  output += data.slice(1);
  const text = plain();

  if (stage === 'menu' && text.includes('Select 1 or 2')) {
    stage = 'shell';
    input('\x04');
    setTimeout(() => {
      stage = 'script';
      input(`echo ${scriptBase64} | base64 -d | bash\r`);
    }, 3000);
  } else if (stage === 'script' && text.includes(FINISH)) {
    clearTimeout(timer);
    socket.close();
    console.log('Terminal probe finished.');
    process.exit(0);
  }
});

socket.addEventListener('error', () => fail('WebSocket error.'));
socket.addEventListener('close', () => {
  if (stage !== 'script' || !plain().includes(FINISH)) fail(`WebSocket closed in stage "${stage}".`);
});
