#!/bin/zsh
# railside-interval: 300
# Website uptime: is each site answering, how fast, and how many days its HTTPS certificate
# has left. Your portfolio, your shop, your client's site.

# ---- Settings ------------------------------------------------------------------------------
URLS=("https://example.com")   # e.g. URLS=("https://myportfolio.com" "https://shop.example.com")
SLOW_SECONDS=3                 # slower than this → orange
CERT_WARN_DAYS=14              # certificate expiring sooner → orange

# ---- Railside plumbing (same in every example) -------------------------------------------
ID=${0:A:h:t}                                    # plugin id = this folder's name
railside_cli() {                                 # the CLI of the running app, so versions match
  [[ -n ${RAILSIDE:-} ]] && { print -r -- $RAILSIDE; return }
  local app=$(ps -axo comm= | grep -m1 '/Contents/MacOS/Railside$')
  [[ -n $app ]] && { print -r -- ${app:h:h}/Helpers/railside; return }
  command -v railside || print -r -- /Applications/Railside.app/Contents/Helpers/railside
}
RS=$(railside_cli)
report() { "$RS" status "$ID" --quiet "$@" }
# -----------------------------------------------------------------------------------------

cert_days() { # days until the HTTPS certificate of host $1 expires
  local end=$(print | openssl s_client -servername $1 -connect $1:443 2>/dev/null | openssl x509 -noout -enddate 2>/dev/null)
  end=${end#notAfter=}
  [[ -z $end ]] && return
  local epoch=$(date -j -f "%b %e %T %Y %Z" "$end" +%s 2>/dev/null)
  [[ -n $epoch ]] && print $(( (epoch - $(date +%s)) / 86400 ))
}

state=ok down=0 args=()
for url in $URLS; do
  host=${${url#*://}%%/*}
  result=$(curl -o /dev/null -s -L --max-time 15 -w "%{http_code} %{time_total}" "$url")
  code=${result%% *} seconds=${result##* }
  if [[ $code != 2* && $code != 3* ]]; then
    (( down++ )); state=error
    args+=(--item "$host=down (${code/000/no answer})")
    args+=(--error "$host is down: ${code/000/no answer}" --fix "Open $url, then check your hosting status page")
    continue
  fi
  line="$code · $(printf '%.2f' $seconds) s"
  if (( seconds > SLOW_SECONDS )); then
    [[ $state == ok ]] && state=warning
    args+=(--warning "$host is slow: $(printf '%.1f' $seconds) s")
  fi
  if [[ $url == https://* ]]; then
    days=$(cert_days $host)
    if [[ -n $days ]]; then
      line+=" · cert $days d"
      if (( days < CERT_WARN_DAYS )); then
        [[ $state == ok ]] && state=warning
        args+=(--warning "$host certificate expires in $days days" --fix "Renew the HTTPS certificate (or check auto-renewal)")
      fi
    fi
  fi
  args+=(--item "$host=$line")
done

if (( down )); then summary="$down of ${#URLS} down"; else summary="All ${#URLS} up"; fi
report --state $state --summary "$summary" $args
