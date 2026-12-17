#!/usr/bin/env bash
# prefix + u: copy a URL from this pane's scrollback to the clipboard (through
# yank.sh, so OSC 52 from a remote host). capture-pane -J joins the lines tmux
# wrapped, so a long URL comes back whole, where clicking it in the terminal
# gets only the piece on one row. One URL is copied at once; with more, a menu
# lists the newest nine.
#   urls.sh PANE CLIENT   find the URLs and copy one, or offer the menu
#   urls.sh --copy N PANE copy the Nth URL of the last list (the menu's items)
# Run in the background (run-shell -b): the menu waits for a choice, and a
# foreground run-shell would hold tmux's command queue meanwhile.
set -eu
list=${XDG_RUNTIME_DIR:-/tmp}/tmux-urls-$(id -u)
copy() { printf %s "$(sed -n "${1}p" "$list")" | ~/.tmux/yank.sh; }
# tmux expands formats in messages ("#S", "#(cmd)"): double every # in a URL.
say() { m=$2; tmux display-message -t "$1" "${m//#/##}"; }
if [ "${1:-}" = --copy ]; then
  copy "$2" && say "$3" "copied $(sed -n "${2}p" "$list" | cut -c1-60)"
  exit
fi
pane=$1 client=$2
umask 077
tmux capture-pane -J -p -S -5000 -t "$pane" \
  | grep -oE "https?://[^[:space:]\"'<>\`]+" \
  | awk '{   # drop trailing punctuation, and a ")" only when it closes nothing
      while ($0 ~ /[].,;:>*!?]$/ || ($0 ~ /\)$/ && gsub(/\)/, ")") > gsub(/\(/, "(")))
        $0 = substr($0, 1, length($0) - 1)
      print }' \
  | tac | awk '!seen[$0]++' | head -9 > "$list" || true

n=$(wc -l < "$list")
if [ "$n" -eq 0 ]; then
  say "$pane" "no URLs in this pane"
elif [ "$n" -eq 1 ]; then
  copy 1 && say "$pane" "copied $(cut -c1-60 "$list")"
else
  # The menu must fit the window, or tmux won't draw it: cut long labels.
  width=$(( $(tmux display-message -t "$pane" -p '#{window_width}') - 12 ))
  [ "$width" -gt 80 ] && width=80
  args=() i=0
  while IFS= read -r url; do
    i=$((i + 1))
    label=$url; [ ${#label} -gt "$width" ] && label="${label:0:$((width - 1))}…"
    args+=("${label//#/##}" "$i" "run-shell '~/.tmux/urls.sh --copy $i $pane'")
  done < "$list"
  tmux display-menu -c "$client" -t "$pane" -T "copy URL" -x C -y C "${args[@]}"
fi
