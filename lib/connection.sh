# Sourced by bigbox-run and bigbox-status. bigbox_check succeeds if bigbox answers,
# and otherwise says which step failed and what to do about it.
bigbox_check() {
  local err jerr
  err=$(ssh -o ConnectTimeout=15 bigbox true 2>&1) && return 0
  if [[ $err == *"Could not resolve hostname bigbox"* ]]; then
    echo "This laptop isn't set up for bigbox yet. Run /bigbox:setup." >&2
  elif [[ $err == *"Host key verification failed"* || $err == *"IDENTIFICATION HAS CHANGED"* ]]; then
    echo "A server showed an unknown or changed key. Don't accept it; tell the admin." >&2
  elif ssh -G bigbox 2>/dev/null | grep -qi '^proxyjump bigbox-jump'; then
    if jerr=$(ssh -o ConnectTimeout=15 bigbox-jump true 2>&1); then
      if [[ $err == *"Permission denied"* ]]; then
        echo "bigbox refused this laptop's key. Run /bigbox:setup again." >&2
      else
        echo "bigbox is offline: the jump host answers, but bigbox behind it doesn't (its Wi-Fi or tunnel is down). Nothing to fix on your side; tell the admin if it lasts." >&2
      fi
    elif [[ $jerr == *"Permission denied"* ]]; then
      echo "The jump host refused this laptop's key. Run /bigbox:setup again." >&2
    else
      echo "The jump host can't be reached. Check this laptop's internet connection; if that works, tell the admin." >&2
    fi
  elif [[ $err == *"Permission denied"* ]]; then
    echo "bigbox refused this laptop's key. Run /bigbox:setup again." >&2
  else
    echo "bigbox can't be reached. Check this laptop's internet connection; if that works, tell the admin." >&2
  fi
  echo "  (ssh said: $(printf '%s\n' "$err" | tail -1))" >&2
  return 1
}
