#!/usr/bin/with-contenv bashio
set -euo pipefail

readonly CODEX_DATA_DIR="/config/codex"
readonly TERMINAL_INDEX="/tmp/ha-codex-terminal.html"

mkdir -p "${CODEX_DATA_DIR}"
export CODEX_HOME="${CODEX_DATA_DIR}"

FONT_SIZE="$(bashio::config 'terminal_font_size')"
SCROLLBACK="$(bashio::config 'terminal_scrollback')"
THEME="$(bashio::config 'terminal_theme')"
PERSIST="$(bashio::config 'session_persistence')"
PRESERVE_HISTORY="$(bashio::config 'preserve_terminal_history')"
PATCH_COMPATIBILITY_MODE="$(bashio::config 'patch_compatibility_mode')"
SKIP_COMMAND_APPROVALS="$(bashio::config 'skip_command_approvals')"
FILE_TRANSFER="$(bashio::config 'file_transfer')"
MEMORIES="$(bashio::config 'memories')"
MODEL="$(bashio::config 'model')"
REASONING_EFFORT="$(bashio::config 'reasoning_effort')"
HOME_ASSISTANT_CONTROL="$(bashio::config 'home_assistant_control')"
ALLOW_HOME_ASSISTANT_RESTART="$(bashio::config 'allow_home_assistant_restart')"

# "default" passes no --model, so Codex uses the model saved with /model (the
# top-level model key in config.toml) or its own default. That saved model, when
# present, is the one the reasoning-effort check below applies to.
CODEX_CONFIG_FILE="${CODEX_DATA_DIR}/config.toml"
EFFORT_MODEL="${MODEL}"
SAVED_MODEL=""
if [ "${MODEL}" = "default" ]; then
  if [ -f "${CODEX_CONFIG_FILE}" ]; then
    SAVED_MODEL="$(awk -v squote="'" '
      /^[[:space:]]*\[/ { exit }
      /^[[:space:]]*model[[:space:]]*=/ {
        sub(/^[^=]*=[[:space:]]*/, "")
        quote = substr($0, 1, 1)
        rest = substr($0, 2)
        end = index(rest, quote)
        if ((quote == "\"" || quote == squote) && end > 1) print substr(rest, 1, end - 1)
        exit
      }
    ' "${CODEX_CONFIG_FILE}")"
  fi
  EFFORT_MODEL="${SAVED_MODEL}"
fi

# Not every model offers every reasoning effort. The highest level per model
# follows Codex's model catalog: ultra on Astra, Sol, and Terra, max on the Luna
# models, and xhigh on the rest. A higher selection is lowered to the model's
# highest level so the session still starts; lower selections pass unchanged.
# With "default" and no saved model the model is unknown, so nothing is lowered.
# GPT-5.6 Sol and Terra are no longer in the selector, but stay listed here
# because a model saved with /model (the "default" choice) can still be one.
readonly REASONING_EFFORT_LEVELS="low medium high xhigh max ultra"
case "${EFFORT_MODEL}" in
  gpt-6.2-astra|gpt-6.2-sol|gpt-6-astra|gpt-6.1-sol|gpt-6-sol|gpt-6.1-terra|gpt-5.6-terra|gpt-5.6-sol) MAX_REASONING_EFFORT="ultra" ;;
  gpt-6-luna|gpt-5.6-luna) MAX_REASONING_EFFORT="max" ;;
  "") MAX_REASONING_EFFORT="ultra" ;;
  *) MAX_REASONING_EFFORT="xhigh" ;;
esac
reasoning_effort_rank() {
  local rank=0 level
  for level in ${REASONING_EFFORT_LEVELS}; do
    rank=$((rank + 1))
    if [ "${level}" = "$1" ]; then
      printf '%s' "${rank}"
      return
    fi
  done
  printf '0'
}
if [ "$(reasoning_effort_rank "${REASONING_EFFORT}")" -gt "$(reasoning_effort_rank "${MAX_REASONING_EFFORT}")" ]; then
  REQUESTED_REASONING_EFFORT="${REASONING_EFFORT}"
  REASONING_EFFORT="${MAX_REASONING_EFFORT}"
fi

