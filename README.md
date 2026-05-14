# tmux Hidden Pane Manager

Hide and restore panes on the fly, with a fuzzy picker that previews
actual pane content and tracks which window each pane came from.

## Install

```bash
mkdir -p ~/.tmux
cp hide-pane.sh pick-hidden.sh ~/.tmux/
chmod +x ~/.tmux/hide-pane.sh ~/.tmux/pick-hidden.sh

# Append the keybindings to your tmux config
cat tmux.conf.snippet >> ~/.tmux.conf

# Reload tmux config
tmux source-file ~/.tmux.conf
```

Requires: `fzf`, `tmux 3.2+` (for `popup`)

## Keybindings (all after prefix)

| Key    | Action                                           |
|--------|--------------------------------------------------|
| `X`    | Hide current pane                                |
| `H`    | Restore a pane to the **left**                   |
| `L`    | Restore a pane to the **right**                  |
| `K`    | Restore a pane **above**                         |
| `J`    | Restore a pane **below**                         |
| `M-h/l/k/j` | Same but shows panes from **all** windows  |
| `S`    | Swap: hide current pane then pick a replacement  |

## How it works

**Hiding** (`prefix X`):
- The first hidden pane creates a special `_hidden` window at the end of
  the session's window list
- Later hidden panes are moved into that same `_hidden` window
- Each hidden pane is tagged with its stable tmux `window_id`, plus the
  source window name for display
- Its title is set to `[source_window] label` where the label is
  automatically derived:
  - nvim, python, node, etc. → uses the command name
  - Shell with a child process (server, etc.) → uses the child's name
  - Idle shell → uses `shell:dirname`

**Restoring** (`prefix H/J/K/L`):
- An fzf popup appears listing hidden panes from the current window
- The right panel shows a live preview of the pane's content (last 30 lines)
- Select one and it's `join-pane`'d into your current window
- If only one pane is hidden, it restores immediately (no picker)

**Cross-window** (`prefix M-h/j/k/l`):
- Same picker but shows all hidden panes regardless of source window
- Use this to move panes between windows

## Debugging

If you want tmux status-line debug messages while hiding/restoring panes:

```bash
export DEBUG_HIDDEN_PANES=1
```

## Workflow example

You have a window named "backend" with: nvim | ai-assistant | terminal

1. Focus the terminal → `prefix X` → hidden as `[backend] shell:myproject`
2. Focus the AI pane → `prefix X` → hidden as `[backend] aider`
3. Now you see only nvim, fullscreen
4. `prefix L` → picker shows your hidden panes with previews → pick `aider`
   → nvim on left, AI on right
5. Done with AI, want terminal back → focus AI → `prefix S` → AI hides,
   picker opens, pick `shell:myproject` → it takes the AI's place

## Customization

- **Change keybindings**: Edit `tmux.conf.snippet` to your preferred keys
- **Hide the _hidden window from status bar**: Uncomment the
  `window-status-format` line in the snippet
- **Default split ratio**: Add `-l 30%` to the `join-pane` calls in
  `pick-hidden.sh` if you want a consistent size
