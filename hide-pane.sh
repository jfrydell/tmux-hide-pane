#!/usr/bin/env bash

set -eu

hidden_window_name=${HIDDEN_WINDOW_NAME:-${HIDDEN_PREFIX:-_hidden}}
debug_enabled=${DEBUG_HIDDEN_PANES:-0}

debug() {
    [ "${debug_enabled}" = "1" ] || return 0
    tmux display-message "[hidden-debug] $*"
}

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
session_id=$(tmux display-message -p '#{session_id}')
source_window_id=$(tmux display-message -p '#{window_id}')
source_window_name=$(tmux display-message -p '#W')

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

title="[${source_window_name}] ${label}"

tmux set-option -p -t "${pane_id}" @hidden_source_window_id "${source_window_id}"
tmux set-option -p -t "${pane_id}" @hidden_source_window_name "${source_window_name}"
tmux set-option -p -t "${pane_id}" @hidden_label "${label}"

tmux select-pane -t "${pane_id}" -T "${title}"
hidden_target_pane=$(
    tmux list-panes -a -F '#{session_id}	#{window_name}	#{pane_id}' | awk -F '	' -v current_session="${session_id}" -v hidden_name="${hidden_window_name}" '
        $1 == current_session && $2 == hidden_name {
            print $3
            exit
        }
    '
)

last_window_id=$(
    tmux list-windows -F '#{session_id}	#{window_id}' | awk -F '	' -v current_session="${session_id}" '
        $1 == current_session {
            last = $2
        }
        END {
            print last
        }
    '
)

debug "hide pane=${pane_id} src_window=${source_window_id} src_name=${source_window_name} label=${label}"

if [ -n "${hidden_target_pane}" ]; then
    debug "joining hidden pane into ${hidden_window_name} via target=${hidden_target_pane}"
    tmux join-pane -d -s "${pane_id}" -t "${hidden_target_pane}"
else
    debug "creating hidden window ${hidden_window_name} after window=${last_window_id}"
    tmux break-pane -d -a -t "${last_window_id}" -s "${pane_id}" -n "${hidden_window_name}"
fi

tmux display-message "Hidden: ${title}"
