# claude-pick

If you have two or more Claude Code accounts (`~/.claude`, `~/.claude-work`, ...), `claude-pick` tells you which one to
start your next session on: the one with the most of its 5-hour and weekly limits left.

```console
$ claude-pick
work         5-hour  12%  week  40%  ok
claude       5-hour  67%  week  96%  near limit
spare        signed out
use: env CLAUDE_CONFIG_DIR=/Users/you/.claude-work claude
$ eval "$(claude-pick --cmd) -p 'fix the flaky test'"   # start on whichever account has the most room
$ claude-pick --json                                # every account, for scripts and agents
```

Accounts at 90% of either window, signed out, or with no figures yet are never picked; it exits 1 when none is left.

It picks between your own Claude accounts and nothing else. [sno-station](https://github.com/sno-ai/sno-station) hands a
task to Codex when Claude hits its limit; [herdr-agent-usage](https://github.com/levi-qiao/herdr-agent-usage) shows
usage for many agents inside Herdr. `claude-pick` is a plain command for any terminal, script or agent, needs only
Python's standard library, and reads the sign-in Claude Code already keeps.

## Install

```sh
git clone https://github.com/kevin-nous/claude-pick && cd claude-pick
./install.sh
```

This puts `claude-pick` and `claude-pick-refresh` in `~/.local/bin` and copies them to `~/.local/share/claude-pick`. On
macOS it adds a launchd job that refreshes the figures every 5 minutes
(`~/Library/LaunchAgents/dev.claude-pick.refresh.plist`, log in `~/Library/Logs/claude-pick-refresh.log`); elsewhere
it prints a crontab line to add yourself. `./install.sh --uninstall` takes it all out again.

## How it works

`claude-pick-refresh` ([refresh.py](refresh.py)) writes the figures; `claude-pick` only reads what it wrote.

- Accounts: `~/.claude` and every `~/.claude-<name>` folder that has a sign-in, labelled `claude` and `<name>`. To
  choose them yourself, list them in `~/.config/claude-pick/accounts`, one per line: `~/.claude-work Work`.
- The sign-in is read, never refreshed or changed: on macOS from the Keychain item Claude Code itself keeps (or
  `<folder>/.credentials.json` when there is none), elsewhere from `<folder>/.credentials.json`. It's sent only to
  Anthropic's own usage endpoint (the one Claude Code's `/usage` screen uses), about once per account every 5
  minutes, and it backs off when told to.
- Each account is ranked by room left: usable accounts first, by 5-hour use then weekly use. An account whose last
  refresh failed, or whose figures are over 15 minutes old, still ranks on its last figures: `error` says why, and
  `stale` marks old ones.

`claude-pick --cmd` prints only the command for the best account. `claude-pick --json` prints
`{"best": "<command or null>", "accounts": [...]}`, each account with `label`, `config_dir`, `command`, `state`
(`ok`, `near limit`, `signed out`, `no data`), `usable`, `five_hour`, `seven_day`, `five_hour_resets_at`,
`minutes_old`, `stale` and `error`.

It doesn't move a session that is already running onto another account: start the next one with `claude-pick --cmd`
instead.

## The cache files

Anything can read these: `claude-pick`, the Herdr panel, your own scripts, an agent deciding where to send work. The
refresher only adds fields, never renames or removes them.

- `~/.cache/claude-quota/<key>.json`, one per account, where `<key>` is the first 8 hex characters of the SHA-256 of
  the account's config folder as an absolute path, `~` expanded and no trailing slash (e.g. `/Users/you/.claude-work`).
- `~/.cache/claude-quota/index.json`: `[{"label": "work", "file": "1a2b3c4d.json"}, ...]`.

```json
{
  "label": "work",
  "fetched_at": 1764849600.0,
  "usage": {
    "five_hour": {"utilization": 12.0, "resets_at": "2026-12-04T15:00:00+00:00"},
    "seven_day": {"utilization": 40.0, "resets_at": "2026-12-09T09:00:00+00:00"}
  },
  "error": "rate-limited",
  "error_at": 1764849900.0,
  "backoff_until": 1764850200.0
}
```

- `fetched_at`: Unix seconds when `usage` was fetched. Treat figures over 15 minutes old as stale.
- `usage`: Anthropic's usage reply as it came. `utilization` is a percentage (0-100); a window can be `null`.
- `error`, `error_at`, `backoff_until`: only while the last refresh failed. `usage` then still holds the last good
  figures.

The files hold the folder's label and the figures, never the sign-in or an email address.

## Optional: a usage panel for Herdr

![The usage panel: three accounts, one near its limit, one rate-limited](shots/claude-usage-light.png)

If you use the [Herdr](https://herdr.dev) desktop app, `./install.sh --herdr` also adds a panel under the sidebar with
one row per account: 5-hour use and when it resets on the left, the weekly figures on the right, each coloured by how
close it is. A row fades when its figures are over 15 minutes old, and if the last refresh failed it says why
("rate-limited · retry 18:33"; hover for since when). It reads the same cache files and nothing else.

The install writes a `claude-usage` layout (Herdr's own main layout with the panel in it): switch to it with
ctrl-shift-l. To put the panel in another layout, add this block to its `sidebar`, above `sidebar-footer`:

```json
{"id": "usage", "type": "block", "size": {"px": 112}, "content": {"mod": "claude-usage"}}
```

Herdr must have run once (so `~/.config/herdr-app` exists, or set `HERDR_APP_HOME`). Tested with Herdr 0.1.20.

## Tests

```sh
python3 -m unittest      # the refresher, claude-pick and install.sh
node --test herdr        # the panel's pure logic
```

MIT licence.