export HA_CODEX_HOME_ASSISTANT_CONTROL="${HOME_ASSISTANT_CONTROL}"
export HA_CODEX_ALLOW_HOME_ASSISTANT_RESTART="${ALLOW_HOME_ASSISTANT_RESTART}"
export HA_CODEX_PATCH_COMPATIBILITY_MODE="${PATCH_COMPATIBILITY_MODE}"
export HA_CODEX_SKIP_COMMAND_APPROVALS="${SKIP_COMMAND_APPROVALS}"
export HA_CODEX_FILE_TRANSFER="${FILE_TRANSFER}"
export HA_CODEX_MEMORIES="${MEMORIES}"
export HA_CODEX_REASONING_EFFORT="${REASONING_EFFORT}"

# Codex renamed the memories feature flag from [features].memory_tool to
# [features].memories and warns on every start while the old key remains.
# A config.toml saved in the persistent Codex home may still hold the old key,
# so rename it once here. Only that key is touched, in a
# [features] table or as a top-level features.memory_tool dotted key. If the new
# key is already present the old line is dropped instead, because a duplicate
# key would make config.toml invalid.
if [ -f "${CODEX_CONFIG_FILE}" ] && grep -Eq '^[[:space:]]*(features\.)?memory_tool[[:space:]]*=' "${CODEX_CONFIG_FILE}"; then
  CODEX_CONFIG_MIGRATED="$(mktemp)"
  awk '
    FNR == 1 { section = "" }
    /^[[:space:]]*\[/ {
      section = ($0 ~ /^[[:space:]]*\[[[:space:]]*features[[:space:]]*\][[:space:]]*(#.*)?$/) ? "features" : "other"
    }
    {
      key = ""
      if (section == "features" && $0 ~ /^[[:space:]]*memor(y_tool|ies)[[:space:]]*=/) key = $0
      if (section == "" && $0 ~ /^[[:space:]]*features\.memor(y_tool|ies)[[:space:]]*=/) key = $0
    }
    NR == FNR {
      if (key ~ /memories[[:space:]]*=/) has_memories = 1
      next
    }
    key ~ /memory_tool[[:space:]]*=/ {
      if (has_memories) next
      sub(/memory_tool/, "memories")
    }
    { print }
  ' "${CODEX_CONFIG_FILE}" "${CODEX_CONFIG_FILE}" > "${CODEX_CONFIG_MIGRATED}"
  if ! cmp -s "${CODEX_CONFIG_MIGRATED}" "${CODEX_CONFIG_FILE}"; then
    # cat keeps the existing file's ownership and permissions.
    cat "${CODEX_CONFIG_MIGRATED}" > "${CODEX_CONFIG_FILE}"
    bashio::log.info "Migrated the deprecated Codex [features].memory_tool setting to [features].memories."
  fi
  rm -f "${CODEX_CONFIG_MIGRATED}"
fi

TERMINAL_MODE="fullscreen"
if [ "${PRESERVE_HISTORY}" = "true" ]; then
  TERMINAL_MODE="inline"
fi

# This name must stay independent of login-menu revisions so a sign-in change
# never replaces a user's persistent terminal session.
# A dot in a tmux target separates the window from the pane.
readonly SESSION_NAME="home-assistant-codex-${MODEL//./_}-${TERMINAL_MODE}-device-code-v2"
TTYD_INDEX_ARGS=()

if [ "${PERSIST}" = "true" ]; then
  # tmux preserves the live Codex process across Home Assistant navigation.
  # Its configuration is loaded before the server starts so mouse scrolling
  # enters copy mode rather than recalling commands at the prompt.
  COMMAND="tmux -f /etc/ha-codex-tmux.conf set-option -g history-limit ${SCROLLBACK}; tmux -f /etc/ha-codex-tmux.conf new-session -A -s ${SESSION_NAME} '/usr/local/bin/ha-codex-session ${MODEL} ${TERMINAL_MODE}; exec bash -l'"
else
  COMMAND="exec /usr/local/bin/ha-codex-session ${MODEL} ${TERMINAL_MODE}"
fi

bashio::log.info "Starting HA Codex."
bashio::log.info "Using Codex model: ${MODEL}."
if [ "${MODEL}" = "default" ]; then
  if [ -n "${SAVED_MODEL}" ]; then
    bashio::log.info "Codex will start with the model saved in Codex: ${SAVED_MODEL}. Change it with /model."
  else
    bashio::log.info "No model is saved in Codex yet, so Codex will use its own default. Choose one with /model."
  fi
fi
if [ -n "${REQUESTED_REASONING_EFFORT:-}" ]; then
  bashio::log.warning "Reasoning effort ${REQUESTED_REASONING_EFFORT} is not available for ${EFFORT_MODEL}; using ${REASONING_EFFORT}, the highest level it supports."
fi
bashio::log.info "Reasoning effort: ${REASONING_EFFORT}."
bashio::log.info "Terminal history mode: ${TERMINAL_MODE}."
bashio::log.info "First-time sign-in uses the HA Codex device-code method by default."
if [ "${PATCH_COMPATIBILITY_MODE}" = "true" ]; then
  bashio::log.info "Patch compatibility mode: true (new Codex sessions start with sandbox danger-full-access)."
else
  bashio::log.info "Patch compatibility mode: false (Codex uses its Bubblewrap sandbox, which apply_patch cannot use on Home Assistant OS)."
fi
if [ "${SKIP_COMMAND_APPROVALS}" = "true" ]; then
  bashio::log.warning "Skip command approvals: true (new Codex sessions run commands without asking for approval)."
else
  bashio::log.info "Skip command approvals: false (default; Codex uses its own approval policy)."
fi
bashio::log.info "Sandbox mode applies when a Codex session starts; restart the add-on after changing it so a fresh session takes effect."
bashio::log.info "Home Assistant control actions: ${HOME_ASSISTANT_CONTROL}; Core restart: ${ALLOW_HOME_ASSISTANT_RESTART}."
if [ "${FILE_TRANSFER}" = "true" ]; then
  bashio::log.info "Terminal file transfer: true (trz/tsz enabled; may interfere with pasting long text)."
else
  bashio::log.info "Terminal file transfer: false (default; pasting long text is unaffected)."
fi
if [ "${MEMORIES}" = "true" ]; then
  bashio::log.info "Codex memories: true (new Codex sessions start with the memories feature enabled)."
else
  bashio::log.info "Codex memories: false (default; Codex keeps any setting made with /memories)."
fi

# ttyd bundles its browser client in its executable.  Extract its matching
# page, then add one deliberately small scroll rail.  The sed replacement
# contains no ampersands: in sed replacements an ampersand expands to the
# matched HTML, which previously corrupted the injected markup and scripts.
GZIP_OFFSET="$(LC_ALL=C grep -abo $'\x1f\x8b\x08' /usr/local/bin/ttyd | head -n 1 | LC_ALL=C cut -d: -f1 || true)"
if [ -n "${GZIP_OFFSET}" ]; then
  dd if=/usr/local/bin/ttyd bs=1 skip="${GZIP_OFFSET}" 2>/dev/null | gzip -dc 2>/dev/null > "${TERMINAL_INDEX}" || true

  if [ -s "${TERMINAL_INDEX}" ] && grep -q '</html>' "${TERMINAL_INDEX}"; then
    sed -i "s/fontSize:13,/scrollback:${SCROLLBACK},fontSize:13,/" "${TERMINAL_INDEX}"
    sed -i 's@</head>@<style id="ha-codex-history-rail-style">#terminal-container{padding-right:34px!important}.ha-codex-history-rail{position:fixed;z-index:1000;top:6px;right:4px;bottom:6px;width:28px;display:flex;flex-direction:column;gap:4px;padding:2px;box-sizing:border-box;background:#20242d;border-left:1px solid #63543a}.ha-codex-history-rail button{height:25px;padding:0;border:1px solid #6b5734;border-radius:5px;background:#3a3225;color:#f6c66f;font:700 17px/1 sans-serif}.ha-codex-history-track{position:relative;flex:1;min-height:44px;border-radius:6px;background:#15191f;touch-action:none;cursor:ns-resize}.ha-codex-history-thumb{position:absolute;left:3px;right:3px;top:3px;height:48px;border-radius:5px;background:#e6a23c;box-shadow:inset 0 0 0 1px rgba(255,255,255,.4)}</style></head>@' "${TERMINAL_INDEX}"
    sed -i 's@</body>@<script id="ha-codex-history-rail-script">(()=>{let retry;const start=()=>{const term=window.term;if(!term){return}if(document.getElementById("ha-codex-history-rail")){clearInterval(retry);return}const rail=document.createElement("div");const up=document.createElement("button");const down=document.createElement("button");const track=document.createElement("div");const thumb=document.createElement("div");rail.id="ha-codex-history-rail";rail.className="ha-codex-history-rail";up.type="button";down.type="button";up.textContent="↑";down.textContent="↓";up.setAttribute("aria-label","Scroll terminal history up");down.setAttribute("aria-label","Scroll terminal history down");track.className="ha-codex-history-track";thumb.className="ha-codex-history-thumb";track.appendChild(thumb);rail.append(up,track,down);document.body.appendChild(rail);const send=delta=>{const el=term.element;if(el){el.dispatchEvent(new WheelEvent("wheel",{bubbles:true,cancelable:true,deltaY:delta}))}};const buffer=()=>term.buffer.active;const sync=()=>{const b=buffer();const range=b.baseY;const h=track.clientHeight;const th=Math.max(28,Math.min(h,h*((term.rows||1)/Math.max(b.length,1))));const space=Math.max(0,h-th);thumb.style.height=th+"px";thumb.style.transform="translateY("+(range?space*b.viewportY/range:0)+"px)"};const move=y=>{const b=buffer();const r=track.getBoundingClientRect();const f=Math.max(0,Math.min(1,(y-r.top)/r.height));if(b.baseY){term.scrollLines(Math.round(f*b.baseY)-b.viewportY)}else{send(f<.5?-360:360)}sync()};up.addEventListener("click",()=>{if(buffer().baseY){term.scrollLines(-20)}else{send(-360)}sync()});down.addEventListener("click",()=>{if(buffer().baseY){term.scrollLines(20)}else{send(360)}sync()});let drag=false;track.addEventListener("pointerdown",e=>{drag=true;track.setPointerCapture(e.pointerId);move(e.clientY);e.preventDefault()});track.addEventListener("pointermove",e=>{if(drag){move(e.clientY)}});track.addEventListener("pointerup",()=>{drag=false});track.addEventListener("pointercancel",()=>{drag=false});term.onScroll(sync);window.addEventListener("resize",sync);setInterval(sync,250);sync();clearInterval(retry)};retry=setInterval(start,100);start()})();</script></body>@' "${TERMINAL_INDEX}"
    TTYD_INDEX_ARGS=(--index "${TERMINAL_INDEX}")
    bashio::log.info "Enabled terminal history rail."
  else
    bashio::log.warning "Could not prepare the terminal history rail; using ttyd's standard page."
  fi
else
  bashio::log.warning "Could not locate ttyd's browser client; using ttyd's standard page."
fi

# enableZmodem/enableTrzsz turn on ttyd's browser-side file transfer so the
# installed trz/tsz binaries receive the client handshake. This is opt-in
# because enabling trzsz routes terminal input through its paste/drag handler,
# which interferes with pasting long text. It stays off unless the user turns on
# the "Terminal file transfer" setting, so pasting works by default.
TTYD_TRANSFER_ARGS=()
if [ "${FILE_TRANSFER}" = "true" ]; then
  TTYD_TRANSFER_ARGS=(
    --client-option "enableZmodem=true"
    --client-option "enableTrzsz=true"
    --client-option "trzszDragInitTimeout=1500"
  )
fi

# The Supervisor token grants Home Assistant Core API access
# (homeassistant_api), so Codex's terminal must never have it. Keep a copy here
# only to hand to the control broker, and remove every other copy before
# anything Codex can run starts: the environment variables (including any other
# variable holding the same value), and s6's saved copy of the container
# environment. Each long-lived process below is started with exec, so none of
# them keeps this script's original environment.
SUPERVISOR_API_TOKEN="${SUPERVISOR_TOKEN:-${HASSIO_TOKEN:-}}"
TOKEN_ENV_ARGS=()
while IFS= read -r name; do
  if [ "${name}" = "SUPERVISOR_TOKEN" ] || [ "${name}" = "HASSIO_TOKEN" ] \
    || { [ -n "${SUPERVISOR_API_TOKEN}" ] && [ "${!name-}" = "${SUPERVISOR_API_TOKEN}" ]; }; then
    TOKEN_ENV_ARGS+=(-u "${name}")
  fi
done < <(compgen -e)
for env_file in /run/s6/container_environment/*; do
  [ -f "${env_file}" ] || continue
  case "${env_file##*/}" in
    SUPERVISOR_TOKEN|HASSIO_TOKEN) rm -f "${env_file}" ;;
    *) if [ -n "${SUPERVISOR_API_TOKEN}" ] && [ "$(cat "${env_file}")" = "${SUPERVISOR_API_TOKEN}" ]; then rm -f "${env_file}"; fi ;;
  esac
