#!/usr/bin/env bash

set -eu

hidden_prefix=${HIDDEN_PREFIX:-_hidden}

tmux display-message -p '#{session_id}' >/dev/null 2>&1 || {
    printf '%s\n' "hide-pane.sh must run inside tmux" >&2
    exit 1
}

pane_count=$(tmux display-message -p '#{window_panes}')
if [ "${pane_count}" -le 1 ]; then
    tmux display-message "Can't hide the last pane in a window"
    exit 0
fi

pane_id=$(tmux display-message -p '#{pane_id}')
pane_pid=$(tmux display-message -p '#{pane_pid}')
pane_cmd=$(tmux display-message -p '#{pane_current_command}')
pane_path=$(tmux display-message -p '#{pane_current_path}')
window_name=$(tmux display-message -p '#W')

is_shell_command() {
    case "$1" in
        sh|ash|bash|dash|fish|ksh|mksh|zsh)
            return 0
            ;;
        *)
            return 1
            ;;
    esac
}

first_child_command() {
    if command -v pgrep >/dev/null 2>&1; then
        child_pid=$(pgrep -P "$1" 2>/dev/null | head -n 1 || true)
        if [ -n "${child_pid:-}" ]; then
            ps -o comm= -p "${child_pid}" 2>/dev/null | head -n 1 || true
            return 0
        fi
    fi

    ps -axo ppid=,comm= 2>/dev/null | awk -v target="$1" '
        $1 == target {
            sub(/^[[:space:]]+/, "", $2)
            print $2
            exit
        }
    '
}

normalize_label() {
    printf '%s' "$1" | tr '\n' ' ' | sed 's/[[:space:]][[:space:]]*/ /g; s/^ //; s/ $//'
}

if is_shell_command "${pane_cmd}"; then
    child_cmd=$(first_child_command "${pane_pid}")
    if [ -n "${child_cmd}" ]; then
        label=$(basename "${child_cmd}")
    else
        label="shell:$(basename "${pane_path}")"
    fi
else
    label=$(basename "${pane_cmd}")
fi

label=$(normalize_label "${label}")
[ -n "${label}" ] || label="pane"

title="[${window_name}] ${label}"
hidden_window_name="${hidden_prefix} ${title}"

tmux select-pane -t "${pane_id}" -T "${title}"
tmux break-pane -d -s "${pane_id}"

new_window_id=$(
    tmux list-panes -a -F '#{pane_id} #{window_id}' | awk -v target="${pane_id}" '
        $1 == target {
            print $2
            exit
        }
    '
)

if [ -z "${new_window_id}" ]; then
    tmux display-message "Hidden pane created, but its window could not be renamed"
    exit 1
fi

tmux rename-window -t "${new_window_id}" "${hidden_window_name}"
tmux display-message "Hidden: ${title}"
