#!/bin/sh
# Offline Pluto RTMP command/budget renderer. Never opens media, USB or RF.
set -eu

usage() {
  cat <<'EOF'
Usage: pluto-plan.sh --config FILE --firmware legacy|extended
       (--capacity-tool EXECUTABLE | --ts-capacity-bps BPS)
       --audio-bitrate-bps BPS

The capacity tool must be a dvb2iq-compatible offline bitrate estimator. It
receives the selected FEC, pilot and frame flags. A supplied capacity is an
already-adjusted TS capacity, not an FFmpeg FLV bitrate or an RF symbol rate.
This prints a plan only; it never starts a transmitter.
EOF
}
fail() { printf 'pluto-plan: %s\n' "$*" >&2; exit 2; }
is_uint() { case $1 in ''|*[!0-9]*|0[0-9]*) return 1;; *) return 0;; esac; }

config=
firmware=
capacity_tool=
capacity_bps=
audio_bps=
while [ "$#" -gt 0 ]; do
  case $1 in
    --config|--firmware|--capacity-tool|--ts-capacity-bps|--audio-bitrate-bps)
      [ "$#" -ge 2 ] || fail "missing value for $1"
      case $1 in
        --config) config=$2;;
        --firmware) firmware=$2;;
        --capacity-tool) capacity_tool=$2;;
        --ts-capacity-bps) capacity_bps=$2;;
        --audio-bitrate-bps) audio_bps=$2;;
      esac
      shift 2;;
    --help|-h) usage; exit 0;;
    *) fail "unknown option: $1";;
  esac
done
[ -r "$config" ] || fail 'readable config required'
case $firmware in legacy|extended) ;; *) fail 'select legacy or extended firmware format';; esac
[ -n "$capacity_tool" ] && [ -n "$capacity_bps" ] && fail 'select one capacity source'
[ -n "$capacity_tool" ] || [ -n "$capacity_bps" ] || fail 'TS capacity source required'
is_uint "$audio_bps" || fail 'audio bitrate must be a non-negative integer'
[ "$audio_bps" -le 1000000 ] || fail 'audio bitrate is out of range'

cfg() {
  # Match ucode's config loader: a later duplicate key wins.
  awk -v key="$1" 'index($0, key "=") == 1 { sub(/\r$/, ""); value = substr($0, length(key) + 2); seen = 1 }
    END { if (seen) print value }' "$config"
}
[ "$(cfg modeoutput)" = PLUTO ] || fail 'config output must be PLUTO'
host=$(cfg plutoip)
case $host in ''|.*|*..*|*[!A-Za-z0-9.-]*|-*|*.) fail 'invalid Pluto host';; esac
freq=$(cfg freqoutput)
printf '%s\n' "$freq" | LC_ALL=C grep -Eq '^[0-9]{1,4}(\.[0-9]{1,3})?$' || fail 'invalid frequency'
awk -v n="$freq" 'BEGIN { exit !(n >= 325 && n <= 3800) }' || fail 'frequency outside Pluto range'
symbol=$(cfg symbolrate)
is_uint "$symbol" || fail 'invalid symbol rate'
[ "$symbol" -ge 100 ] && [ "$symbol" -le 5000 ] || fail 'symbol rate outside Pluto range'
call=$(cfg call)
printf '%s\n' "$call" | LC_ALL=C grep -Eq '^[A-Z0-9/]{3,20}$' || fail 'invalid callsign'
printf '%s\n' "$call" | grep -Eq '[0-9]' || fail 'callsign needs a digit'
attenuation=$(cfg plutopwr)
is_uint "$attenuation" || fail 'invalid legacy Pluto attenuation'
[ "$attenuation" -le 71 ] || fail 'Pluto attenuation outside 0-71'
gain=$((0 - attenuation))

case $(cfg modulation) in
  DVB-S) mod=DVBS; s2=0;;
  S2QPSK) mod=DVBS2; s2=1;;
  *) fail 'only DVB-S or DVB-S2 QPSK is supported';;
esac
fec=$(cfg fec)
if [ "$s2" -eq 1 ]; then
  case $fec in 14|13|12|35|23|34|56|89|91) ;; *) fail 'unsupported DVB-S2 FEC';; esac
