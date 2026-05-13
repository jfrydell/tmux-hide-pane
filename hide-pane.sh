#!/usr/bin/env bash
# ~/.tmux/hide-pane.sh
# Hides the current pane to a _hidden window, tagging it with its source
# window name and a descriptive label based on what's running in it.

# Don't hide the last pane in a window
PANE_COUNT=$(tmux list-panes | wc -l)
if [[ "$PANE_COUNT" -le 1 ]]; then
    tmux display-message "Can't hide the only pane in a window"
    exit 0
fi

# Gather info about the current pane before hiding
PANE_ID=$(tmux display-message -p '#{pane_id}')
PANE_CMD=$(tmux display-message -p '#{pane_current_command}')
PANE_PID=$(tmux display-message -p '#{pane_pid}')
WIN_NAME=$(tmux display-message -p '#W')

# Build a descriptive label
# If it's running a shell, try to get the last command from history or
# fall back to showing the current directory basename
if [[ "$PANE_CMD" == "bash" || "$PANE_CMD" == "zsh" || "$PANE_CMD" == "fish" || "$PANE_CMD" == "sh" ]]; then
    # Try to get the foreground process group — if there's a child process
    # running (like a server), show that instead
    CHILD_CMD=$(ps -o comm= --ppid "$PANE_PID" 2>/dev/null | head -1)
    if [[ -n "$CHILD_CMD" ]]; then
        LABEL="$CHILD_CMD"
    else
        # It's just a shell prompt — show the working directory
        PANE_PATH=$(tmux display-message -p -t "$PANE_ID" '#{pane_current_path}')
        DIR_NAME=$(basename "$PANE_PATH")
        LABEL="shell:$DIR_NAME"
    fi
else
    # Not a shell — use the command name directly (nvim, python, node, etc.)
    LABEL="$PANE_CMD"
fi

# Final title format: [source_window] label
TITLE="[${WIN_NAME}] ${LABEL}"

# Set the pane title before breaking it out
tmux select-pane -t "$PANE_ID" -T "$TITLE"

# Break the pane to the _hidden window (create it if needed)
# -d = don't follow focus to the new window
if tmux list-windows -F '#W' | grep -q '^_hidden$'; then
    tmux break-pane -d -t :_hidden -s "$PANE_ID"
else
    tmux break-pane -d -n _hidden -s "$PANE_ID"
fi

tmux display-message "Hidden: $TITLE"
