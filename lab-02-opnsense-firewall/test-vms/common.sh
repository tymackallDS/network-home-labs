# shared test helper, sourced by the lab scripts
OUT=/root/lab-results.txt
log() { echo "$*" | tee -a "$OUT" > /dev/console; }
check() { # id, description, expected (ALLOWED|BLOCKED), command...
  id="$1"; desc="$2"; exp="$3"; shift 3
  if "$@" >/dev/null 2>&1; then got=ALLOWED; else got=BLOCKED; fi
  if [ "$got" = "$exp" ]; then res=PASS; else res=FAIL; fi
  log "$(printf '%-4s %-46s expect %-8s got %-8s %s' "$id" "$desc" "$exp" "$got" "$res")"
}
