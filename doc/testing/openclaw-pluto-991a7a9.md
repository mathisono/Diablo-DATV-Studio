# OpenClaw handoff for PlutoPlus 1080p integration

Compare [Marx1 991a7a9](https://github.com/Marx1/portsdown4_NTSC/commit/991a7a9165104564134a1a4f5685a2aee296ff6e) with [Diablo Trixie 63d54fb](https://github.com/mathisono/Diablo-DATV-Studio/tree/63d54fb7dde77a3e44cfb87e3214cc6128244a40). Start by checking the working branch for changes already made. Preserve local work. Use the recording as a reference for a new test, not proof that this exact revision produced it.

## What the bench video establishes

Source: 20261212_231012.mp4, 38.86 seconds. Times are positions in the recording, distinct from FFmpeg elapsed time.

| Time | Evidence | Interpretation |
| --- | --- | --- |
| 00:00–00:05 | Laptop, Portsdown touchscreen and external display. Operator identifies 1080p. | Bench context. The recording does not establish the full return path. |
| 00:07–00:18 | Both displays show the same program. Around 00:18 the shots differ. The operator describes less delay soon after startup. | Measure delay at startup and after warm-up. No calibrated latency or A/V sync measurement is visible. |
| 00:21–00:29 | FFmpeg shows progressive 1920×1080 yuv420p, SAR 1:1, DAR 16:9, about 2274 kb/s configured video. Progress shows roughly 2.21–2.28 Mb/s and 0.999×. | The running FLV output average is distinct from the video target and the downstream TS capacity. |
| 00:28–00:36 | h264_omx, libfdk_aac, AAC-LC stereo 48 kHz at 96 kb/s. At 00:32 the counter shows frame 1471, 30 fps, elapsed 49 s. Wider view shows FFmpeg 7.1.6 and raw video input. | Consistent with real-time hardware encoding over this sample. It cannot establish sustained performance, hardware decoding, receiver lock or zero dropped frames. |

## Two discrepancies to resolve before porting

1. **Pluto RTMP fields.** At 00:21–00:29 the combined terminal views give this sanitized fixture, preserving punctuation and replacing the host and callsign.

   ```text
   rtmp://<host>:7272/,1255,DVBS2,QPSK,2222,34,0,nocalib,800,32,off,long,/,<call>,
   ```

   This represents 1255 MHz, 2222 ksym/s, QPSK, FEC 3/4, gain field 0, pilots off and long frames. The [pinned script](https://github.com/Marx1/portsdown4_NTSC/blob/991a7a9165104564134a1a4f5685a2aee296ff6e/scripts/a.sh#L1105-L1116) reads pilot/frame settings earlier but its webcam URL goes directly from `32,` to `/$PLUTOCALL,`. The call variable already contains punctuation. Check the actual firmware parser and deployed script revision. Keep legacy and extended formats explicit. Do not infer firmware support from the desktop menu or use the filmed gain as a default.

2. **Bandwidth allocation.** The commit description says 90%. [Lines 420–449](https://github.com/Marx1/portsdown4_NTSC/blob/991a7a9165104564134a1a4f5685a2aee296ff6e/scripts/a.sh#L420-L449) retain 75% with fixed deductions for MPEG-2 and 72.5% after deductions for H.264, also present in Diablo's inherited script. For the audio-enabled H.264 branch, video bps = floor((TS bps − 24000 − 1.5 × 96000) × 725 / 1000). With audio disabled the deduction is 12000 bps instead, subject to the HDMI exception. Log the computed TS capacity and each deduction before comparing with the filmed target. Reject impossible budgets. Never derive a TS mux rate from FFmpeg's FLV progress line.

## Implementation order and acceptance checks

1. Follow [DEVELOPMENT.md](../DEVELOPMENT.md) and [KNOWN_ISSUES.md](../KNOWN_ISSUES.md). Keep Pluto in a separate backend under the existing supervisor. Use control/ucode and www for validated settings and preview. Avoid importing the touchscreen GUI, operator presets, bundled Pi executable or hardcoded paths. Preserve Express, ASI, SRT and existing source profiles.
2. Build an offline command renderer first. Test the fixture byte for byte with synthetic identifiers. Cover ordinary and /P calls, both pilot states, short/long frames, legacy firmware, DVB-S and invalid combinations. Verify signed gain survives UI → saved config → command with no double inversion. Check the claimed −71 to +10 dB range against device limits before enabling positive values. Include pilot/frame overhead in the capacity calculation.
3. Probe the installed FFmpeg build for actual encoder initialization, filters and bitstream support. Preserve libx264 on hosts without OMX and test native AAC separately if FDK is absent. Report the selected path. Compare 30-frame GOP, 80 Hz high-pass, compressor and limiter against an unprocessed reference. Check clipping and delay. The clip alone cannot verify these filters.
4. Encode local samples to FLV. Inspect with ffprobe and H.264 trace_headers. Check 1080p30 and 720p30 square pixels, 720×480 SAR 8:9 for 4:3, aspect-preserving padding and analog 480 at 30000/1001. Verify actual cadence, VUI timing, AUD and HRD flags. The webcam filter sets tick_rate=60. Do not apply that blindly to fractional rates or assume stock FFmpeg contains the claimed HRD patch.
5. Run `make -C control` and `python3 -m unittest discover -s tests -p 'test_*.py' -v` with the documented runtime. Use fake launchers for stop, source loss, disconnect and restart. Confirm no leftover encoder or unintended restart. Verify the device separately reaches idle after an interrupted RTMP session before marking safe-off qualified.
6. For a controlled bench comparison, film a common frame counter on source and return together at startup, 1, 5 and 15 minutes. Record frame difference divided by source fps, A/V offset with a flash and click, drops, duplicates, speed, receiver lock and downstream TS analysis. Report firmware, build flags, source revision, redacted command and pass/fail/skipped results. Keep hardware qualification open until measured.

This is an evidence review and proposed test plan. No Diablo hardware run or firmware change was performed.