done

# Home Assistant control actions go through a broker that holds the token in
# memory under its own user ID; ha-codex-ha talks to it over a UNIX socket. It
# is started only when control actions are enabled, and it enforces the Core
# restart setting itself. The token reaches it on stdin, never as an argument
# or environment variable.
readonly HA_CONTROL_SOCKET_DIR="/run/ha-codex-ha"
if [ "${HOME_ASSISTANT_CONTROL}" = "true" ]; then
  if [ -z "${SUPERVISOR_API_TOKEN}" ]; then
    bashio::log.warning "Home Assistant control actions are enabled, but no Supervisor token is available; they will not work."
  else
    install -d -m 0711 -o ha-codex-ha -g ha-codex-ha "${HA_CONTROL_SOCKET_DIR}"
    (
      ulimit -c 0
      exec env -i PATH="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin" \
        setpriv --reuid=ha-codex-ha --regid=ha-codex-ha --clear-groups \
          --inh-caps=-all --bounding-set=-all --no-new-privs \
        node /usr/local/lib/ha-codex/ha-codex-ha-broker.cjs \
          "${HA_CONTROL_SOCKET_DIR}/broker.sock" "${ALLOW_HOME_ASSISTANT_RESTART}" \
        <<< "${SUPERVISOR_API_TOKEN}"
    ) &
    for _ in $(seq 1 50); do
      [ -S "${HA_CONTROL_SOCKET_DIR}/broker.sock" ] && break
      sleep 0.1
    done
    if [ ! -S "${HA_CONTROL_SOCKET_DIR}/broker.sock" ]; then
      bashio::log.warning "The Home Assistant control broker did not start; control actions will not work."
    fi
  fi
