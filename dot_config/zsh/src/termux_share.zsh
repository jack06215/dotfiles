#!/usr/bin/env zsh
# shellcheck shell=bash
#
# Helpers for ~/bin/termux-url-opener and ~/bin/termux-file-editor, the scripts
# that Termux runs when you share a link or a file to it. Only those scripts
# and ~/.local/bin/share source this file; init.zsh does not.

: "${SHARE_INBOX:=$HOME/storage/shared/Documents/inbox.md}"
typeset -g _share_state=$HOME/.cache/termux-share
# The monorepo worktree that run_after_sync-tasker keeps on master. Helpers run
# its Python modules from there with Termux's python3, as the Tasker launchers
# do, so that a branch checked out in the main clone does not change them.
typeset -g _share_monorepo=$HOME/.local/share/tasker/monorepo
# The rows of PayPay CSVs that MoneyForward ME loaded. See
# share_paypay_to_moneyforward.
typeset -g _share_paypay_sent=${XDG_STATE_HOME:-$HOME/.local/state}/moneyforward/paypay-sent.txt

# share [<file>]
#
# Opens Android's share sheet for <file>, or for the text on stdin, so that you
# can send it to another app: `share report.pdf`, `git diff | share`. The other
# app reads the file through Termux:API, so a file in Termux's private storage
# works too. ~/.local/bin/share runs this function for the callers that are not
# an interactive shell.
function share() {
  if (($# > 1)) || { (($# == 0)) && [[ -t 0 ]]; }; then
    print -ru2 -- 'usage: share <file>, or: <command> | share'
    return 64
  fi
  termux-share -a send "$@"
}

# share_free_path <path>
#
# Prints <path>, or, if a file is there already, <path> with the date and time
# added before the extension.
function share_free_path() {
  local p=$1
  [[ -e $p ]] && p=${p:r}-$(date +%Y%m%d-%H%M%S)${${p:e}:+.${p:e}}
  print -r -- "$p"
}

# share_inbox_add <text>
#
# Appends <text> to $SHARE_INBOX as one Markdown list item with a timestamp.
# The first line goes on the bullet and the other lines are indented under it,
# so a multi-line entry stays one item. The default path is on shared storage,
# so that note apps and sync apps on the phone can read it.
function share_inbox_add() {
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
#
# <command> can write the path of each file that it makes to $SHARE_OUTPUT, one
# on each line, as share_yt_dlp does. If it makes one file, the result
# notification gets a Share button for that file.
function share_bg() {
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

function _share_job() {
  local id=$1 log=$2 title=$3 subject=$4
  shift 4
  local nid="termux-share-$id"
  local -x SHARE_OUTPUT="$_share_state/logs/$id.files"
  # termux-wake-lock is one lock for all of Termux, not a counter. One file
  # for each running job lets the last job to finish release the lock, so a
  # job that ends early does not release the lock under a job that still runs.
  : >"$_share_state/jobs/$id"
  termux-wake-lock
  termux-notification --id "$nid" --ongoing -t "$title" -c "$subject"

  if "$@" >"$log" 2>&1; then
    local -a made button
    [[ -s $SHARE_OUTPUT ]] && made=("${(@f)"$(<$SHARE_OUTPUT)"}")
    # termux-open, as in the failure action below. Both actions ask the Termux
    # app to open a screen from the background, which Android allows only for
    # some apps, so if one of them works, the other does too.
    (($#made == 1)) && button=(--button1 Share --button1-action
      "PATH=$PREFIX/bin:\$PATH termux-open --send --chooser ${(qq)made[1]}")
    termux-notification --id "$nid" -t "$title: done" -c "$subject" "${button[@]}"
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

# share_yt_dlp <yt-dlp argument>...
#
# Runs yt-dlp as a share_bg command. Music and gallery apps list only the files
# in Android's media index, and Android does not add the files that Termux
# writes, so termux-media-scan adds each finished file. The path of each file
# also goes to $SHARE_OUTPUT, for the Share button. yt-dlp gives both of them
# the final path, after the conversions and the renames.
function share_yt_dlp() {
  yt-dlp --exec termux-media-scan --print-to-file after_move:filepath "$SHARE_OUTPUT" "$@"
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
function share_youtube_subs() {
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
function share_youtube_transcript() {
  local tmp
  tmp=$(mktemp -d) || return
  {
    share_youtube_subs "$1" "$tmp/%(id)s.%(ext)s" >&2 || return
    grep -vhE -- '^[0-9]+$|-->|^[[:space:]]*$' "$tmp"/*.srt | sed -E 's/<[^>]+>//g' | uniq
  } always {
    rm -rf -- "$tmp"
  }
}

# share_claude <tools> <prompt>
#
# Prints Claude's answer to <prompt>, with the text on stdin. A caller that has
# no text redirects stdin from /dev/null, or claude -p waits for stdin before
# it starts.
#
# Claude gets only <tools>: '' for none, Read, or WebFetch. The shared text,
# PDFs, images and pages come from other people, and text in them must not be
# able to make Claude run commands or read other files.
function share_claude() {
  local -a opts=(--tools "$1")
  # In -p mode Claude cannot ask for permission, so a tool that needs it
  # fails. WebFetch needs it. Read needs it only outside the working
  # directory, and an allow rule would remove that limit, so Read gets none.
  [[ $1 == WebFetch ]] && opts+=(--allowed-tools WebFetch)
  print -ru2 -- 'Claude is writing...'
  # The prompt goes before the options, because --tools and --allowed-tools
  # take all the words after them as tool names.
  claude -p "$2" "${opts[@]}"
}

# share_image_text <image>
#
# Prints the text in <image>, as Claude reads it, or a short description of an
# image that has no text. Claude runs in a temporary folder that holds only a
# copy of the image, so Read cannot reach other files (see share_claude). The
# copy is a JPEG, which Claude reads, from any format that magick reads, such
# as HEIC, and -auto-orient turns a photo upright.
function share_image_text() {
  local tmp
  tmp=$(mktemp -d) || return
  {
    magick "$1"'[0]' -auto-orient -resize '2000x2000>' -quality 92 "$tmp/image.jpg" || return
    (cd -- "$tmp" && share_claude Read 'Read the image image.jpg. Write out all the text in it, in reading order, and keep its line breaks. If the image has no text, describe it in one or two sentences. Write only that.' </dev/null)
  } always {
    rm -rf -- "$tmp"
  }
}

# share_pdf_summary <pdf>
#
# Prints Claude's summary of <pdf>, in Markdown. Claude gets the text layer of
# the PDF, up to 300 KB of it, which fits in Claude's context. A scan has no
# text layer, so then Claude reads the pages as images, from a copy in a
# temporary folder as in share_image_text. That costs more and takes longer.
function share_pdf_summary() {
  local prompt='Summarize the document. Write Markdown: one sentence that says what the document is, then the key points as a bulleted list. Write in English. Write only the summary.'
  local tmp
  tmp=$(mktemp -d) || return
  {
    pdftotext -- "$1" "$tmp/text.txt" || return
    if grep -q '[^[:space:]]' "$tmp/text.txt"; then
      (($(wc -c <"$tmp/text.txt") > 300000)) \
        && print -ru2 -- 'The PDF is long, so Claude gets only the first 300 KB of its text.'
      head -c 300000 -- "$tmp/text.txt" | share_claude '' "$prompt The text of the document is below."
    else
      print -ru2 -- 'The PDF has no text, so Claude reads its pages as images.'
      cp -- "$1" "$tmp/document.pdf" || return
      (cd -- "$tmp" && share_claude Read "Read the PDF document.pdf. $prompt" </dev/null)
    fi
  } always {
    rm -rf -- "$tmp"
  }
}

# share_page_markdown <url>
#
# Opens the share sheet for the page at <url> as a Markdown file. Lightpanda
# runs the scripts of the page before it converts the page, so a page that
# makes its text with JavaScript gives the text that a browser shows.
# --fail-on-http-error stops at an error page, such as a 404, so that the error
# page is not shared.
#
# The app that gets the file reads it through Termux:API after the share sheet
# closes, so the file is deleted only after a key press. The file is in
# $TMPDIR, which Termux empties when it exits. So a file stays there only until
# then if you close the session without a key press.
function share_page_markdown() {
  setopt local_options extended_glob
  local dir name
  # The receiving app shows the file name, and some apps save the file with it.
  # 80 characters keep a name with multibyte letters below the 255-byte limit.
  name=${${${${1#*://}%%[?#]*}//[^[:alnum:]._-]##/-}%%-##}
  name=${name[1,80]:-page}.md
  dir=$(mktemp -d -p "${TMPDIR:-$PREFIX/tmp}") || return
  {
    print -ru2 -- 'Lightpanda is loading the page...'
    lightpanda fetch --dump markdown --fail-on-http-error --log-level error "$1" >"$dir/$name" \
      || { print -ru2 -- "Lightpanda could not load the page (exit status $?)."; return 1; }
    share "$dir/$name" || return
    print -rn -- 'When the app has the file, press any key to delete it.'
    read -sk1
  } always {
    rm -rf -- "$dir"
  }
}

# share_is_paypay_csv <file>
#
# Returns 0 if <file> is a PayPay transaction history CSV. It returns 1 while
# the worktree has no packages/moneyforward, so the menu leaves the item out.
function share_is_paypay_csv() {
  _share_split_paypay_csv check "$1" 2>/dev/null
}

# share_paypay_to_moneyforward <csv>
#
# Sends a PayPay transaction history CSV to MoneyForward ME. MoneyForward ME
# reads at most 100 transactions from one file, and takes the file only from
# the share sheet. So this splits <csv> into parts of at most 100 rows, in a
# folder next to it, and opens the share sheet for one part at a time.
#
# MoneyForward ME can save a row twice when it reads it twice. So after each
# part you say whether it loaded, and a part that loaded is recorded in
# $_share_paypay_sent. The split leaves out the rows recorded there, so an
# export that overlaps one you sent, or a second run on the same export, sends
# only the new rows.
#
# The app that gets a part reads it through Termux:API after the share sheet
# closes, so a part is deleted only after you answer for it. <csv> is deleted
# when every part loaded. If you stop, run the menu on <csv> again to send the
# rest.
function share_paypay_to_moneyforward() {
  local csv=${1:a}
  local dir choice i=1
  local -a parts
  dir=$(share_free_path "${csv:r}-parts")
  # Unquoted, so that no output gives no parts instead of one empty part.
  parts=(${(f)"$(_share_split_paypay_csv split --sent-file "$_share_paypay_sent" "$csv" "$dir")"}) || return
  if ((!$#parts)); then
    rm -- "$csv" && print -r -- 'Deleted the CSV.'
    return
  fi
  if gum confirm 'Send them to MoneyForward ME, one part at a time?'; then
    while ((i <= $#parts)); do
      share "$parts[i]" || break
      choice=$(gum choose 'It loaded' 'Send it again' 'Stop' \
        --header="Part $i of $#parts: pick MoneyForward ME in the share sheet, not Termux. After it saves the rows:") \
        || choice=Stop
      case $choice in
        'It loaded')
          _share_paypay_record "$parts[i]" || break
          ((i++))
          ;;
        'Send it again') ;;
        *) break ;;
      esac
    done
  fi
  rm -- "${parts[@]}" && rmdir -- "$dir"
  if ((i > $#parts)); then
    rm -- "$csv" && print -r -- 'Sent every part. Deleted the CSV.'
  else
    print -r -- "Stopped before part $i of $#parts. To send the rest, run:"
    print -r -- "  ~/bin/termux-file-editor ${(q)csv}"
    return 1
  fi
}

# share_paypay_mark_sent <csv>
#
# Records every row of a PayPay CSV in $_share_paypay_sent without sending it,
# for an export that MoneyForward ME already has, so that later splits leave
# its rows out.
function share_paypay_mark_sent() {
  _share_paypay_record "${1:a}"
}

function _share_paypay_record() {
  _share_split_paypay_csv record --sent-file "$_share_paypay_sent" "$1"
}

function _share_split_paypay_csv() {
  (cd -- "$_share_monorepo" && "$PREFIX/bin/python3" -m packages.moneyforward.split_paypay_csv "$@")
}

# share_result <format> <text> [<heading>]
#
# Shows <text>, then asks what to do with it until you pick Done or press Esc:
# share it to an app, copy it, or add it to the inbox. <format> is markdown,
# which glow renders, or text, which shows as it is: glow would join the lines
# of a translation or of the text in an image. In the inbox, <heading>, such
# as the link of a summary, goes above <text>.
function share_result() {
  local format=$1 text=$2 entry=$2 choice
  local -a choices=('Share to an app' 'Copy' 'Add to the inbox' 'Done')
  [[ -n $3 ]] && entry=$3$'\n\n'$2
  if [[ $format == markdown ]]; then
    share_show_markdown "$text"
  else
    print -r -- "$text"
  fi
  while choice=$(gum choose --header='What next?' "${choices[@]}"); do
    case $choice in
      'Share to an app') print -r -- "$text" | share ;;
      Copy) print -rn -- "$text" | pbcopy && print -r -- 'Copied.' ;;
      'Add to the inbox') share_inbox_add "$entry" ;;
      Done) break ;;
    esac && choices=("${(@)choices:#${(b)choice}}")
  done
}

# share_pause
#
# Waits for a key. Termux closes the share session as soon as the script exits
# with status 0, so an action whose output you must read calls this last.
function share_pause() {
  print -rn -- 'Press any key to close.'
  read -sk1
}

function share_show_markdown() {
  if (($+commands[glow])); then
    print -r -- "$1" | glow -
  else
    print -r -- "$1"
  fi
}
