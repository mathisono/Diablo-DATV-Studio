#!/usr/bin/env python3
"""Offline Pluto URL and bandwidth accounting; no radio or media process."""

import os
from pathlib import Path
import subprocess
import tempfile
import unittest


PLAN = Path(__file__).resolve().parents[1] / "control/pluto-plan.sh"


class PlutoPlanTest(unittest.TestCase):
    def setUp(self):
        self.tempdir = tempfile.TemporaryDirectory(prefix="diablo-pluto-plan-")
        self.addCleanup(self.tempdir.cleanup)
        self.folder = Path(self.tempdir.name)
        self.config = self.folder / "config.txt"
        self.values = dict(modeoutput="PLUTO", plutoip="pluto.test", freqoutput="1255",
                           modulation="S2QPSK", symbolrate="2222", fec="34",
                           plutopwr="0", pilots="off", frames="long", call="K6SOE",
                           encoding="H264")

    def run_plan(self, firmware="extended", audio_bps="96000", capacity="3350000",
                 extra=(), capacity_tool=None):
        self.config.write_text("".join(f"{key}={value}\n" for key, value in self.values.items()))
        args = [str(PLAN), "--config", str(self.config), "--firmware", firmware]
        if capacity_tool:
            args += ["--capacity-tool", str(capacity_tool)]
        else:
            args += ["--ts-capacity-bps", capacity]
        args += ["--audio-bitrate-bps", audio_bps, *extra]
        result = subprocess.run(args, capture_output=True, text=True, timeout=5,
                                env=os.environ | {"PLUTO_ARG_LOG": str(self.folder / "estimator-args")})
        data = dict(line.split("=", 1) for line in result.stdout.splitlines()
                    if "=" in line)
        return result, data

    def test_extended_fixture_and_exact_legacy_url(self):
        result, data = self.run_plan()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(data["rtmp_url"],
                         "rtmp://pluto.test:7272/,1255,DVBS2,QPSK,2222,34,0,nocalib,800,32,off,long,/,K6SOE,")
        self.assertEqual((data["ts_capacity_bps"], data["audio_allowance_bps"],
                          data["fixed_deduction_bps"], data["video_fraction_permille"],
                          data["video_bitrate_bps"]),
                         ("3350000", "144000", "24000", "725", "2306950"))
        result, legacy = self.run_plan(firmware="legacy")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(legacy["rtmp_url"],
                         "rtmp://pluto.test:7272/,1255,DVBS2,QPSK,2222,34,0,nocalib,800,32,/,K6SOE,")

    def test_legacy_attenuation_converts_once_and_portable_call(self):
        self.values.update(plutopwr="12", call="K6SOE/P")
        result, data = self.run_plan()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(data["signed_gain_db"], "-12")
        self.assertEqual(data["rtmp_url"],
                         "rtmp://pluto.test:7272/,1255,DVBS2,QPSK,2222,34,-12,nocalib,800,32,off,long,//,K6SOE/P,")

    def test_pilots_short_frames_pass_to_capacity_estimator(self):
        estimator = self.folder / "dvb2iq-fake"
        estimator.write_text('#!/bin/sh\nprintf "%s\\n" "$@" > "$PLUTO_ARG_LOG"\n'
                             'if grep -qx -- -p "$PLUTO_ARG_LOG" && grep -qx -- -v "$PLUTO_ARG_LOG"; '
                             'then echo 3200000; else echo 3350000; fi\n')
        estimator.chmod(0o755)
        self.values.update(pilots="on", frames="short")
        result, data = self.run_plan(capacity_tool=estimator)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(data["ts_capacity_bps"], "3200000")
        self.assertEqual(data["rtmp_url"],
                         "rtmp://pluto.test:7272/,1255,DVBS2,QPSK,2222,34,0,nocalib,800,32,on,short,/,K6SOE,")
        self.assertEqual((self.folder / "estimator-args").read_text().splitlines(),
                         ["-s", "2222", "-f", "3/4", "-d", "-r", "1", "-m", "DVBS2",
                          "-c", "QPSK", "-p", "-v"])
        self.assertNotEqual(self.run_plan(firmware="legacy")[0].returncode, 0)

    def test_dvbs_and_audio_free_budget(self):
        self.values.update(modulation="DVB-S", pilots="off", frames="long")
        result, data = self.run_plan(audio_bps="0")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn(",DVBS,QPSK,2222,34,", data["rtmp_url"])
        self.assertEqual(data["video_bitrate_bps"], "2420050")
        self.values["encoding"] = "MPEG-2"
        result, data = self.run_plan(audio_bps="64000")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(data["video_bitrate_bps"], "2438500")

    def test_invalid_settings_and_impossible_budget_fail_closed(self):
        invalid = (("plutopwr", "-10"), ("plutopwr", "72"), ("freqoutput", "9000"),
                   ("symbolrate", "0"), ("call", "NOCALL"), ("plutoip", "host/evil"),
                   ("fec", "99"), ("pilots", "maybe"), ("frames", "medium"))
        for field, value in invalid:
            with self.subTest(field=field, value=value):
                original = self.values[field]
                self.values[field] = value
                self.assertNotEqual(self.run_plan()[0].returncode, 0)
                self.values[field] = original
        self.assertNotEqual(self.run_plan(capacity="100000")[0].returncode, 0)
        self.values["modulation"] = "DVB-S"
        self.values["pilots"] = "on"
        self.assertNotEqual(self.run_plan()[0].returncode, 0)


if __name__ == "__main__":
    unittest.main()