fi
unset SUPERVISOR_API_TOKEN

# nginx answers on the ingress port and admits only the Home Assistant ingress
# gateway and loopback; ttyd itself listens on loopback only.
mkdir -p /run/nginx
if ! env "${TOKEN_ENV_ARGS[@]}" nginx -c /etc/ha-codex-nginx.conf; then
  bashio::log.error "Could not start the ingress proxy."
  exit 1
fi

# Codex runs as root so it can edit the Home Assistant configuration, but its
# terminal starts without the capabilities that would let it reach the broker's
# token: switching user IDs (setuid/setgid), reading other processes
# (sys_ptrace), signaling processes of other users (kill), and capturing
# network traffic (net_raw). The rest are dropped for good measure. Processes in
# the terminal can never regain them.
#
# tmux (and Codex) take over the mouse, so a plain drag never creates a browser
# selection. xterm.js lets Shift+drag force one everywhere, but on macOS the
# equivalent Option+drag is off unless this option is set. The README's copy and
# paste instructions rely on it.
exec env "${TOKEN_ENV_ARGS[@]}" \
  setpriv --bounding-set=-setuid,-setgid,-sys_ptrace,-kill,-net_raw,-net_admin,-sys_admin,-mknod \
  /usr/local/bin/ttyd \
  --writable \
  --interface lo \
  --port 7682 \
  --terminal-type xterm-256color \
  --client-option "macOptionClickForcesSelection=true" \
  --client-option "fontSize=${FONT_SIZE}" \
  --client-option "scrollback=${SCROLLBACK}" \
  --client-option "theme=${THEME}" \
  "${TTYD_TRANSFER_ARGS[@]}" \
  "${TTYD_INDEX_ARGS[@]}" \
  bash -lc "${COMMAND}"
