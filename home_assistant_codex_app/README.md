# HA Codex

Use OpenAI Codex in a Home Assistant sidebar workspace. The add-on starts a
persistent web terminal in `/homeassistant`, which is your Home Assistant
configuration directory.

☕ [Support HA Codex and future Home Assistant add-on development](https://www.buymeacoffee.com/Joshua.ambient.home)

> [!IMPORTANT]
> ## Enable Home Assistant reload and restart actions
>
> Open **HA Codex → Configuration**. Turn on **Allow Home Assistant control
> actions**, then **restart HA Codex**. This enables configuration validation
> and supported reload actions. To let Codex restart Home Assistant Core, also
> turn on **Allow Home Assistant Core restart**. Both settings are off by
> default; no token, IP address, or host setup is required.

## What it can do

- Review and edit YAML, dashboards, automations, scripts, packages, and custom components.
- Run local commands such as `git diff`, `rg`, and Home Assistant configuration checks available in the container.
- Keep a Codex session alive while you leave and return to the Home Assistant sidebar.
- Attach files from your device with `trz`, and download files back with `tsz` (enable **Terminal file transfer** first).

It deliberately does **not** request host networking, Docker access, full host
access, or Supervisor-management API access. Optional Home Assistant control
uses the supported internal Core API through a restricted helper. The Home
Assistant API token never reaches Codex's terminal, and the terminal is
reachable only through the Home Assistant sidebar.

## Install

[![Add HA Codex repository to Home Assistant](https://my.home-assistant.io/badges/supervisor.svg)](https://my.home-assistant.io/redirect/supervisor_add_addon_repository/?repository_url=https%3A%2F%2Fgithub.com%2Fambient-home-systems%2Fha-codex)
[![Latest release](https://img.shields.io/github/v/release/ambient-home-systems/ha-codex?label=version&sort=semver)](https://github.com/ambient-home-systems/ha-codex/releases/latest)

1. Select the button above to open your Home Assistant instance with the HA
   Codex repository URL pre-filled, then add the repository.
2. Open **Settings → Apps → App Store**.
3. Find **HA Codex**, then select **Install** and **Start**.
4. Enable **Show in sidebar**, then open **HA Codex** from the sidebar.

If the button does not open your Home Assistant instance, open the App Store
and use its repository-management option to add:

```text
https://github.com/ambient-home-systems/ha-codex
```

See the [changelog](CHANGELOG.md) for what changed in each release.

## First sign-in

Open the sidebar item. Codex starts automatically. On first use, HA Codex
shows a two-option sign-in menu. After updating from an earlier version,
restart HA Codex to begin this revised sign-in flow in a fresh session.

1. **Log in with a different device (Preferred Method):** complete the secure,
   one-time code sign-in from a phone, tablet, or another computer, then return
   to HA Codex. This is the supported ChatGPT sign-in method for HA Codex:
   browser callbacks cannot reliably return from your device to Codex inside
   Home Assistant's isolated add-on container.
2. **OpenAI API key** (only if the Codex sign-in screen offers it): this uses a
   separate, usage-billed OpenAI Platform account, not a ChatGPT subscription.
   Keep API keys private and never add one to Home Assistant configuration or
   repository files.

Your Codex session is stored in the add-on's private configuration folder and
persists across restarts.

## Model choice

HA Codex defaults to **GPT-6.2 Sol**, the latest Sol and the go-to model for
coding and everyday work, with **xhigh** reasoning effort. The Configuration
tab also offers GPT-6.2 Astra (the most capable model, for demanding
projects), GPT-6 Astra, GPT-6.1 Sol, GPT-6 Sol, GPT-6.1 Terra (fast,
efficient writing, visual understanding, and computer use), GPT-6 Luna (fast
and affordable), and GPT-5.6 Luna. If GPT-6.2 Sol is not available on your
account, pick another model. GPT-5.6 Sol and GPT-5.6 Terra are no longer
offered: Codex removed them from its model picker on December 2, 2026.

This setting launches Codex with the selected model every time the add-on
starts, so it is the durable default. Use `/model` inside Codex to change the
currently active session immediately; the Configuration setting replaces that
choice on the next start. To keep the model you pick with `/model` instead,
choose `default`, and set **Reasoning effort** to `default` to keep the effort
you pick there too. Restart the add-on after changing the Configuration
setting. Availability depends on your account, sign-in method,
workspace settings, and rollout; adding a choice does not grant access to it.
Check `/model` in an authenticated session for the choices available to your
account, or see the [official Codex model guidance](https://learn.chatgpt.com/docs/models).

## Add-on settings

Select the model you want in the add-on's **Configuration** tab before
starting HA Codex. Change any other settings there as needed, then restart HA
Codex.

| Setting | Default | What it does |
| --- | --- | --- |
| **Model** | GPT-6.2 Sol | The starting model for new Codex sessions. `default` keeps the model you choose with `/model` in Codex across restarts. |
| **Reasoning effort** | xhigh | How hard Codex thinks before answering: `low`, `medium`, `high`, `xhigh`, `max`, or `ultra`. Higher is more thorough but slower and uses more of your plan. `ultra` is available on GPT-6.2 Astra, GPT-6.2 Sol, GPT-6 Astra, GPT-6.1 Sol, GPT-6 Sol, and GPT-6.1 Terra; `max` also on GPT-6 Luna and GPT-5.6 Luna. Other models go up to `xhigh`. A level the selected model does not offer is lowered to its highest one, with a note in the add-on log; with **Model** set to `default`, the model saved in Codex is checked. `default` uses the model's own setting, or the one you saved in Codex. |
| **Terminal font size** | 14 | Sets terminal text size (10–24). |
| **Terminal scrollback** | 5,000 lines | Keeps 1,000–50,000 lines of past terminal output in both the browser and persistent terminal session, including output produced immediately after startup. |
| **Terminal theme** | Dark | Sets the terminal color theme. |
| **Session persistence** | On | Keeps the active Codex session running when you leave HA Codex for another Home Assistant page, then reconnects it when you return. |
| **Preserve terminal history** | On | Keeps the visible browser scrollbar and long inline transcript while the active session persists in the background. Recommended. |
| **Patch compatibility mode** | On | Lets Codex use normal patches on Home Assistant OS, avoiding the nested Bubblewrap restriction that otherwise forces a shell-edit fallback. Command approval behavior is unchanged. |
| **Skip command approvals** | Off | "YOLO mode". New Codex sessions run commands and edit files without asking you first, including Home Assistant reloads and restarts when control actions are enabled. Only turn it on if you review Codex's changes afterwards and keep backups. When off, Codex asks as usual. |
| **Terminal file transfer** | Off | Enables `trz`/`tsz` file transfer so you can attach files to the terminal. Off by default because it can interfere with pasting long text. Turn it on only when you need to move files. |
| **Codex memories** | Off | Starts new Codex sessions with the Codex memories feature enabled, so Codex can remember useful details between sessions. When off, any choice made with `/memories` in Codex still applies. |
| **Allow Home Assistant control actions** | Off | Enables HA Codex's restricted configuration check and reload helper. |
| **Allow Home Assistant Core restart** | Off | Allows the helper to restart Core after a successful configuration check. Requires control actions to be enabled. |

For long reviews, leave **Preserve terminal history** on. A visible gold
history rail at the right edge shows your position in the history: use its
up/down buttons, click or drag its track, use a mouse wheel or trackpad, or
swipe inside the terminal on a touch device. The rail navigates the full
configured history buffer even when Home
Assistant hides the browser's native scrollbar.
Raise **Terminal scrollback** only if 5,000 lines is not enough.

### Patches on Home Assistant OS

Leave **Patch compatibility mode** enabled (the default). Home Assistant OS
does not allow the nested unprivileged Bubblewrap namespace Codex normally uses
for patches. Without this mode, Codex may report that its normal patch mechanism
is unavailable before it touches a file and use a shell-edit fallback instead.
Patch compatibility mode uses HA Codex's existing add-on container boundary so
normal patches work without host, Docker, or Supervisor-management access. It
does not change Codex's command-approval behavior. Disable it only when
diagnosing a sandbox-related issue.

The sandbox mode is fixed when a Codex session **starts**. Because Session
persistence keeps one Codex session running in the background, enabling Patch
compatibility mode only takes effect once a fresh session starts. After changing
the setting, **restart the HA Codex add-on** (not just navigate away and back).

If `apply_patch` reports:

```text
apply patch verification failed: Failed to read file to update ...: fs sandbox
helper failed with status exit status: 1: bwrap: Failed to make / slave:
Permission denied
```

then the current Codex session is running in `workspace-write` instead of
`danger-full-access`, so it is still trying to use Bubblewrap. Recover in one of
two ways:

- Inside Codex, run `/approvals` (or `/status` to confirm the mode) and choose
  **Full Access**. This switches the running session immediately.
- Or restart the HA Codex add-on with Patch compatibility mode enabled, then
  confirm the session reports `danger-full-access`.

This most often happens when a session that started before Patch compatibility
mode was enabled is kept alive by Session persistence, or when the mode was
changed with `/approvals` during the session.

### Skip command approvals

Choosing a mode with `/approvals` inside Codex only lasts for the running
session, so it resets when the add-on restarts. To make "never ask" stick, turn
on **Skip command approvals** and restart HA Codex. Codex then runs commands
without asking, so a reload or restart requested through `ha-codex-ha` also
runs without an approval prompt. The helper still refuses a Core restart until
the configuration check passes. Take a backup before letting Codex work
unattended.

### Home Assistant control actions

No separate API key, token, IP address, or host setup is needed. To allow
Codex to validate configuration or reload supported areas, enable **Allow Home
Assistant control actions** and restart HA Codex. To permit a Home Assistant
Core restart, also enable **Allow Home Assistant Core restart**. Both settings
are off by default.

Codex uses the built-in `ha-codex-ha` helper, which can validate configuration,
reload automations, scripts, scenes, groups, templates, Core configuration, or
Lovelace resources, and restart Core only after validation. Codex must explain
the action and request command approval first, unless **Skip command approvals**
is on. The helper cannot control the
host, Docker, Supervisor, updates, shutdown, or arbitrary Home Assistant
services. It asks a broker process, which holds the Home Assistant API token
under its own user and enforces both settings itself; Codex's terminal never
has the token. The broker logs each request in the add-on log. Refresh the browser after dashboard changes; reloading Lovelace
resources does not reload dashboard YAML or storage configuration by itself.

### Other MCP servers

The helper's limits apply to shell commands only. If you add an MCP server to
Codex yourself, such as HA-MCP, Codex can use its tools for anything they
support, including dashboard edits. Codex describes each change first and asks
for approval before calling an MCP tool that isn't marked read-only, unless
**Skip command approvals** is on. Add a server with `codex mcp add` (type `!`
before it to run it from Codex), then restart HA Codex. The server needs its own Home Assistant
access, such as a long-lived access token. Add only servers you trust: their
tools are not limited by `ha-codex-ha`.

## Copy and paste in the terminal

The browser terminal does not follow every desktop-terminal clipboard habit.
**Ctrl+C is not copy**: Codex receives it as an interrupt that cancels the
current turn, and a second press quits Codex. The persistent session also runs
inside tmux, which owns the mouse so scrolling can move through history, so a
plain drag highlights text only for tmux's internal buffer rather than your
clipboard.

- **Windows (also Linux and ChromeOS):** hold **Shift** while dragging to
  select. The selection is copied automatically and a small ✂ icon flashes;
  **Ctrl+Insert** also copies it. Paste with **Ctrl+Shift+V** or
  **Shift+Insert**. Plain **Ctrl+V** is passed to Codex as a control keystroke
  and does not paste.
- **macOS:** hold **Option ⌥** while dragging to select. The selection is
  copied automatically; **Cmd+C** also copies it. Paste with **Cmd+V**.
- **Reuse output inside Codex:** drag without holding a key (tmux copies it to
  its own buffer), then press **Ctrl-b** followed by **]** to paste it at the
  Codex prompt.

A multi-line paste arrives as one message; press **Enter** to send it. If long
pastes arrive garbled, make sure **Terminal file transfer** is off.

## Attach files to the terminal

You can move files between your device and the workspace, so Codex can read
something you send it (a log, a YAML snippet, a screenshot) or hand you a file
back. This uses `trzsz`, which the terminal turns into a browser file picker —
no extra add-on or share is needed.

**First enable it:** turn on **Terminal file transfer** in the add-on's
Configuration tab and restart HA Codex. It is off by default because it routes
terminal input through a paste/drag handler that can interfere with pasting long
text; leave it off unless you are moving files, and turn it back off afterward
if you paste large prompts often.

The terminal normally shows Codex itself, not a shell prompt, so `trz`/`tsz`
are run from a shell. The quickest way is the built-in shortcut:

- **Attach (upload) a file — the easy way:** press **Ctrl-b** then **u**. A
  short-lived shell opens and runs `trz` for you, so your browser shows a file
  picker. The file is saved into `/homeassistant`, and the window returns to
  Codex when the upload finishes. Then reference it in Codex, for example
  "read `error.log` and tell me what's wrong".
- **Attach from a shell yourself:** open a shell tab with **Ctrl-b** then **c**,
  run `trz`, then return to Codex with **Ctrl-b** then **0**. `cd` first to
  upload into a different folder. At a shell prompt you can also **drag a file
  onto the terminal** to start the upload.
- **Download a file:** in a shell, run `tsz <file>` (for example
  `tsz configuration.yaml`) and your browser downloads it.

Very large files transfer more slowly over the browser connection; for many
files at once, attach a `.zip` and unzip it in the terminal.

If the file picker never appears, your browser may be blocking file dialogs on
an insecure origin — open Home Assistant over HTTPS (for example through Nabu
Casa remote access) and try again.

## Safe workflow

Before asking Codex to change files, start with:

```text
Review my Home Assistant configuration. Do not make any edits; first explain your findings.
```

Before applying a change, use:

```text
Show the exact files and diff you propose. Do not restart Home Assistant.
```

Create a Home Assistant backup and a Git checkpoint before significant edits.

## Limitations

This is a terminal-based Codex workspace, not an Assist conversation agent. It
can read and edit `/homeassistant` because that directory is intentionally
mounted read/write. It cannot control Docker, access the host, or call the
Supervisor-management API, and it has no Home Assistant API token of its own.
Only Home Assistant's ingress can open the terminal; other add-ons on the
internal network are refused. Keep access to your Home Assistant account protected.
