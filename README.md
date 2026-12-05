# Proofread

An [Omarchy](https://omarchy.org) plugin that fixes the grammar of the text you
selected, in any app, with the AI agent you already pay for.

1. Select some text anywhere.
2. Press your Proofread key (or Super+Space → "Proofread").
3. See exactly which characters change: removed in red, added in green.
4. Press **Enter** and the fix replaces your selection. **Esc** leaves it alone.

It uses the agent's command line, so it runs on your existing subscription with
no API keys:

| Agent | Needs | You pick |
|---|---|---|
| **Claude Code** (default) | `claude`, signed in | Any model your account has, thinking level (or off), fast mode where supported |
| **Codex** | `codex`, signed in | Any model in your Codex catalog, reasoning level, Fast or Ultrafast where supported |
| **Custom** | Any command that reads the text on stdin and prints the fix | Whatever your command uses |

The model lists come from the agents themselves, so new models show up
without an update, and each model only offers the thinking levels and speeds
it supports. Defaults: Claude Code with Haiku on low thinking.

## Install

```bash
omarchy plugin add https://github.com/LucasMouraFranco/omarchy-proofread.git --enable
~/.config/omarchy/plugins/lucasmourafranco.proofread/bin/proofread menu-entry
```

The second line adds Proofread to the Omarchy menu (Super+Space → Trigger →
Proofread, or search "proofread"). It adds one line to
`~/.config/omarchy/extensions/omarchy-menu.jsonc`; `proofread menu-entry
--remove` takes it out.

### Bind it to a key

Add this to `~/.config/hypr/bindings.lua`:

```lua
o.bind("SUPER + SHIFT + G", "Proofread", "omarchy-shell shell summon lucasmourafranco.proofread '{}'")
```

## Using it

| Key | Does |
|---|---|
| `Enter` | Replace the selection with the fix |
| `d` | Switch between the changes and the clean result |
| `r` | Ask again |
| `s` or `Tab` | Settings: agent, model, thinking, speed |
| `Esc` | Close without changing anything |

Settings are saved in `~/.config/proofread/config.json`.

### Custom command

In the settings, pick **Custom** and type the command your agent uses for a one-shot
answer. Proofread sends it the instructions and the text on stdin and pastes
whatever it prints. Some examples:

```
opencode run
gemini -p
ollama run llama3.2
```

## How it works

`bin/proofread` does the work outside the shell; `App.qml` is the window
around it.

- **Copy.** It sends Ctrl+C (Ctrl+Shift+C in terminals) to the focused window
  through Hyprland, the way Omarchy's Super+C does, so keys you are still
  holding from your keybind don't mix in. It waits for the clipboard to
  change, then puts your clipboard back. In a terminal with nothing selected,
  it uses what's already on the clipboard, since programs like Claude Code,
  opencode and Neovim copy as you select (never a copy marked as a password).
- **Fix.** The text goes to the agent on stdin. The agent runs in a private,
  empty folder with no tools (Claude Code) or a read-only sandbox (Codex).
- **Models.** `proofread models claude` asks Claude Code for its models the
  way the Agent SDK does; `proofread models codex` reads `codex debug models`.
  Both are cached in `~/.cache/proofread` and refreshed when the settings open.
- **Paste.** It focuses the window you came from and pastes the fix over the
  selection. The copy is marked sensitive, so clipboard histories skip it, and
  your clipboard is restored afterwards.

The text lives only in `$XDG_RUNTIME_DIR/proofread` (in memory, readable only
by you) until you replace or cancel.

## Development

```bash
node --test tests/          # diff and settings logic
bin/proofread --help
```

The shell caches QML by path, so when the plugin folder is a symlink to a
checkout, re-link it under a new name to load your changes:

```bash
cd ~/.config/omarchy/plugins && rm lucasmourafranco.proofread*
ln -s ~/path/to/omarchy-proofread "lucasmourafranco.proofread.dev-$(date +%s)"
```

## License

MIT
