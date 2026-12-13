#!/usr/bin/env bash
# H.264/MPEG-TS encoder for systems without the legacy OpenMAX avc2ts encoder.
# This script does not configure the capture device or the RF modulator.
set -euo pipefail

usage() {
  cat <<'EOF'
Usage: h264_ts_ffmpeg.sh --source /dev/videoN|testsrc --output PATH|udp://HOST:PORT
       --video-bitrate BPS --muxrate BPS [options]

Options:
  --standard ntsc|pal      NTSC SD is 30000/1001 fps, NTSC HD is 30;
                           PAL is 25 fps (default: ntsc)
  --size WIDTHxHEIGHT      Output size (default: 720x480 for NTSC, 720x576 for PAL)
  --audio-device ALSA      Optional ALSA capture device, e.g. plughw:1,0
                           Use testtone with testsrc for an offline audio test
  --audio-bitrate BPS      AAC bitrate (default: 48000)
  --audio-channels 1|2     Capture channels (default: 2)
  --audio-rate HZ          Capture sample rate (default: 48000)
  --pmt-pid PID            PMT PID (default: 255); video/audio use PID+1/+2
  --service-id ID          MPEG-TS service ID (default: 1)
  --service-name NAME      DVB service name (default: Portsdown)
  --gop FRAMES             Maximum GOP length (default: 60)
  --video-encoder MODE      software (libx264, default), hardware (Pi V4L2 M2M),
                           or auto (probe hardware, otherwise use libx264)
  --input-format FORMAT     V4L2 camera format, e.g. mjpeg (default: driver choice)
  --capture-size WIDTHxHEIGHT  V4L2 capture size (default: driver choice)
  --capture-rate FPS        V4L2 capture frame rate (default: driver choice)
  --input-sar N/D           Source sample aspect ratio (default: as signaled)
  --display-aspect 4:3|16:9 Display aspect for 720-wide SD output (default: 4:3)
  --audio-processing broadcast|off  Microphone high-pass/compressor/limiter (default: broadcast)
  --test-source-size WIDTHxHEIGHT  Test-pattern input size (default: output size)
  --deinterlace            Deinterlace analog capture before encoding
  --duration SECONDS       Stop after this duration (useful for offline tests)
EOF
}

fail() { printf 'h264_ts_ffmpeg: %s\n' "$*" >&2; exit 2; }
need_value() { (($# >= 2)) || fail "missing value for $1"; }
is_uint() { [[ "$1" =~ ^[0-9]+$ ]]; }

source_device=
output=
standard=ntsc
size=
video_bitrate=
muxrate=
audio_device=
audio_bitrate=48000
audio_channels=2
audio_rate=48000
pmt_pid=255
service_id=1
service_name=Portsdown
service_provider=Portsdown
gop=60
video_encoder=software
input_format=
capture_size=
capture_rate=
duration=
deinterlace=false
input_sar=
display_aspect=4:3
audio_processing=broadcast
test_source_size=

while (($#)); do
  case "$1" in
    --source|--output|--standard|--size|--video-bitrate|--muxrate|--audio-device|--audio-bitrate|--audio-channels|--audio-rate|--pmt-pid|--service-id|--service-name|--service-provider|--gop|--video-encoder|--input-format|--capture-size|--capture-rate|--input-sar|--display-aspect|--audio-processing|--test-source-size|--duration)
      need_value "$@"
      case "$1" in
        --source) source_device=$2;;
        --output) output=$2;;
        --standard) standard=$2;;
        --size) size=$2;;
        --video-bitrate) video_bitrate=$2;;
        --muxrate) muxrate=$2;;
        --audio-device) audio_device=$2;;
        --audio-bitrate) audio_bitrate=$2;;
        --audio-channels) audio_channels=$2;;
        --audio-rate) audio_rate=$2;;
        --pmt-pid) pmt_pid=$2;;
        --service-id) service_id=$2;;
        --service-name) service_name=$2;;
        --service-provider) service_provider=$2;;
        --gop) gop=$2;;
        --video-encoder) video_encoder=$2;;
        --input-format) input_format=$2;;
        --capture-size) capture_size=$2;;
        --capture-rate) capture_rate=$2;;
        --input-sar) input_sar=$2;;
        --display-aspect) display_aspect=$2;;
        --audio-processing) audio_processing=$2;;
        --test-source-size) test_source_size=$2;;
        --duration) duration=$2;;
      esac
      shift 2;;
    --deinterlace) deinterlace=true; shift;;
    --help|-h) usage; exit 0;;
    *) fail "unknown option: $1";;
  esac
