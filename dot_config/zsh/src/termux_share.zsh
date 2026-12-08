#!/usr/bin/env zsh
# shellcheck shell=bash
#
# Helpers for ~/bin/termux-url-opener and ~/bin/termux-file-editor, the scripts
# that Termux runs when you share a link or a file to it. Only those scripts
# source this file; init.zsh does not.

: "${SHARE_INBOX:=$HOME/storage/shared/Documents/inbox.md}"
typeset -g _share_state=$HOME/.cache/termux-share

# share_inbox_add <text>
#
# Appends <text> to $SHARE_INBOX as one Markdown list item with a timestamp.
# The first line goes on the bullet and the other lines are indented under it,
# so a multi-line entry stays one item. The default path is on shared storage,
# so that note apps and sync apps on the phone can read it.
share_inbox_add() {
  local -a lines=("${(@f)1}")
  local line
  # Without Android's storage permission, Termux can still create and append
  # to files in shared storage, but mkdir -p fails even on a folder that
  # exists, so call it only for a folder that is missing.
  [[ -d ${SHARE_INBOX:h} ]] || mkdir -p -- "${SHARE_INBOX:h}" || return
  {
    print -r -- "- $(date '+%Y-%m-%d %H:%M') ${lines[1]}"
    for line in "${(@)lines[2,-1]}"; do
      print -r -- "${line:+  $line}"
    done
  } >>"$SHARE_INBOX" || return
  print -r -- "Added to $SHARE_INBOX"
}

# share_bg <title> <subject> <command...>
#
# Runs <command> after the share script ends, so that the share session is free
# at once. An ongoing notification shows while the command runs. A second
# notification with the same id replaces it with the result. On failure, a tap
# on the notification opens the log.
share_bg() {
  local title=$1 subject=$2
  shift 2
  local id="$(date +%Y%m%d-%H%M%S)-$RANDOM"
  local log="$_share_state/logs/$id.log"
  mkdir -p -- "$_share_state/logs" "$_share_state/jobs" || return
  # The share script is the session leader of its terminal. When it exits, the
  # kernel sends SIGHUP to the foreground process group. A script has no job
  # control, so the job stays in that process group and must ignore SIGHUP to
  # keep running.
  (
    trap '' HUP
    _share_job "$id" "$log" "$title" "$subject" "$@"
  ) </dev/null >/dev/null 2>&1 &!
  print -r -- "Started in the background. A notification shows the result."
  print -r -- "Log: $log"
}

_share_job() {
  local id=$1 log=$2 title=$3 subject=$4
  shift 4
  local nid="termux-share-$id"
  # termux-wake-lock is one lock for all of Termux, not a counter. One file
  # for each running job lets the last job to finish release the lock, so a
  # job that ends early does not release the lock under a job that still runs.
  : >"$_share_state/jobs/$id"
  termux-wake-lock
  termux-notification --id "$nid" --ongoing -t "$title" -c "$subject"

  if "$@" >"$log" 2>&1; then
    termux-notification --id "$nid" -t "$title: done" -c "$subject"
  else
    # termux-api runs the action with /system/bin/sh, without Termux's
    # environment, so the action sets PATH itself. (qq) quotes the path for
    # that shell.
    termux-notification --id "$nid" -t "$title: failed" \
      -c "$(tail -n 1 -- "$log")" \
      --action "PATH=$PREFIX/bin:\$PATH termux-open --content-type text/plain ${(qq)log}"
  fi

  rm -f -- "$_share_state/jobs/$id"
  local -a running=("$_share_state"/jobs/*(N))
  (($#running)) || termux-wake-unlock
}

# share_youtube_subs <url> <output template>
#
# Writes one subtitle track of a YouTube video as SRT, to the path that
# <output template> (yt-dlp's -o) gives. It takes the first track that exists:
# English or Japanese subtitles that people wrote, then the captions that
# YouTube generated in the language of the video (<lang>-orig), then any other
# subtitles that people wrote.
#
# Do not ask yt-dlp for more tracks, or for a pattern such as 'en.*'. YouTube
# lists a machine translation into each language as a track of its own (en-ar,
# ja-en, ...), and it answers HTTP 429 after very few requests for them. yt-dlp
# then stops at the first failed track and converts none of the tracks it got.
# So the first yt-dlp call reads the track list, and the second one downloads
# only the chosen track from the same info, without a second extraction.
share_youtube_subs() {
  local tmp flag lang
  tmp=$(mktemp -d) || return
  {
    yt-dlp --quiet --no-warnings --no-playlist -J -- "$1" >"$tmp/info.json" || return
    jq -r '
      (.subtitles // {} | keys - ["live_chat"]) as $subs
      | first(
          ($subs[] | select(test("^en(-|$)")) | "--write-subs \(.)"),
          ($subs[] | select(test("^ja(-|$)")) | "--write-subs \(.)"),
          (.automatic_captions // {} | keys[] | select(endswith("-orig"))
            | "--write-auto-subs \(.)"),
          ($subs[] | "--write-subs \(.)")
        )' "$tmp/info.json" | read -r flag lang
    if [[ -z $lang ]]; then
      print -u2 -- "The video has no subtitles."
      return 1
    fi
    yt-dlp --quiet --no-warnings --load-info-json "$tmp/info.json" --skip-download \
      "$flag" --sub-langs "$lang" --convert-subs srt -o "$2"
  } always {
    rm -rf -- "$tmp"
  }
}

# share_youtube_transcript <url>
#
# Prints the subtitles of a YouTube video as plain text, without the cue
# numbers, the timestamps and the tags. YouTube's automatic captions repeat
# each line in the next cue, so uniq removes the lines that repeat.
share_youtube_transcript() {
  local tmp
  tmp=$(mktemp -d) || return
  {
    share_youtube_subs "$1" "$tmp/%(id)s.%(ext)s" >&2 || return
    grep -vhE -- '^[0-9]+$|-->|^[[:space:]]*$' "$tmp"/*.srt | sed -E 's/<[^>]+>//g' | uniq
  } always {
    rm -rf -- "$tmp"
  }
}

share_show_markdown() {
  if (($+commands[glow])); then
    print -r -- "$1" | glow -
  else
    print -r -- "$1"
  fi
}
