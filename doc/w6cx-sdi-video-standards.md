# W6CX ATV video standards and SDI integration

**Status: proposed installation standard, documented 2026-12-13.**
Vendor documentation confirms the format selections below. The actual
ProView upconversion, physical SDI output and ATEM input-lock tests are still
pending. This is a W6CX deployment profile, not a global restriction on
Diablo DATV Studio or on amateur stations' transmitted video formats.

## 1. Production standard

Use **1920 × 1080 interlaced at 59.94 fields/s (1080i59.94)** throughout the
W6CX ATEM production system. Amateur DATV stations may transmit other formats;
conversion should normally occur at the receiving/decoding end, before
the switcher.

| Parameter | W6CX target |
| --- | --- |
| Switcher | Blackmagic ATEM 1 M/E Production Studio 4K |
| Active picture | 1920 × 1080 |
| Frame rate | 30000/1001 frames/s (29.97) |
| Field rate | 60000/1001 fields/s (59.94) |
| Scanning / field order | Interlaced, top field first |
| SDI transport | SMPTE 292M, nominal 1.485 Gb/s (1.485/1.001 at fractional rate) |
| Video | 16:9, YCbCr 4:2:2, Rec.709, 10-bit SDI interface |
| Audio | Embedded PCM stereo, 48 kHz; verify channel mapping |
| Legacy 4:3 sources | Pillarbox rather than stretch or crop by default |
| Native DTA-2145 SDI | 525i59.94, Rec.601 |
| Receiver output | Fixed 1080i59.94, not source-following |

The designation **1080i @ 29.97** in receiver menus refers to frames/s and
is equivalent to **1080i59.94** in the ATEM menu, which refers to fields/s.
Do not select 1080i @ 30 (60 fields/s) or 1080i @ 25 (50 fields/s).

The ATEM has input frame synchronizers, but these are not general-purpose
format converters. Match every source to its configured system standard.
This model is distinct from newer ATEM models that have per-input
standards conversion. Changing the switcher's standard is a system-wide
operation and may interrupt production; do not use it to follow receiver
format changes.

## 2. SDI compatibility

| Format | Active raster (nominal) | DTA-2145 native SDI | ATEM supported system standard | Direct input to ATEM in 1080i59.94 mode |
| --- | --- | --- | --- | --- |
| 525i59.94 (NTSC timing) | 720 × 480 | Yes | Yes | No |
| 625i50 (PAL timing) | 720 × 576 | Yes | Yes | No |
| 720p50 / 59.94 | 1280 × 720 | No | Yes | No |
| 1080i50 | 1920 × 1080 | No | Yes | No |
| 1080i59.94 | 1920 × 1080 | No | Yes | Yes |
| 1080p23.98 / 24 / 25 / 29.97 / 50 / 59.94 | 1920 × 1080 | No | Yes | No |
| 2160p23.98 / 24 / 25 / 29.97 | 3840 × 2160 | No | Yes | No |

NTSC/PAL above describe SD digital video timing, not an analog composite
signal. The DTA-2145 supports 270 Mb/s SD-SDI (SMPTE 259M) at 8 or 10 bits.
It does not output native HD-SDI, 3G-SDI or UHD. The SDI raster includes
blanking and timing information beyond the nominal active picture.
Compressed HD video carried in an MPEG-TS over DVB-ASI is a separate case
and is not limited to SD by this card.

## 3. Receiver setup

### Harmonic ProView 7100

For a unit with a suitable decoder and HD-SDI output:

1. On the front panel open **Decoding → Decoder (number) → Configuration → Video**.
2. Select automatic codec detection where the selected service mode allows it.
3. Set **Display Format** to HD, not Automatic.
4. Set the HD **Output Format** to 1080i @ 29.97. Earlier manuals/firmware
   may call the equivalent selection 1080i @ 59; verify the fractional rate
   with an analyzer rather than assuming a truncated menu label is sufficient.
5. Select pillarbox (side bars) for 4:3-to-16:9 conversion; use appropriate
   aspect ratio signalling for native 16:9 sources.
6. Start with normal buffering and black blanking on decoder underflow.
7. Select the intended embedded audio pair and verify 48 kHz audio and
   correct channel assignment.

Reference: ProView 7100 release 4.1, Rev B, chapter 4 (Video
Configuration, pp. 36–38), chapter 7 and appendix C.

### Harmonic ProView 8000 family

Identify the exact model before assuming that the receiver has SDI:

| Model | Documented A/V capability | Integration consequence |
| --- | --- | --- |
| 8105 | Transport-stream descrambler; no HD decoder | Not an SDI decoder |
| 8110 | A/V monitoring with HDMI/composite and analog audio | Do not assume an SDI output; check fitted hardware |
| 8130 | Professional multiformat SD/HD decoder; two SD/HD-SDI outputs with embedded audio | Intended SDI integration candidate |

