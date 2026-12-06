#!/data/data/com.termux/files/usr/bin/bash
# Claude Code hook, Termux only. It posts an Android notification when Claude
# Code waits for you, and removes it when you come back. On the other machines
# the terminal bell (preferredNotifChannel and agent-hatch) is enough, because
# the terminal is on screen. On the phone, Termux is often in the background,
# where a bell does nothing.
#
#   post   on Notification (permission prompt, elicitation), on PreToolUse
#          for AskUserQuestion, and on Stop
#   clear  on UserPromptSubmit and SessionEnd
#
# Each session has one notification id, so a new post replaces the previous
# one instead of adding another.
#
# A termux-api call is slow, because it goes through the Termux:API app. So
# the call runs in the background with all its streams detached: the hook
# returns at once, and Claude Code does not wait for it. termux-docker has no
# Android system and no Termux:API app, and there the call would never return;
# the /system/bin/app_process check skips it.

input="$(cat)"
[ -e /system/bin/app_process ] || exit 0
command -v termux-notification >/dev/null 2>&1 || exit 0

session="$(jq -r '.session_id // empty' <<<"$input")"
id="claude-code-${session:-unknown}"

case "${1-}" in
  post)
    case "$(jq -r '.hook_event_name // empty' <<<"$input")" in
      Stop) message="Finished. Waiting for your next prompt." ;;
      PreToolUse) message="Has a question for you." ;;
      *) message="$(jq -r '.message // "Needs your attention."' <<<"$input")" ;;
    esac
    cwd="$(jq -r '.cwd // empty' <<<"$input")"
    termux-notification --id "$id" --group claude-code \
      -t "Claude Code${cwd:+ · ${cwd##*/}}" -c "$message" \
      </dev/null >/dev/null 2>&1 &
    ;;
  clear)
    termux-notification-remove "$id" </dev/null >/dev/null 2>&1 &
    ;;
esac
