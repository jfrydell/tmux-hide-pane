#!/usr/bin/env bash

set -eu

split_dir=
before_flag=-b
show_all=0
hidden_prefix=${HIDDEN_PREFIX:-_hidden}

usage() {
    printf '%s\n' "Usage: pick-hidden.sh -h|-v [-after] [-a]" >&2
    exit 1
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

current_window=$(tmux display-message -p '#W')
target_pane=$(tmux display-message -p '#{pane_id}')
all_hidden=$(
    tmux list-panes -a -F '#{pane_id}	#{window_name}	#{pane_title}' | awk -F '	' -v prefix="${hidden_prefix}" '
        index($2, prefix) == 1 {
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
        printf '%s\n' "${all_hidden}" | awk -F '	' -v current="${current_window}" '
            index($3, "[" current "] ") == 1 {
                print
            }
        '
    )

    if [ -z "${matches}" ]; then
        tmux display-message "No hidden panes from ${current_window}"
        exit 0
    fi

    picker_header="Hidden panes from ${current_window}"
fi

display_rows=$(
    printf '%s\n' "${matches}" | awk -F '	' '
        {
            title = $3
            sub(/^\[[^]]*\] /, "", title)
            printf "%s\t%s\t%s\n", $1, title, $2
        }
    '
)

line_count=$(printf '%s\n' "${display_rows}" | awk 'NF {count++} END {print count + 0}')

choose_immediately=0
if [ "${line_count}" -eq 1 ]; then
    choose_immediately=1
fi

cleanup() {
    [ -n "${list_file:-}" ] && rm -f "${list_file}"
    [ -n "${result_file:-}" ] && rm -f "${result_file}"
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
    popup_command="fzf --delimiter='	' --with-nth=2,3 --reverse --header=${quoted_header} --preview=\"tmux capture-pane -t {1} -p -S -30\" --preview-window='right:60%:wrap' < ${quoted_list_file} > ${quoted_result_file}"

    tmux popup -w 80% -h 70% -E "${popup_command}"

    if [ ! -s "${result_file}" ]; then
        exit 0
    fi

    selected_row=$(sed -n '1p' "${result_file}")
fi

selected_pane=$(printf '%s\n' "${selected_row}" | awk -F '	' 'NR == 1 {print $1}')
selected_title=$(tmux display-message -p -t "${selected_pane}" '#{pane_title}')
clean_title=$(printf '%s\n' "${selected_title}" | sed 's/^\[[^]]*\] //')

if [ -n "${before_flag}" ]; then
    tmux join-pane "${split_dir}" "${before_flag}" -s "${selected_pane}" -t "${target_pane}"
else
    tmux join-pane "${split_dir}" -s "${selected_pane}" -t "${target_pane}"
fi

tmux select-pane -t "${selected_pane}" -T "${clean_title}"
