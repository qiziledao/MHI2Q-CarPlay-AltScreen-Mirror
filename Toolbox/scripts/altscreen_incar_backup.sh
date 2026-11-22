# shellcheck shell=sh
# altscreen_incar_backup.sh
#
# V4.0 in-car redundant copy of the SD stock backup.
#
# The trusted stock backup (backup/original, firewall-original, universal-hook-
# original, ...) normally lives only on the Toolbox SD card. If that card is
# lost, reformatted or its backup folder is damaged, RESTORE ORIGINAL has no
# trusted source and refuses with "no backup". To make RESTORE survive a lost SD
# backup, INSTALL also mirrors the completed SD backup into a car-internal eMMC
# partition (/mnt/boardbook, a qnx6 partition that is present on MHI2Q), under
# /mnt/boardbook/altscreenbackup. RESTORE, when the SD copy is missing/damaged,
# rehydrates the SD backup from that in-car copy and then proceeds unchanged. On
# a successful RESTORE the in-car copy is removed so no residue is left on the
# OEM partition.
#
# This file is SOURCED by altscreen_install_transaction.sh and
# altscreen_restore_transaction.sh AFTER they define their own log() and resolve
# $INCAR_ROOT via their own p(). Every function here is best-effort unless noted
# and NEVER touches production (system/app) state; failures are logged and do not
# abort the caller. Under ALTSCREEN_CHAIN_TESTING=1 no real mount is attempted
# and $INCAR_ROOT already points under the fake device root.
#
# Names note: the Toolbox SD is FAT; QNX fs-dos stores the 8.3 directory name
# "original" upper-cased ("ORIGINAL") while longer names keep their case. The
# car partition is qnx6 (case-sensitive), so the in-car copy keeps whatever case
# the copy saw. Every lookup of the in-car tree below is therefore
# case-insensitive. The copy itself is verbatim and the controller reads the
# rehydrated SD copy case-insensitively, so only in-car reads need care.

INCAR_MOUNTPOINT=/mnt/boardbook

incar_log(){
  if command -v log >/dev/null 2>&1; then log "$@"; else echo "$@"; fi
}
incar_mkdirs(){
  for incar_md in "$@"; do
    [ -d "$incar_md" ] || mkdir -p "$incar_md" 2>/dev/null || return 1
  done
}
incar_sync(){ sync >/dev/null 2>&1 || true; }

# Lower-case with awk, never tr: the car's tr (/mnt/app/armle/usr/bin/tr)
# intermittently dies with SIGSEGV, which would turn a name into "" and make a
# good backup look missing.
incar_lc(){ printf '%s\n' "$1" | awk '{ printf "%s", tolower($0) }'; }

# Case-insensitive child lookup: echo the actual path of the entry under $1 whose
# basename equals $2 ignoring case, else return 1.
incar_child(){
  incar_cp=$1
  incar_cw=$(incar_lc "$2")
  [ -n "$incar_cw" ] || return 1
  for incar_ce in "$incar_cp"/*; do
    [ -e "$incar_ce" ] || continue
    incar_cb=${incar_ce##*/}
    [ "$(incar_lc "$incar_cb")" = "$incar_cw" ] && { printf '%s\n' "$incar_ce"; return 0; }
  done
  return 1
}

# A backup root is usable only if it carries the two stock sets RESTORE hard-
# requires: original/ (COMPLETE + manifest.txt) and firewall-original/ (COMPLETE).
# Works on the SD (FAT, case-insensitive) and the in-car copy (qnx6) alike.
incar_valid(){
  incar_v=$1
  [ -d "$incar_v" ] || return 1
  incar_vo=$(incar_child "$incar_v" original) && [ -d "$incar_vo" ] || return 1
  incar_child "$incar_vo" COMPLETE >/dev/null || return 1
  incar_child "$incar_vo" manifest.txt >/dev/null || return 1
  incar_vf=$(incar_child "$incar_v" firewall-original) && [ -d "$incar_vf" ] || return 1
  incar_child "$incar_vf" COMPLETE >/dev/null || return 1
  return 0
}

