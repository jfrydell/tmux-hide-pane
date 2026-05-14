#!/usr/bin/env bash

set -eu

split_dir=
before_flag=-b
show_all=0
hidden_window_name=${HIDDEN_WINDOW_NAME:-${HIDDEN_PREFIX:-_hidden}}
debug_enabled=${DEBUG_HIDDEN_PANES:-0}

usage() {
    printf '%s\n' "Usage: pick-hidden.sh -h|-v [-after] [-a]" >&2
    exit 1
}

debug() {
    [ "${debug_enabled}" = "1" ] || return 0
    tmux display-message "[hidden-debug] $*"
}

clear_hidden_metadata() {
    tmux set-option -p -t "$1" @hidden_source_window_id "" >/dev/null 2>&1 || true
    tmux set-option -p -t "$1" @hidden_source_window_name "" >/dev/null 2>&1 || true
    tmux set-option -p -t "$1" @hidden_label "" >/dev/null 2>&1 || true
}

shell_quote() {
    printf "'%s'" "$(printf '%s' "$1" | sed "s/'/'\\\\''/g")"
}

tmux display-message -p '#{session_id}' >/dev/null 2>&1 || {
    printf '%s\n' "pick-hidden.sh must run inside tmux" >&2
    exit 1
}

while [ "$#" -gt 0 ]; do
    case "$1" in
        -h|-v)
            split_dir=$1
            ;;
        -after)
            before_flag=
            ;;
        -a)
            show_all=1
            ;;
        *)
            usage
            ;;
    esac
    shift
done

[ -n "${split_dir}" ] || usage

current_window_id=$(tmux display-message -p '#{window_id}')
current_window_name=$(tmux display-message -p '#W')
session_id=$(tmux display-message -p '#{session_id}')
target_pane=$(tmux display-message -p '#{pane_id}')
all_hidden=$(
    tmux list-panes -a -F '#{session_id}	#{pane_id}	#{window_name}	#{@hidden_source_window_id}	#{@hidden_source_window_name}	#{@hidden_label}	#{pane_title}' | awk -F '	' -v current_session="${session_id}" -v hidden_name="${hidden_window_name}" '
        $1 == current_session && $3 == hidden_name && $4 != "" {
            print
        }
    '
)

if [ -z "${all_hidden}" ]; then
    tmux display-message "No hidden panes"
    exit 0
fi

if [ "${show_all}" -eq 1 ]; then
    matches="${all_hidden}"
    picker_header="All hidden panes"
else
    matches=$(
        printf '%s\n' "${all_hidden}" | awk -F '	' -v current="${current_window_id}" '
            $4 == current {
                print
            }
        '
    )

    if [ -z "${matches}" ]; then
        tmux display-message "No hidden panes from ${current_window_name}"
        exit 0
    fi

    picker_header="Hidden panes from ${current_window_name}"
fi

debug "restore target=${target_pane} current_window=${current_window_id} show_all=${show_all}"

display_rows=$(
    printf '%s\n' "${matches}" | awk -F '	' '
        {
            label = $6
            if (label == "") {
                label = $7
                sub(/^\[[^]]*\] /, "", label)
            }
            source_name = $5
            if (source_name == "") {
                source_name = "unknown"
            }
            printf "%s\t%s\t%s\n", $2, label, source_name
        }
    '
)

line_count=$(printf '%s\n' "${display_rows}" | awk 'NF {count++} END {print count + 0}')

choose_immediately=0
if [ "${line_count}" -eq 1 ]; then
    choose_immediately=1
fi

cleanup() {
    if [ -n "${list_file:-}" ]; then
        rm -f "${list_file}"
    fi
    if [ -n "${result_file:-}" ]; then
        rm -f "${result_file}"
    fi
    return 0
}

trap cleanup EXIT INT TERM

if [ "${choose_immediately}" -eq 1 ]; then
    selected_row=${display_rows}
else
    list_file=$(mktemp)
    result_file=$(mktemp)
    printf '%s\n' "${display_rows}" > "${list_file}"

    quoted_header=$(shell_quote "${picker_header}")
    quoted_list_file=$(shell_quote "${list_file}")
    quoted_result_file=$(shell_quote "${result_file}")
    popup_command="fzf --delimiter='	' --with-nth=2,3 --reverse --header=${quoted_header} --preview=\"tmux capture-pane -t {1} -p -S -30\" --preview-window='right:60%:wrap' < ${quoted_list_file} > ${quoted_result_file} || true"

    tmux popup -w 80% -h 70% -E "${popup_command}"

    if [ ! -s "${result_file}" ]; then
        exit 0
    fi

    selected_row=$(sed -n '1p' "${result_file}")
fi

selected_pane=$(printf '%s\n' "${selected_row}" | awk -F '	' 'NR == 1 {print $1}')
selected_label=$(tmux display-message -p -t "${selected_pane}" '#{@hidden_label}')

if [ -z "${selected_label}" ]; then
    selected_title=$(tmux display-message -p -t "${selected_pane}" '#{pane_title}' || true)
    selected_label=$(printf '%s\n' "${selected_title}" | sed 's/^\[[^]]*\] //')
fi

[ -n "${selected_label}" ] || selected_label="pane"
debug "joining pane=${selected_pane} into target=${target_pane} split=${split_dir} before=${before_flag:-0}"

if [ -n "${before_flag}" ]; then
    tmux join-pane "${split_dir}" "${before_flag}" -s "${selected_pane}" -t "${target_pane}"
else
    tmux join-pane "${split_dir}" -s "${selected_pane}" -t "${target_pane}"
fi

debug "joined pane=${selected_pane}; clearing hidden metadata"
clear_hidden_metadata "${selected_pane}"
tmux select-pane -t "${selected_pane}" -T "${selected_label}" >/dev/null 2>&1 || true