For a suitable 8130, open **Decoding → Configuration → Video**. Set
**Display Format = HD**, **HD Outputs / Output Format = 1080i @ 29.97**,
and **Scaling to 16:9 = Pillarbox** for 4:3 sources. Configure the decoded
audio service and embedded PCM output; check which physical SDI connector
carries HD. Do not select Automatic+SD as a substitute for fixed HD output.
The optional simultaneous HD/SD mode is model/license dependent.

Reference: ProView 8000 release 1.1, Rev A, chapter 1 (model configurations),
chapter 3 (Video submenu), chapter 7 (Video tab), appendices C–D.

### What the manuals establish, and what remains unverified

Both receiver families document selectable HD output formats and aspect
ratio processing on suitable decoder configurations. They do not establish
that every input raster, codec/profile, frame rate and output combination
works on every hardware/firmware/license combination. In particular,
SD-to-HD conversion and conversion between 50 Hz and 59.94 Hz families
must be tested on the installed units.

| Received video example | Target decoder output | Acceptance status |
| --- | --- | --- |
| 480i59.94 MPEG-2 / AVC | 1080i59.94 | Pending SD upconversion test |
| 480p AVC (explicitly record source frame rate) | 1080i59.94 | Pending scaling/interlace test |
| 720p59.94 AVC | 1080i59.94 | Pending cross-conversion test |
| 1080i59.94 AVC | 1080i59.94 | Pending native HD baseline |
| 1080p29.97 AVC | 1080i59.94 | Pending progressive-to-interlaced test |
| 576i50 or other 50 Hz format | 1080i59.94 | Pending standards conversion test; do not assume support |
| 720p24 reference TS from Diablo's existing ASI tests | 1080i59.94 | Pending cadence/decoder compatibility test |

Also verify AAC and MPEG audio decoding against the installed audio licenses.
If a conversion fails, normalize that path using an external standards
converter or a suitably configured software decoder/HD-SDI output device.
Upscaling SD does not restore missing HD detail.

## 4. DTA-2145 output alternatives

### A. Native SD-SDI through an upconverter

```text
FFmpeg source decode → 525i59.94 SD frame formatting → legacy DTAPI
    → DTA-2145 SD-SDI → external SD/HD converter → 1080i59.94 → ATEM
```

A Blackmagic Mini Converter UpDownCross HD is a candidate: its specifications
include SD inputs and 1080i59.94 converted output. Confirm conversion,
pillarboxing, embedded audio and measured latency on the bench.

Use the existing Linux legacy **Dta** driver and DTAPI environment. The
DTA-2145 is not on DekTec's current FFmpeg/CDTAPI hardware support list.
For initial SD-SDI experiments, use a known-good compatible SDI file with
DekTec's DtPlay utility. The future live bridge must perform or supply
the correct SDI line/field timing, blanking and ancillary audio data;
an FFmpeg raw active-picture pixel stream alone is not a complete SDI
signal. Validate 8/10-bit packing and file-format compatibility against
the installed SDK before attempting playout. No SDI backend is claimed
implemented or verified by this document.

### B. Retain compressed HD over ASI and decode with a spare ProView

```text
FFmpeg HD encode → MPEG transport stream → TSDuck → DTA-2145 ASI
    → compatible ProView ASI input → HD decoder → 1080i59.94 HD-SDI → ATEM
```

This route avoids an SD downconversion and may be the simplest way to
reuse the existing ASI backend for HD contribution/planning. It requires
a spare compatible decoder, not merely an ASI descrambler. Configure
the ASI input as the decoder's logical input, choose the intended TS
service, then configure fixed HD output as above. Test input rate,
codec/profile, audio, service selection and receiver buffering.

Do not connect an ASI output directly to an ATEM SDI input, even though
both use 75-ohm BNC connectors. ASI carries a compressed transport
stream; SDI carries a timed digital video signal.

The current Diablo ASI test profile uses 3,071,588 bit/s for both the
TS muxrate and ASI output. That is a tested example, not a universal
modulator or decoder requirement. Preserve valid PCR timing and configure
the rate appropriate to the intended downstream device. Do not assume
unvalidated independent-rate stuffing is enabled.

See [ASI output test record](asi-output.md) and
[LattePanda / DTA driver notes](lattepanda-dta-driver.md) for actual
driver/runtime findings, working launchers, rate limitations and
the distinction between card-level and physical-output testing.

### C. Independent ASI and SDI ports

