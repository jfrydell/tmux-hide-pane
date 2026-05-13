#!/usr/bin/env bash
# ~/.tmux/pick-hidden.sh
# Shows a fuzzy picker of hidden panes with live preview of pane content.
# Filters to panes from the current window by default; pass -a for all.
#
# Usage: pick-hidden.sh [-h|-v] [-after] [-a]
#   -h / -v    = horizontal or vertical split direction
#   -after     = place restored pane after (right/below) instead of before (left/above)
#   -a         = show all hidden panes, not just those from current window

SPLIT_DIR="-h"
BEFORE_FLAG="-b"
SHOW_ALL=0

while [[ $# -gt 0 ]]; do
    case "$1" in
        -h) SPLIT_DIR="-h"; shift ;;
        -v) SPLIT_DIR="-v"; shift ;;
        -after) BEFORE_FLAG=""; shift ;;
        -a) SHOW_ALL=1; shift ;;
        *) shift ;;
    esac
done

# Find the _hidden window
HIDDEN_WIN=$(tmux list-windows -F '#{window_index} #W' | awk '$2 == "_hidden" {print $1}')

if [[ -z "$HIDDEN_WIN" ]]; then
    tmux display-message "No hidden panes"
    exit 0
fi

CUR_WIN=$(tmux display-message -p '#W')

# List hidden panes: pane_id | pane_title
# Title format is "[source_window] label" as set by hide-pane.sh
ALL_PANES=$(tmux list-panes -t ":${HIDDEN_WIN}" -F '#{pane_id}|#{pane_title}')

if [[ -z "$ALL_PANES" ]]; then
    tmux display-message "No hidden panes"
    exit 0
fi

# Filter to current window's panes unless -a was passed
if [[ "$SHOW_ALL" -eq 0 ]]; then
    PANES=$(echo "$ALL_PANES" | grep "|\\[${CUR_WIN}\\] ")
    if [[ -z "$PANES" ]]; then
        # Nothing hidden for this window — show all with a hint
        PANES="$ALL_PANES"
        HEADER="No panes hidden from '$CUR_WIN' — showing all"
    else
        HEADER="Hidden panes from '$CUR_WIN' (use prefix+A for all)"
    fi
else
    PANES="$ALL_PANES"
    HEADER="All hidden panes"
fi

# Format for display: "pane_id  title"
DISPLAY=$(echo "$PANES" | awk -F'|' '{printf "%s  %s\n", $1, $2}')

LINE_COUNT=$(echo "$DISPLAY" | wc -l)

# If only one option, skip the picker
if [[ "$LINE_COUNT" -eq 1 ]]; then
    CHOSEN_ID=$(echo "$DISPLAY" | awk '{print $1}')
else
    # Use tmux popup with fzf + preview showing actual pane content
    # The preview command captures the pane content for the selected pane
    CHOSEN=$(echo "$DISPLAY" | tmux popup -w 80% -h 70% -E "\
        fzf --reverse \
            --header='$HEADER' \
            --no-info \
            --preview='tmux capture-pane -t {1} -p -S -30' \
            --preview-window=right:50%:wrap")

    if [[ -z "$CHOSEN" ]]; then
        exit 0  # user cancelled
    fi

    CHOSEN_ID=$(echo "$CHOSEN" | awk '{print $1}')
fi

# Join the chosen pane into the current window
TARGET=$(tmux display-message -p '#{pane_id}')

if [[ -n "$BEFORE_FLAG" ]]; then
    tmux join-pane "$SPLIT_DIR" "$BEFORE_FLAG" -s "$CHOSEN_ID" -t "$TARGET"
else
    tmux join-pane "$SPLIT_DIR" -s "$CHOSEN_ID" -t "$TARGET"
fi

# Optionally update the pane title to remove the [window] prefix since it's
# back in a visible window now (keeps the label part)
NEW_TITLE=$(tmux display-message -p -t "$CHOSEN_ID" '#{pane_title}' | sed 's/^\[.*\] //')
tmux select-pane -t "$CHOSEN_ID" -T "$NEW_TITLE"

# If the _hidden window is now empty, tmux auto-destroys it — nothing to clean up
