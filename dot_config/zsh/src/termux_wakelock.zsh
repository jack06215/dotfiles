# shellcheck shell=bash
#
# Takes and releases Termux's wake lock for caffeinate (termux_post_init.zsh)
# and the share jobs (termux_share.zsh). The wake lock is one switch for the
# whole Termux app, not a counter. So each holder records itself as a file in
# $_WAKELOCK_DIR, and only the last holder to release calls termux-wake-unlock.
#
# A file named with a pid holds the start time of that process, and counts
# while a process with that pid and start time runs. So a holder that was
# killed before its release stops counting, also after Android gives its pid
# to a new process. The file "boot", which ~/.termux/boot/start-backend-server
# writes, holds the boot id. It counts until the next reboot, so the lock taken
# at boot stays on. That script uses the same directory: change both together.
# $PREFIX/tmp is the right place, because Termux empties it when its service
# stops, which also releases the lock. The path does not use $TMPDIR, because
# a program can give its children another $TMPDIR, and the boot script, the
# share jobs and caffeinate must all find the same directory.
#
# A lock taken from the Termux notification has no file, so a release here
# releases that lock too.

typeset -g _WAKELOCK_DIR=${PREFIX:-/data/data/com.termux/files/usr}/tmp/wakelock

# _wakelock_start_time <pid>
#
# Prints the start time of process <pid>, in clock ticks after boot, from
# field 22 of /proc/<pid>/stat. The fields are counted after the last ")",
# because the command name in field 2 can hold spaces and parentheses.
# Returns 1 if no process has that pid.
function _wakelock_start_time() {
  local stat
  { stat=$(</proc/$1/stat) } 2>/dev/null || return 1
  local -a fields=(${=stat##*\) })
  print -r -- "$fields[20]"
}

# termux_wakelock_hold
#
# Takes the wake lock for the current process.
function termux_wakelock_hold() {
  # $$ is the parent shell's pid inside `caffeinate cmd &` and in the share
  # job's subshell. sysparams has the pid of the process that holds the lock,
  # which termux_wakelock_release then finds in the same process.
  zmodload -F zsh/system p:sysparams
  local pid=$sysparams[pid] start
  start=$(_wakelock_start_time "$pid")
  mkdir -p -- "$_WAKELOCK_DIR" && print -r -- "$start" >"$_WAKELOCK_DIR/$pid"
  termux-wake-lock
}

# termux_wakelock_release
#
# Removes the hold of the current process. Releases the wake lock when no
# other holder is left, and deletes the files of the holders that are gone.
function termux_wakelock_release() {
  zmodload -F zsh/system p:sysparams
  rm -f -- "$_WAKELOCK_DIR/$sysparams[pid]"

  local f start boot_id held_id
  for f in "$_WAKELOCK_DIR"/<->(N); do
    if start=$(_wakelock_start_time "${f:t}") && [[ -n $start ]] \
      && [[ $start == "$(<"$f")" ]]; then
      return 0
    fi
    rm -f -- "$f"
  done
  # An empty boot id must not match an empty "boot" file. If the id cannot be
  # read, the lock would otherwise never be released.
  { boot_id=$(</proc/sys/kernel/random/boot_id) } 2>/dev/null
  [[ -r $_WAKELOCK_DIR/boot ]] && held_id=$(<"$_WAKELOCK_DIR/boot")
  [[ -n $boot_id && $held_id == "$boot_id" ]] && return 0
  termux-wake-unlock
}