else
  case $fec in 12|23|34|56|78) ;; *) fail 'unsupported DVB-S FEC';; esac
fi
case $fec in
  14) ratio=1/4;; 13) ratio=1/3;; 12) ratio=1/2;;
  35) ratio=3/5;; 23) ratio=2/3;; 34) ratio=3/4;;
  56) ratio=5/6;; 78) ratio=7/8;; 89) ratio=8/9;;
  91) ratio=9/10;;
esac
pfec=$fec
[ "$fec" = 91 ] && pfec=910
pilots=$(cfg pilots); pilots=${pilots:-off}
frames=$(cfg frames); frames=${frames:-long}
case $pilots in on|off) ;; *) fail 'pilots must be on or off';; esac
case $frames in short|long) ;; *) fail 'frames must be short or long';; esac
if [ "$s2" -eq 0 ] && { [ "$pilots" != off ] || [ "$frames" != long ]; }; then
  fail 'DVB-S cannot use DVB-S2 pilots or short frames'
fi
if [ "$firmware" = legacy ] && { [ "$pilots" != off ] || [ "$frames" != long ]; }; then
  fail 'legacy Pluto URL cannot carry pilot or frame selection'
fi

if [ -n "$capacity_tool" ]; then
  [ -x "$capacity_tool" ] || fail 'capacity tool must be executable'
  set -- -s "$symbol" -f "$ratio" -d -r 1 -m "$mod" -c QPSK
  [ "$pilots" = off ] || set -- "$@" -p
  [ "$frames" = long ] || set -- "$@" -v
  capacity_bps=$("$capacity_tool" "$@") || fail 'capacity estimator failed'
  capacity_source=estimator
else
  capacity_source=supplied
fi
is_uint "$capacity_bps" || fail 'TS capacity must be one integer'
[ "$capacity_bps" -ge 100000 ] && [ "$capacity_bps" -le 100000000 ] || fail 'TS capacity out of range'

case $(cfg encoding) in
  H264) codec=h264; fraction=725
    if [ "$audio_bps" -gt 0 ]; then
      fixed_deduction=24000
      audio_allowance=$((audio_bps * 15 / 10))
    else fixed_deduction=12000; audio_allowance=0; fi
    video_bps=$(((capacity_bps - fixed_deduction - audio_allowance) * fraction / 1000));;
  MPEG|MPEG-2) codec=mpeg2; fraction=750
    if [ "$audio_bps" -gt 0 ]; then fixed_deduction=74000
    else fixed_deduction=10000; fi
    audio_allowance=0
    video_bps=$((capacity_bps * fraction / 1000 - fixed_deduction));;
  *) fail 'only H.264 or MPEG-2 budget models are available';;
esac
[ "$video_bps" -ge 100000 ] || fail 'TS capacity leaves insufficient video budget'
[ $((video_bps + audio_bps)) -lt "$capacity_bps" ] || fail 'video and audio exceed TS capacity'

case $call in */*) call_suffix="//,$call,";; *) call_suffix="/,$call,";; esac
url="rtmp://$host:7272/,$freq,$mod,QPSK,$symbol,$pfec,$gain,nocalib,800,32,"
if [ "$firmware" = extended ]; then url="$url$pilots,$frames,"; fi
url="$url$call_suffix"
printf 'firmware=%s\nmodulation=%s\nfec=%s\npilots=%s\nframes=%s\n' \
  "$firmware" "$mod" "$ratio" "$pilots" "$frames"
printf 'capacity_source=%s\ncodec=%s\nts_capacity_bps=%s\naudio_bitrate_bps=%s\naudio_allowance_bps=%s\n' \
  "$capacity_source" "$codec" "$capacity_bps" "$audio_bps" "$audio_allowance"
printf 'fixed_deduction_bps=%s\nvideo_fraction_permille=%s\nvideo_bitrate_bps=%s\n' \
  "$fixed_deduction" "$fraction" "$video_bps"
printf 'signed_gain_db=%s\nrtmp_url=%s\n' "$gain" "$url"
