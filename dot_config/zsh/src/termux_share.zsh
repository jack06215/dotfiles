#!/usr/bin/env zsh
# shellcheck shell=bash
#
# Helpers for ~/bin/termux-url-opener and ~/bin/termux-file-editor, the scripts
# that Termux runs when you share a link or a file to it. Only those scripts
# and ~/.local/bin/share source this file; init.zsh does not.

: "${SHARE_INBOX:=$HOME/storage/shared/Documents/inbox.md}"
typeset -g _share_state=$HOME/.cache/termux-share
# This file. _share_job runs each background command in a new zsh, which
# sources it again.
typeset -g _share_lib=${${(%):-%x}:A}
# The monorepo worktree that run_after_sync-tasker keeps on master. Helpers run
# its Python modules from there with Termux's python3, as the Tasker launchers
# do, so that a branch checked out in the main clone does not change them.
typeset -g _share_monorepo=$HOME/.local/share/tasker/monorepo
# The rows of PayPay CSVs that MoneyForward ME loaded. See
# share_paypay_to_moneyforward.
typeset -g _share_paypay_sent=${XDG_STATE_HOME:-$HOME/.local/state}/moneyforward/paypay-sent.txt

# shellcheck disable=SC1091
source "${ZDOTDIR:-$HOME/.config/zsh}/src/termux_wakelock.zsh"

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
# at once. An ongoing notification shows while the command runs, and its Stop
# button ends the command. A second notification with the same id replaces it
# with the result. On failure, a tap on the notification opens the log.
#
# <command> can write the path of each file that it makes to $SHARE_OUTPUT, one
# on each line, as share_yt_dlp does. If it makes one file, the result
# notification gets a Share button for that file.
function share_bg() {
  local title=$1 subject=$2
  shift 2
  local id="$(date +%Y%m%d-%H%M%S)-$RANDOM"
  local log="$_share_state/logs/$id.log"
  mkdir -p -- "$_share_state/logs" || return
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
  local nid="termux-share-$id" stopped="$_share_state/logs/$id.stopped"
  local pid rc
  local -x SHARE_OUTPUT="$_share_state/logs/$id.files"
  termux_wakelock_hold

  # setsid makes the command the leader of a new process group, so that Stop
  # can end it together with each process that it starts, such as the ffmpeg
  # that yt-dlp runs, but not this function, which posts the result. setsid
  # runs only programs, and <command> can be a function of this file, so a new
  # zsh sources the file and runs it. The marker file tells a stopped command
  # from a failed one, whatever its exit status.
  setsid zsh -c 'source "$1" && shift && "$@"' zsh "$_share_lib" "$@" \
    >"$log" 2>&1 &
  pid=$!
  termux-notification --id "$nid" --ongoing -t "$title" -c "$subject" \
    --button1 Stop --button1-action "touch ${(qq)stopped} && kill -TERM -$pid"
  wait "$pid"
  rc=$?

  if [[ -e $stopped ]]; then
    rm -f -- "$stopped"
    termux-notification-remove "$nid"
  elif ((rc == 0)); then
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

  termux_wakelock_release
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
# able to make Claude run commands or read other files. --tools does not
# remove MCP tools, so --strict-mcp-config loads no MCP server: the tools of
# a connector, such as Slack, could read data and give it to WebFetch.
function share_claude() {
  local -a opts=(--tools "$1" --strict-mcp-config)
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

# share_speech_text
#
# Reads Markdown or plain text on stdin and prints it as text for a voice to
# read: without the code blocks, the images, the addresses of the links, the
# bare links and the Markdown marks, which a voice reads out symbol by symbol.
# A table row becomes its cells with commas between them.
function share_speech_text() {
  awk '/^[[:space:]]*(```|~~~)/ { code = !code; next } !code' \
    | sed -E \
      -e 's/!\[[^]]*\]\([^)]*\)//g' \
      -e 's/\[([^]]*)\]\([^)]*\)/\1/g' \
      -e 's#<?https?://[^[:space:]>]*>?##g' \
      -e 's/<[^>]+>//g' \
      -e 's/^[[:space:]]*([#>]+|[-*+]|[0-9]+[.)])[[:space:]]+//' \
      -e 's/[*_`~]+//g' \
      -e 's/[[:space:]]*\|[[:space:]]*/, /g' \
      -e 's/[[:space:]]{2,}/ /g'
}

# share_speak
#
# Reads the text on stdin aloud with Android's text-to-speech, as a share_bg
# command, one line at a time. termux-tts-speak returns only when the voice
# has read all of its text, so one call for the whole text could not be
# stopped. Stop ends the reading after the line that the voice is reading.
#
# The voice plays on the media stream, so the media volume and headphones
# apply to it. A line with kana gets the Japanese voice, and a line with
# Hangul the Korean one. A line with only kanji gets the Japanese voice if the
# text has kana anywhere, and the Chinese one if not. Other lines get the
# default voice, from the language of the phone.
function share_speak() {
  setopt local_options extended_glob
  local text line sentence chunk cjk=zh
  local -a lines lang
  text=$(cat) || return
  for line in "${(@f)text}"; do
    line=${${line##[[:space:],]#}%%[[:space:],]#}
    # termux-tts-speak never returns for a line of only a space, and Termux:API
    # then reads nothing more until it is force-stopped. So a line must have a
    # letter or a digit.
    [[ $line == *[[:alnum:]]* ]] || continue
    if ((${#line} <= 3500)); then
      lines+=("${line}")
      continue
    fi
    # Android reads at most 4000 characters in one call. Each call also adds
    # about a second of silence, so a longer line becomes as few parts as can
    # be, each of whole sentences, and a longer sentence is cut anywhere.
    chunk=
    for sentence in "${(@f)$(sed -E 's/([.!?。！？]+)[[:space:]]*/\1\n/g' <<<"${line}")}"; do
      while ((${#sentence} > 3500)); do
        [[ -n $chunk ]] && lines+=("${chunk}")
        chunk=
        lines+=("${sentence[1,3500]}")
        sentence=${sentence[3501,-1]}
      done
      if ((${#chunk} + ${#sentence} >= 3500)); then
        lines+=("${chunk}")
        chunk=${sentence}
      else
        chunk+=${chunk:+ }${sentence}
      fi
    done
    lines+=("${chunk}")
  done
  # Drops the empty parts, and parts of a cut that have no letter or digit.
  lines=("${(@M)lines:#*[[:alnum:]]*}")
  if ((!$#lines)); then
    print -ru2 -- 'There is no text to read.'
    return 1
  fi
  [[ ${(j::)lines} == *[ぁ-ゖァ-ヺ]* ]] && cjk=ja

  for line in "${lines[@]}"; do
    case $line in
      *[가-힣]*) lang=(-l ko) ;;
      *[ぁ-ゖァ-ヺ一-鿿]*) lang=(-l "${cjk}") ;;
      *) lang=() ;;
    esac
    # A call that takes far longer than the line can take to read means that
    # Termux:API stopped answering, so the job fails and does not wait forever.
    timeout $((60 + ${#line} / 3)) termux-tts-speak -s MUSIC "${lang[@]}" <<<"${line}" || {
      print -ru2 -- "The voice did not finish (exit status $?). If no voice works now, force-stop Termux:API in Android's settings."
      return 1
    }
  done
}

# share_speak_file <file>
#
# Reads the text in <file> aloud, as a share_bg command, and deletes <file>
# when the voice has read all of it.
function share_speak_file() {
  share_speech_text <"$1" | share_speak && rm -- "$1"
}

# share_speak_page <url>
#
# Reads the page at <url> aloud, as a share_bg command. Lightpanda keeps only
# the main text of the page, as the reader mode of a browser does, and leaves
# out the images.
function share_speak_page() {
  local md
  md=$(lightpanda fetch --dump markdown --strip-mode clutter --strip-mode ui \
    --fail-on-http-error --log-level error "$1") \
    || { print -ru2 -- "Lightpanda could not load the page (exit status $?)."; return 1; }
  share_speech_text <<<"${md}" | share_speak
}

# share_ask_claude <file>
#
# Starts a chat with Claude about <file>: a text file, a PDF or an image. As
# in share_image_text, Claude gets only Read, in a folder that holds only a
# copy of <file>, with a name that it cannot take as an instruction. As in
# share_claude, --strict-mcp-config keeps the connectors' tools out, which
# --tools does not remove: text in <file> must not be able to make Claude read
# or send their data. An image becomes a JPEG, which Claude reads. The folder
# stays after the chat, so that `claude --resume` there lists these chats, but
# the copy does not.
function share_ask_claude() {
  setopt local_options extended_glob
  local dir=$_share_state/claude-file name ext
  mkdir -p -- "${dir}" && rm -f -- "${dir}"/*(ND) || return
  case $(file -b --mime-type -- "$1") in
    image/*)
      name=image.jpg
      magick "$1"'[0]' -auto-orient -resize '2000x2000>' -quality 92 "${dir}/${name}" \
        || return
      ;;
    application/pdf) name=document.pdf ;;
    *)
      ext=${1:e}
      [[ $ext == [[:alnum:]]## ]] || ext=txt
      name=text.${ext}
      ;;
  esac
  [[ -e ${dir}/${name} ]] || cp -- "$1" "${dir}/${name}" || return
  (
    cd -- "${dir}" \
      && claude "Read the file ${name}, which I shared from another app. Tell me in a few lines what it says or shows. Then answer my questions about it." \
        --tools Read --strict-mcp-config
  )
  local rc=$?
  rm -f -- "${dir}/${name}"
  return "${rc}"
}

# share_keep_smaller <original> <new> <dest>
#
# Moves <new> to <dest>, adds it to Android's media index and prints both
# sizes, if <new> is smaller than <original>. If not, deletes <new> and
# returns 1: a file that its maker already compressed well can come out
# larger.
function share_keep_smaller() {
  local -a sizes human
  sizes=($(stat -c %s -- "$1" "$2")) || return
  human=($(numfmt --to=iec "${sizes[@]}"))
  if ((sizes[2] >= sizes[1])); then
    rm -f -- "$2"
    print -ru2 -- "It came out at ${human[2]}, no smaller than the ${human[1]} of the original, so it was not saved."
    return 1
  fi
  mv -- "$2" "$3" || return
  termux-media-scan "$3" >/dev/null
  print -r -- "Saved $3 (${human[1]} -> ${human[2]})"
}

# share_shrink_pdf <pdf> <dest>
#
# Saves a smaller copy of <pdf> at <dest>. Ghostscript's /ebook setting
# lowers the images to 150 dpi, which stays sharp on a phone screen.
function share_shrink_pdf() {
  local tmp
  tmp=$(mktemp) || return
  print -ru2 -- 'Ghostscript is shrinking the PDF...'
  gs -q -dSAFER -dBATCH -dNOPAUSE -sDEVICE=pdfwrite -dPDFSETTINGS=/ebook \
    -sOutputFile="${tmp}" "$1" \
    || { rm -f -- "${tmp}"; return 1; }
  share_keep_smaller "$1" "${tmp}" "$2"
}

# share_shrink_video <video> <dest>
#
# Saves a smaller copy of <video> at <dest>, as a share_bg command, and
# deletes <video> after that. The copy is an H.264 MP4, which chat apps play,
# with the long side at most 1280 pixels (720p), at most 30 frames a second.
# An HDR video can look pale, because nothing maps its colors to SDR.
#
# ffmpeg writes to a temporary file, so that a stopped job leaves no half
# video in Downloads. Termux empties $TMPDIR when it exits.
function share_shrink_video() {
  local tmp
  tmp=$(mktemp) || return
  ffmpeg -nostdin -hide_banner -loglevel error -i "$1" \
    -vf "scale='if(gte(iw,ih),trunc(min(1280,iw)/2)*2,-2)':'if(gte(iw,ih),-2,trunc(min(1280,ih)/2)*2)'" \
    -fpsmax 30 -c:v libx264 -preset veryfast -crf 28 -pix_fmt yuv420p \
    -c:a aac -b:a 96k -movflags +faststart -f mp4 -y "${tmp}" \
    || { rm -f -- "${tmp}"; return 1; }
  share_keep_smaller "$1" "${tmp}" "$2" || return
  print -r -- "$2" >>"${SHARE_OUTPUT}"
  rm -- "$1"
}

# share_urls <file>
#
# Prints each web link in <file> once, in the order in which they first
# appear. A link ends at a character that a link cannot have, such as a
# space, a quote or a Japanese letter. Punctuation at the end is left out,
# and so is a closing parenthesis without an opening one in the link, so that
# "(https://a.example/x)" gives https://a.example/x, but a Wikipedia link
# keeps the parentheses of its title.
function share_urls() {
  local url
  local -a urls
  local -A seen
  urls=(${(f)"$(LC_ALL=C grep -oE "https?://[A-Za-z0-9._~:/?#@!\$&'()*+,;=%-]+" -- "$1")"})
  for url in "${urls[@]}"; do
    while true; do
      case $url in
        *[.,\;:!?\'*]) url=${url%?} ;;
        *\))
          ((${#${url//[^\(]/}} < ${#${url//[^\)]/}})) || break
          url=${url%?}
          ;;
        *) break ;;
      esac
    done
    [[ $url == *://?* ]] && ((!${+seen[$url]})) || continue
    seen[$url]=1
    print -r -- "${url}"
  done
}

# share_clean_url <url>
#
# Prints <url> without the query parameters that only track who shared the
# link or where it was clicked. Some sites use a short name such as t or s for
# tracking, and others for content, such as the start time t of a YouTube
# video, so those names are removed only for the sites that use them to
# track. An Amazon product link becomes its short form, /dp/<ASIN>.
function share_clean_url() {
  setopt local_options extended_glob
  local url=$1 frag= query= base host param
  local -a keep
  if [[ $url == *\#* ]]; then
    frag=\#${url#*\#}
    url=${url%%\#*}
  fi
  base=${url%%\?*}
  [[ $url == *\?* ]] && query=${url#*\?}
  host=${(L)${${${base#*://}%%/*}##*@}%%:*}
  if [[ $host == (*.|)amazon.* ]] \
    && [[ $base == (#b)*/(dp|gp/product|gp/aw/d)/([A-Z0-9](#c10))(/*|) ]]; then
    print -r -- "https://${host}/dp/${match[2]}"
    return
  fi
  for param in "${(@s:&:)query}"; do
    case ${param%%=*} in
      ('') continue ;;
      (utm_*|fbclid|gclid|dclid|gbraid|wbraid|msclkid|yclid|twclid) continue ;;
      (mc_cid|mc_eid|_hsenc|_hsmi|igsh|igshid|mibextid|ref_src|ref_url) continue ;;
    esac
    case $host in
      ((*.|)youtube.com|youtu.be)
        [[ ${param%%=*} == (si|feature|pp) ]] && continue ;;
      ((*.|)spotify.com) [[ ${param%%=*} == (si|context|nd|dlsi) ]] && continue ;;
      ((*.|)(x|twitter).com) [[ ${param%%=*} == (s|t) ]] && continue ;;
      ((*.|)reddit.com) [[ ${param%%=*} == (share_id|rdt|context) ]] && continue ;;
      ((*.|)instagram.com) [[ ${param%%=*} == img_index ]] || continue ;;
      ((*.|)tiktok.com) continue ;;
    esac
    keep+=("${param}")
  done
  print -r -- "${base}${keep:+?${(j:&:)keep}}${frag}"
}

# share_is_short_url <url>
#
# Returns 0 if <url> is on a link shortener, which only redirects to the real
# link. Reddit's app shares a post as a short link of this form too:
# reddit.com/r/<subreddit>/s/<id>.
function share_is_short_url() {
  local rest=${1#*://}
  local host=${(L)${rest%%[/?#]*}}
  case $host in
    (t.co|bit.ly|amzn.to|amzn.asia|a.co|tinyurl.com|ow.ly|buff.ly|lnkd.in) ;;
    (vm.tiktok.com|vt.tiktok.com|search.app|share.google|spoti.fi|apple.co) ;;
    (pin.it|is.gd|x.gd|b23.tv) ;;
    ((www.|)reddit.com) [[ ${rest#*/} == r/*/s/* ]] || return 1 ;;
    (*) return 1 ;;
  esac
}

# share_resolve_url <url>
#
# Prints the link that <url> redirects to, after the last redirect.
function share_resolve_url() {
  curl -sS -L --max-redirs 10 --max-time 20 -o /dev/null -w '%{url_effective}' \
    -- "$1"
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
