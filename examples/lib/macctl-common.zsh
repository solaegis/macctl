# Shared helpers for macctl example scripts.
# Source from a sibling script: source "${0:A:h}/lib/macctl-common.zsh"

emulate -L zsh
setopt err_return no_unset pipefail

# When sourced from examples/*.zsh, $0 is the caller script; when the common
# file is executed directly, fall back to this file's parent (examples/).
typeset -g _MACCTL_EXAMPLES_DIR
if [[ ${0:t} == macctl-common.zsh ]]; then
  _MACCTL_EXAMPLES_DIR="${0:A:h:h}"
else
  _MACCTL_EXAMPLES_DIR="${0:A:h}"
fi
typeset -g _MACCTL_REPO_ROOT="${_MACCTL_EXAMPLES_DIR:h}"
typeset -g MACCTL="${MACCTL:-}"
typeset -g _MACCTL_SKIPPED=0
typeset -g _MACCTL_FAILED=0

macctl_resolve() {
  if [[ -n ${MACCTL} ]]; then
    if [[ ! -x ${MACCTL} ]]; then
      print -u2 "ERROR: MACCTL='${MACCTL}' is not executable"
      return 1
    fi
    return 0
  fi
  # Prefer a checkout build so examples match the tree they live in.
  local candidate
  for candidate in \
    "${_MACCTL_REPO_ROOT}/.build/debug/macctl" \
    "${_MACCTL_REPO_ROOT}/.build/release/macctl" \
    "${_MACCTL_REPO_ROOT}/dist/macctl"
  do
    if [[ -x ${candidate} ]]; then
      MACCTL="${candidate}"
      return 0
    fi
  done
  if (( $+commands[macctl] )); then
    MACCTL="$(command -v macctl)"
    return 0
  fi
  print -u2 "ERROR: macctl not found. Install it, set MACCTL=/path/to/macctl, or run task build."
  return 1
}

require_cmd() {
  local cmd="$1"
  if (( ! $+commands[$cmd] )); then
    print -u2 "ERROR: required command '${cmd}' not found on PATH"
    return 1
  fi
}

section() {
  print
  print "==> $*"
}

# Run macctl; treat exit 3 (not-found) and 4 (permission) as skips.
# Usage: macctl_run [--json|--table|--value=PROJ] [--] GROUP RESOURCE VERB [ARGS...]
# Extra macctl flags after VERB are passed through. Default format is json when --json
# is omitted and no --format is already in the args; pass --raw to skip adding --format.
macctl_run() {
  local format_flag="--format=json"
  local -a args=()
  while (( $# )); do
    case "$1" in
      --json) format_flag="--format=json"; shift ;;
      --table) format_flag="--format=table"; shift ;;
      --value=*) format_flag="--format=value(${1#--value=})"; shift ;;
      --format=*) format_flag="$1"; shift ;;
      --raw) format_flag=""; shift ;;
      --) shift; args+=("$@"); break ;;
      *) args+=("$@"); break ;;
    esac
  done

  local -a cmd=("${MACCTL}" "${args[@]}")
  if [[ -n ${format_flag} ]]; then
    cmd+=("${format_flag}")
  fi

  local errfile
  errfile="$(mktemp -t macctl-example)"
  local rc=0
  "${cmd[@]}" 2>"${errfile}" || rc=$?

  if (( rc == 0 )); then
    rm -f "${errfile}"
    return 0
  fi

  local err
  err="$(tr '\n' ' ' < "${errfile}")"
  rm -f "${errfile}"

  if (( rc == 3 || rc == 4 )); then
    print -u2 "skip  ${args[*]}: ${err}"
    _MACCTL_SKIPPED=$(( _MACCTL_SKIPPED + 1 ))
    return 0
  fi

  print -u2 "FAIL  ${args[*]} (exit ${rc}): ${err}"
  _MACCTL_FAILED=$(( _MACCTL_FAILED + 1 ))
  return "${rc}"
}

# Like macctl_run but captures stdout into REPLY (and still prints skips/fails).
macctl_capture() {
  local format_flag="--format=json"
  local -a args=()
  while (( $# )); do
    case "$1" in
      --json) format_flag="--format=json"; shift ;;
      --table) format_flag="--format=table"; shift ;;
      --value=*) format_flag="--format=value(${1#--value=})"; shift ;;
      --format=*) format_flag="$1"; shift ;;
      --raw) format_flag=""; shift ;;
      --) shift; args+=("$@"); break ;;
      *) args+=("$@"); break ;;
    esac
  done

  local -a cmd=("${MACCTL}" "${args[@]}")
  if [[ -n ${format_flag} ]]; then
    cmd+=("${format_flag}")
  fi

  local errfile outfile
  errfile="$(mktemp -t macctl-example-err)"
  outfile="$(mktemp -t macctl-example-out)"
  local rc=0
  "${cmd[@]}" >"${outfile}" 2>"${errfile}" || rc=$?
  REPLY="$(<"${outfile}")"
  local err
  err="$(tr '\n' ' ' < "${errfile}")"
  rm -f "${errfile}" "${outfile}"

  if (( rc == 0 )); then
    return 0
  fi
  if (( rc == 3 || rc == 4 )); then
    print -u2 "skip  ${args[*]}: ${err}"
    _MACCTL_SKIPPED=$(( _MACCTL_SKIPPED + 1 ))
    REPLY=""
    return 0
  fi
  print -u2 "FAIL  ${args[*]} (exit ${rc}): ${err}"
  _MACCTL_FAILED=$(( _MACCTL_FAILED + 1 ))
  return "${rc}"
}

macctl_summary() {
  if (( _MACCTL_FAILED > 0 )); then
    print -u2 "${_MACCTL_FAILED} command(s) failed (${_MACCTL_SKIPPED} skipped)"
    return 1
  fi
  if (( _MACCTL_SKIPPED > 0 )); then
    print "${_MACCTL_SKIPPED} command(s) skipped (not-found or permission-denied)"
  fi
  print "done"
  return 0
}

macctl_resolve