done

[[ -n "$source_device" && -n "$output" ]] || fail 'source and output are required'
case "$standard" in
  ntsc) frame_rate=30000/1001; size=${size:-720x480};;
  pal) frame_rate=25; size=${size:-720x576};;
  *) fail "unsupported standard: $standard";;
esac
[[ "$size" =~ ^[0-9]+x[0-9]+$ ]] || fail 'size must be WIDTHxHEIGHT'
if [[ "$standard" == ntsc && ( "$size" == 1280x720 || "$size" == 1920x1080 ) ]]; then
  frame_rate=30
fi
if [[ -n "$test_source_size" ]]; then
  [[ "$source_device" == testsrc && "$test_source_size" =~ ^[0-9]+x[0-9]+$ ]] || fail 'test source size requires testsrc and WIDTHxHEIGHT'
fi
if [[ -n "$input_sar" ]]; then
  [[ "$input_sar" =~ ^[1-9][0-9]*/[1-9][0-9]*$ ]] || fail 'input SAR must be a positive N/D ratio'
fi
case "$display_aspect" in 4:3|16:9) ;; *) fail 'display aspect must be 4:3 or 16:9';; esac
case "$audio_processing" in broadcast|off) ;; *) fail 'audio processing must be broadcast or off';; esac
if [[ -n "$capture_size" ]]; then
  [[ "$capture_size" =~ ^[0-9]+x[0-9]+$ ]] || fail 'capture size must be WIDTHxHEIGHT'
fi
if [[ -n "$capture_rate" ]]; then
  [[ "$capture_rate" =~ ^[0-9]+([.][0-9]+)?$ ]] || fail 'capture rate must be a positive FPS value'
fi
if [[ "$source_device" == testsrc && ( -n "$input_format" || -n "$capture_size" || -n "$capture_rate" ) ]]; then
  fail 'V4L2 input options cannot be used with testsrc'
fi
for number in "$video_bitrate" "$muxrate" "$audio_bitrate" "$audio_channels" "$audio_rate" "$pmt_pid" "$service_id" "$gop"; do
  is_uint "$number" || fail 'bitrate, PID, channel, rate, service ID and GOP values must be integers'
done
((video_bitrate > 0 && muxrate > video_bitrate + 16000 && gop > 0)) || fail 'invalid video bitrate, muxrate or GOP'
((pmt_pid >= 32 && pmt_pid <= 8189 && service_id >= 1 && service_id <= 65535)) || fail 'PMT PID or service ID out of range'
((audio_channels == 1 || audio_channels == 2)) || fail 'audio channels must be 1 or 2'
if [[ -n "$duration" ]]; then
  [[ "$duration" =~ ^[0-9]+([.][0-9]+)?$ ]] || fail 'duration must be a positive number'
fi
if [[ -n "$audio_device" ]]; then
  ((muxrate > video_bitrate + audio_bitrate + 16000)) || fail 'muxrate has insufficient room for video and AAC audio'
fi

command -v ffmpeg >/dev/null || fail 'ffmpeg is required'

# FFmpeg listing h264_v4l2m2m only proves the wrapper was compiled; it does not
# prove the Pi exposes an H.264 encoder. Encode one real frame before selecting it.
hardware_available() {
  command -v timeout >/dev/null 2>&1 || return 1
  timeout 10s ffmpeg -hide_banner -loglevel error -nostdin \
    -f lavfi -i "color=size=$size:rate=$frame_rate" -frames:v 1 \
    -vf format=yuv420p -c:v h264_v4l2m2m -profile:v 66 -bf 0 \
    -g "$gop" -b:v "$video_bitrate" -maxrate:v "$video_bitrate" \
    -bufsize:v "$video_bitrate" \
    -f h264 -y /dev/null >/dev/null 2>&1
}
case "$video_encoder" in
  software) ffmpeg_video_encoder=libx264;;
  hardware)
    hardware_available || fail 'Pi V4L2 M2M H.264 encoder is unavailable or cannot encode at this size/rate'
    ffmpeg_video_encoder=h264_v4l2m2m;;
  auto)
    if hardware_available; then
      ffmpeg_video_encoder=h264_v4l2m2m
    else
      ffmpeg_video_encoder=libx264
      printf 'h264_ts_ffmpeg: hardware H.264 unavailable; using libx264\n' >&2
    fi;;
  *) fail "unknown video encoder mode: $video_encoder";;