# Only the fsdos "<dir>/...: Filename too long" parent-entry reports are tolerated
# (the same quirk the transaction scripts handle); anything else is a real error.
incar_fsdos_only(){ [ -s "$1" ] && ! grep -Ev '/\.\.\.?\)?: Filename too long$' "$1" | grep -q .; }

# Copy a directory tree verbatim ($2 must already exist). Tolerates the fs-dos
# parent-entry quirk by falling back to a file-by-file copy. Returns non-zero on
# any real failure.
incar_copy_tree(){
  incar_cts=$1; incar_ctd=$2
  incar_cte="${incar_ctd%/*}/.incar_cp.err.$$"
  rm -f "$incar_cte" 2>/dev/null || true
  if cp -R "$incar_cts/." "$incar_ctd/" 2>"$incar_cte"; then
    rm -f "$incar_cte" 2>/dev/null || true
    return 0
  fi
  if ! incar_fsdos_only "$incar_cte"; then
    rm -f "$incar_cte" 2>/dev/null || true
    return 1
  fi
  rm -f "$incar_cte" 2>/dev/null || true
  incar_ctdl="${incar_ctd%/*}/.incar_dirs.$$"
  incar_ctfl="${incar_ctd%/*}/.incar_files.$$"
  ( cd "$incar_cts" && find . -type d -print ) > "$incar_ctdl" 2>/dev/null
  ( cd "$incar_cts" && find . -type f -print ) > "$incar_ctfl" 2>/dev/null
  incar_ctrc=0
  while IFS= read -r incar_ctd1; do
    [ "$incar_ctd1" = "." ] && continue
    incar_mkdirs "$incar_ctd/$incar_ctd1" || { incar_ctrc=1; break; }
  done < "$incar_ctdl"
  if [ "$incar_ctrc" = 0 ]; then
    while IFS= read -r incar_ctf1; do
      cp "$incar_cts/$incar_ctf1" "$incar_ctd/$incar_ctf1" || { incar_ctrc=1; break; }
    done < "$incar_ctfl"
  fi
  rm -f "$incar_ctdl" "$incar_ctfl" 2>/dev/null || true
  return "$incar_ctrc"
}

# Byte-exact tree compare by (relpath|cksum) manifest. Temp manifests are written
# beside $2 (always on a writable volume for our callers), never under /tmp.
incar_manifest(){
  (
    cd "$1" 2>/dev/null || exit 0
    find . -type f -print 2>/dev/null | sort | while IFS= read -r incar_mr; do
      [ -f "$incar_mr" ] || continue
      printf '%s|%s\n' "$incar_mr" "$(cksum < "$incar_mr")"
    done
  )
}
incar_same_tree(){
  incar_sma="${2%/*}/.incar_ma.$$"; incar_smb="${2%/*}/.incar_mb.$$"
  incar_manifest "$1" > "$incar_sma" 2>/dev/null
  incar_manifest "$2" > "$incar_smb" 2>/dev/null
  cmp -s "$incar_sma" "$incar_smb"; incar_smrc=$?
  rm -f "$incar_sma" "$incar_smb" 2>/dev/null || true
  return "$incar_smrc"
}