DekTec documents a configurable input/output port and a dedicated output
port, with independent ASI/SD-SDI mode selection and a dual-output mode.
The historical ASI mapping on VideoLP3D is device 0, output channel 0,
physical BNC port 2. Port 1 is the configurable port. Enumeration can
change when the port configuration changes: re-query the device and
verify physical mapping before attaching either output.

A future design could use port 2 for ASI to the external modulator and
port 1 for SD-SDI confidence monitoring (with an upconverter if routed
to the HD ATEM). Dual-output operation disables relay bypass. This
configuration and concurrent SDI/ASI playout remain untested; coordinate
channel ownership and stop/release behavior before adding GUI controls.

## 5. W6CX signal flow

```text
DATV receiver 1 (DVB-S/S2) → ProView 7100 decoder ──────┐
DATV receiver 2 (DVB-S/S2) → ProView 8000-family decoder ┤
Diablo source → DTA-2145 SD-SDI → SD/HD converter ──────┤
Diablo source → DTA-2145 ASI → spare ProView (option) ─┤
Other HDMI/SDI sources → required format conversion ──┤
                                                     ↓
                                      ATEM 1 M/E Production Studio 4K
                                               1080i59.94
                                                     ↓
                                Program → DATV encoder → modulator
```

For the planned input mapping, keep HDMI input 1 available for the
Raspberry Pi source and assign receiver feeds starting at input 2;
confirm actual connectors and labels during commissioning. The two
Diablo output routes above are alternatives or separately provisioned
sources, not a requirement to operate both at once.

Separate the received RF/transport lock from decoded-video validity and
ATEM input readiness. A fixed-rate SDI output may carry black or a frozen
frame while the RF signal is lost. Do not treat SDI carrier lock alone
as proof of usable received video. Expose RF lock, service/decode validity
and source readiness as distinct states to the receiver-selection logic.

## 6. Bench acceptance and documentation

Keep RF disabled or use an appropriate isolated bench setup; do not
change an on-air switcher standard or installed service configuration.
Record exact equipment models, serial/option configurations as appropriate,
firmware, codec/profile and audio licenses, input format and output menu
selections. For each row of the receiver test matrix:

- Verify the incoming TS with ffprobe/tsanalyze and record its service,
  video/audio parameters, PIDs and bitrate.
- Verify a stable 1080i59.94 SDI output on a suitable monitor/analyzer,
  including field order, aspect ratio, cadence and embedded audio.
- Verify ATEM multiview and program video/audio without switching the
  ATEM system standard.
- Change input resolution, service and source availability while keeping
  receiver output fixed; record any temporary loss of lock, black or
  frozen frames, recovery time and audio discontinuity.
- Measure end-to-end latency, A/V synchronization and behavior when RF,
  ASI or IP input is lost.
- For DTA-2145 SDI/ASI work, record channel mapping, output start/stop,
  independent downstream reception and any interaction between ports.

Record measured results in a dated bench report and update the capability
ledger only after acceptance. Do not equate a successful driver attach,
a valid pre-card TS or a GUI setting with a valid physical SDI signal.
Current D-02 ASI acceptance remains open as described in the existing
test report.

## References

- [Blackmagic ATEM 1 M/E Production Studio 4K technical specifications, p. 2](https://acsdbi.com/clients/SMMUSD2/download/pdf/atem-1me-production-studio-4k-techspecs.pdf#page=2)
- [Blackmagic ATEM Production Studio manual, Setting the Switcher Video Standard](https://manualsfile.com/product/k34wp4p3jkn.html)
- [Harmonic ProView 7100 release 4.1 user guide](https://manualzz.com/doc/73338832/harmonic-proview-7100-4.1-user-guide)
- [Harmonic ProView 7000/7100 release 2.6 user guide (older format labels)](https://manualzz.com/doc/61920167/harmonic-proview-7000--proview-7100-user-manual)
- [Harmonic ProView 8000 release 1.1 user guide](https://manualzz.com/doc/27018244/proview-8000-v.1.1-user-guide-rev.-a)
- [DekTec DTA-2145 product specifications and dual-output modes](https://www.dektec.com/products/PCIe/DTA-2145/)
- [DekTec utilities, including DtPlay and DtRecord](https://www.dektec.com/downloads/utilities/)
- [DekTec drivers and SDKs](https://www.dektec.com/downloads/SDK/)
- [DekTec FFmpeg integration and supported adapter list](https://www.dektec.com/products/SDK/ffmpeg/)
- [Blackmagic Mini Converter specifications — UpDownCross HD](https://www.blackmagicdesign.com/ae/products/miniconverters/techspecs)

Vendor references reviewed 2026-12-13. The Harmonic and legacy ATEM
manuals are mirrored copies; the installed firmware and model should
be checked against the matching documentation during commissioning.