esac
printf 'h264_ts_ffmpeg: using %s\n' "$ffmpeg_video_encoder" >&2

ffmpeg_args=(-hide_banner -loglevel warning -nostdin)
if [[ "$source_device" == testsrc ]]; then
  ffmpeg_args+=(-f lavfi -i "testsrc2=size=${test_source_size:-$size}:rate=$frame_rate")
else
  ffmpeg_args+=(-thread_queue_size 2048 -f v4l2)
  if [[ -n "$input_format" ]]; then ffmpeg_args+=(-input_format "$input_format"); fi
  if [[ -n "$capture_size" ]]; then ffmpeg_args+=(-video_size "$capture_size"); fi
  if [[ -n "$capture_rate" ]]; then ffmpeg_args+=(-framerate "$capture_rate"); fi
  ffmpeg_args+=(-i "$source_device")
fi
if [[ -n "$audio_device" ]]; then
  if [[ "$audio_device" == testtone ]]; then
    ffmpeg_args+=(-f lavfi -i "sine=frequency=1000:sample_rate=$audio_rate")
  else
    ffmpeg_args+=(-thread_queue_size 2048 -f alsa -ac "$audio_channels" -ar "$audio_rate" -i "$audio_device")
  fi
fi

filter=
if $deinterlace; then filter=yadif=mode=send_frame,; fi
if [[ -n "$input_sar" ]]; then filter+="setsar=$input_sar,"; fi
# SD 720x480/576 is anamorphic. Fit in a square-pixel display canvas before
# encoding, then signal the appropriate SAR; never stretch a 16:9 input to 4:3.
output_sar=1/1
canvas_width=${size%x*}
case "$standard:$size:$display_aspect" in
  ntsc:720x480:4:3) output_sar=8/9; canvas_width=640;;
  ntsc:720x480:16:9) output_sar=32/27; canvas_width=854;;
  pal:720x576:4:3) output_sar=16/15; canvas_width=768;;
  pal:720x576:16:9) output_sar=64/45; canvas_width=1024;;
esac
canvas_height=${size#*x}
filter+="fps=$frame_rate,scale=w='trunc(min($canvas_width,$canvas_height*dar)/2)*2':h='trunc(min($canvas_height,$canvas_width/dar)/2)*2':flags=fast_bilinear,setsar=1,pad=$canvas_width:$canvas_height:(ow-iw)/2:(oh-ih)/2,scale=${size/x/:}:flags=fast_bilinear,setsar=$output_sar,format=yuv420p"
ffmpeg_args+=(-map 0:v:0 -vf "$filter" -r "$frame_rate" -c:v "$ffmpeg_video_encoder")
if [[ "$ffmpeg_video_encoder" == libx264 ]]; then
  ffmpeg_args+=(-preset ultrafast -tune zerolatency -profile:v baseline)
else
  # FFmpeg's V4L2 wrapper needs the numeric H.264 Baseline profile ID.
  ffmpeg_args+=(-profile:v 66)
fi
ffmpeg_args+=(-bf 0 -g "$gop" -b:v "$video_bitrate"
  -maxrate:v "$video_bitrate" -bufsize:v "$video_bitrate")
if [[ -n "$audio_device" ]]; then
  ffmpeg_args+=(-map 1:a:0 -c:a aac -b:a "$audio_bitrate" -ac "$audio_channels" -ar 48000)
  if [[ "$audio_processing" == broadcast ]]; then
    ffmpeg_args+=(-af 'highpass=f=80,acompressor=threshold=0.178:ratio=3:attack=200:release=1500:makeup=1.585:knee=4:detection=rms:link=maximum,alimiter=limit=0.708:attack=5:release=150:level=0')
  fi
else
  ffmpeg_args+=(-an)
fi
ffmpeg_args+=(-metadata "service_provider=$service_provider" -metadata "service_name=$service_name"
  -mpegts_original_network_id 1 -mpegts_transport_stream_id 1
  -mpegts_service_id "$service_id" -mpegts_pmt_start_pid "$pmt_pid"
  -streamid "0:$((pmt_pid + 1))" -muxrate "$muxrate" -f mpegts)
if [[ -n "$audio_device" ]]; then
  ffmpeg_args+=(-streamid "1:$((pmt_pid + 2))")
fi
if [[ -n "$duration" ]]; then ffmpeg_args+=(-t "$duration"); fi
ffmpeg_args+=(-y "$output")
exec ffmpeg "${ffmpeg_args[@]}"