# Make the in-car partition writable for our folder. Echoes the mode: DIRECT
# (already writable, nothing to undo) or REMOUNTED (we flipped ro->rw; the caller
# must call incar_write_finish to flip it back). Returns 1 if not writable.
# The partition's original mount state is preserved: we only flip back to ro when
# we ourselves flipped it from ro.
incar_probe_write(){
  incar_pwd=$1
  incar_mkdirs "$incar_pwd" || return 1
  incar_pwf="$incar_pwd/.altscreen-incar-probe.$$"
  ( printf '%s\n' probe > "$incar_pwf" ) 2>/dev/null || return 1
  rm -f "$incar_pwf" 2>/dev/null || true
  return 0
}
incar_write_prepare(){
  incar_wpp=${1%/*}
  if incar_probe_write "$incar_wpp"; then printf '%s\n' DIRECT; return 0; fi
  [ "${ALTSCREEN_CHAIN_TESTING:-0}" = 1 ] && return 1
  mount -uw "$INCAR_MOUNTPOINT" 2>/dev/null || return 1
  if incar_probe_write "$incar_wpp"; then printf '%s\n' REMOUNTED; return 0; fi
  mount -ur "$INCAR_MOUNTPOINT" 2>/dev/null || true
  return 1
}
incar_write_finish(){
  [ "${ALTSCREEN_CHAIN_TESTING:-0}" = 1 ] && return 0
  [ "${1:-}" = REMOUNTED ] && mount -ur "$INCAR_MOUNTPOINT" 2>/dev/null
  return 0
}

# INSTALL: mirror the completed SD backup ($1) into the in-car copy ($2).
# Best-effort; never fatal. A missing/incomplete SD backup, a non-writable
# partition or a copy failure only mean the car keeps no redundant copy.
incar_mirror(){
  incar_msd=$1; incar_mroot=$2
  if ! incar_valid "$incar_msd"; then
    incar_log "INCAR_BACKUP=SKIP reason=sd_backup_incomplete path=$incar_mroot (non-fatal)"
    return 0
  fi
  incar_mmode=$(incar_write_prepare "$incar_mroot") || {
    incar_log "INCAR_BACKUP=SKIP reason=incar_not_writable path=$incar_mroot (non-fatal)"
    return 0
  }
  incar_mtmp="${incar_mroot}.new.$$"
  rm -rf "$incar_mtmp" 2>/dev/null || true
  if incar_mkdirs "$incar_mtmp" &&
     incar_copy_tree "$incar_msd" "$incar_mtmp" &&
     incar_same_tree "$incar_msd" "$incar_mtmp"; then
    rm -rf "$incar_mroot" 2>/dev/null || true
    if mv "$incar_mtmp" "$incar_mroot"; then
      incar_sync
      incar_log "INCAR_BACKUP=MIRRORED path=$incar_mroot mode=$incar_mmode"
    else
      rm -rf "$incar_mtmp" 2>/dev/null || true
      incar_log "INCAR_BACKUP=SKIP reason=publish_failed path=$incar_mroot (non-fatal)"
    fi
  else
    rm -rf "$incar_mtmp" 2>/dev/null || true
    incar_log "INCAR_BACKUP=SKIP reason=copy_or_verify_failed path=$incar_mroot (non-fatal)"
  fi
  incar_write_finish "$incar_mmode"
  return 0
}

# RESTORE: rebuild the SD backup ($2) from the in-car copy ($1) when the SD copy
# is missing/damaged. Writes only to the SD (already writable during RESTORE).
# Returns 0 only when the SD backup is valid afterwards.
incar_rehydrate(){
  incar_rroot=$1; incar_rsd=$2
  incar_valid "$incar_rroot" || return 1
  incar_rtmp="${incar_rsd}.incar.$$"
  rm -rf "$incar_rtmp" 2>/dev/null || true
  incar_mkdirs "$incar_rtmp" || { rm -rf "$incar_rtmp" 2>/dev/null || true; return 1; }
  if incar_copy_tree "$incar_rroot" "$incar_rtmp" &&
     incar_same_tree "$incar_rroot" "$incar_rtmp"; then
    rm -rf "$incar_rsd" 2>/dev/null || true
    if mv "$incar_rtmp" "$incar_rsd"; then
      incar_sync
      incar_valid "$incar_rsd" && return 0
    fi
  fi
  rm -rf "$incar_rtmp" 2>/dev/null || true
  return 1
}

# RESTORE success: remove the in-car copy so no residue is left on the OEM
# partition. Best-effort; never fatal.
incar_remove(){
  incar_xroot=$1
  [ -e "$incar_xroot" ] || { incar_log "INCAR_BACKUP_CLEANUP=ABSENT path=$incar_xroot"; return 0; }
  incar_xmode=$(incar_write_prepare "$incar_xroot") || {
    incar_log "INCAR_BACKUP_CLEANUP=SKIP reason=incar_not_writable path=$incar_xroot (non-fatal)"
    return 0
  }
  if rm -rf "$incar_xroot" 2>/dev/null && [ ! -e "$incar_xroot" ]; then
    incar_sync
    incar_log "INCAR_BACKUP_CLEANUP=REMOVED path=$incar_xroot"
  else
    incar_log "INCAR_BACKUP_CLEANUP=RETAINED reason=remove_failed path=$incar_xroot (non-fatal)"
  fi
  incar_write_finish "$incar_xmode"
  return 0
}
