#!/usr/bin/env python3
"""Offline MPEG-TS contract test; no Pi or capture hardware is required."""

import json
import os
from pathlib import Path
import statistics
from array import array
import subprocess
import tempfile
import threading
import unittest


ENCODER = Path(__file__).resolve().parents[1] / "scripts/h264_ts_ffmpeg.sh"


class H264TsTest(unittest.TestCase):
    def setUp(self):
        self.tempdir = tempfile.TemporaryDirectory(prefix="portsdown4-ntsc-")
        self.addCleanup(self.tempdir.cleanup)
        self.folder = Path(self.tempdir.name)

    def encode(self, output, standard, audio=False, deinterlace=False,
               video_encoder=None, size=None, test_source_size=None,
               input_sar=None, display_aspect=None, audio_processing=None):
        args = [
            str(ENCODER), "--source", "testsrc", "--output", str(output),
            "--standard", standard, "--video-bitrate", "800000",
            "--muxrate", "1200000", "--duration", "2",
            "--pmt-pid", "4095", "--service-provider", "KG6MDW",
            "--service-name", "NTSC Test",
        ]
        if audio:
            args += ["--audio-device", "testtone", "--audio-bitrate", "48000"]
        if deinterlace:
            args += ["--deinterlace"]
        if video_encoder:
            args += ["--video-encoder", video_encoder]
        for flag, value in (("--size", size), ("--test-source-size", test_source_size),
                            ("--input-sar", input_sar), ("--display-aspect", display_aspect),
                            ("--audio-processing", audio_processing)):
            if value:
                args += [flag, value]
        subprocess.run(args, check=True, capture_output=True, text=True, timeout=30)

    def probe(self, output):
        result = subprocess.run(
            ["ffprobe", "-v", "error", "-count_frames", "-show_programs",
             "-show_streams", "-of", "json", str(output)],
            check=True, capture_output=True, text=True, timeout=30,
        )
        return json.loads(result.stdout)

    def assert_transport_stream(self, output):
        data = output.read_bytes()
        self.assertGreater(len(data), 188 * 50)
        self.assertEqual(len(data) % 188, 0)
        self.assertTrue(all(data[index] == 0x47 for index in range(0, len(data), 188)))

    def assert_decodes(self, output):
        subprocess.run(
            ["ffmpeg", "-v", "error", "-xerror", "-i", str(output),
             "-map", "0", "-f", "null", "-"],
            check=True, capture_output=True, text=True, timeout=30,
        )

    def assert_ntsc_cadence(self, output):
        result = subprocess.run(
            ["ffprobe", "-v", "error", "-select_streams", "v:0",
             "-show_entries", "stream=time_base,r_frame_rate",
             "-show_entries", "frame=best_effort_timestamp",
             "-of", "json", str(output)],
            check=True, capture_output=True, text=True, timeout=30,
        )
        probe = json.loads(result.stdout)
        self.assertEqual(probe["streams"][0]["time_base"], "1/90000")
        self.assertEqual(probe["streams"][0]["r_frame_rate"], "30000/1001")
        timestamps = [int(frame["best_effort_timestamp"])
                      for frame in probe["frames"]]
        self.assertGreater(len(timestamps), 30)
        deltas = {next_pts - pts
                  for pts, next_pts in zip(timestamps, timestamps[1:])}
        self.assertEqual(deltas, {3003})

    def test_ntsc_video_and_audio(self):
        output = self.folder / "ntsc.ts"
        self.encode(output, "ntsc", audio=True)
        self.assert_transport_stream(output)
        self.assert_decodes(output)
        program = self.probe(output)["programs"][0]
        self.assertEqual(program["pmt_pid"], 4095)
        self.assertEqual(program["pcr_pid"], 4096)
        self.assertEqual(program["tags"]["service_name"], "NTSC Test")
        self.assertEqual(program["tags"]["service_provider"], "KG6MDW")
        video, audio = program["streams"]
        self.assertEqual((video["codec_name"], video["width"], video["height"]),
                         ("h264", 720, 480))
        self.assertEqual((video["sample_aspect_ratio"], video["display_aspect_ratio"]),
                         ("8:9", "4:3"))
        self.assert_ntsc_cadence(output)
        self.assertEqual(video["id"], "0x1000")
        self.assertEqual(audio["codec_name"], "aac")
        self.assertEqual(audio["sample_rate"], "48000")
        self.assertEqual(audio["id"], "0x1001")

    def test_broadcast_audio_filter_is_bounded_and_optional(self):
        processed = self.folder / "processed.ts"
        unprocessed = self.folder / "unprocessed.ts"
        self.encode(processed, "ntsc", audio=True)
        self.encode(unprocessed, "ntsc", audio=True, audio_processing="off")

        def level(output):
            pcm = subprocess.run(
                ["ffmpeg", "-v", "error", "-i", str(output), "-map", "0:a:0",
                 "-ac", "1", "-ar", "48000", "-f", "s16le", "-"],
                check=True, capture_output=True, timeout=30,
            ).stdout
            samples = array("h")
            samples.frombytes(pcm)
            return statistics.mean(abs(sample) for sample in samples), max(abs(sample) for sample in samples)

        clean_mean, _ = level(unprocessed)
        broadcast_mean, broadcast_peak = level(processed)
        self.assertGreater(broadcast_mean, clean_mean * 1.2)
        self.assertLess(broadcast_peak, 0.75 * 32767)

    def test_pal_video(self):
        output = self.folder / "pal.ts"
        self.encode(output, "pal")
        self.assert_transport_stream(output)
        self.assert_decodes(output)
        video = self.probe(output)["streams"][0]
        self.assertEqual((video["width"], video["height"], video["avg_frame_rate"]),
                         (720, 576, "25/1"))
        self.assertEqual((video["sample_aspect_ratio"], video["display_aspect_ratio"]),
                         ("16:15", "4:3"))

    def first_frame_gray(self, output):
        result = subprocess.run(
            ["ffmpeg", "-v", "error", "-i", str(output), "-frames:v", "1",
             "-pix_fmt", "gray", "-f", "rawvideo", "-"],
            check=True, capture_output=True, timeout=30,
        )
        self.assertEqual(len(result.stdout), 720 * 480)
        return result.stdout

    def test_wide_source_letterboxes_in_four_by_three_sd(self):
        output = self.folder / "wide-to-sd.ts"
        self.encode(output, "ntsc", test_source_size="640x360")
        video = self.probe(output)["streams"][0]
        self.assertEqual((video["sample_aspect_ratio"], video["display_aspect_ratio"]),
                         ("8:9", "4:3"))
        frame = self.first_frame_gray(output)
        top = statistics.mean(frame[10 * 720 + 100:10 * 720 + 620])
        middle = statistics.mean(frame[240 * 720 + 100:240 * 720 + 620])
        self.assertLess(top, 25)
        self.assertGreater(middle, top + 20)

    def test_wide_sd_signals_wide_aspect_without_letterboxing(self):
        output = self.folder / "wide-sd.ts"
        self.encode(output, "ntsc", test_source_size="640x360",
                    display_aspect="16:9")
        video = self.probe(output)["streams"][0]
        self.assertEqual((video["sample_aspect_ratio"], video["display_aspect_ratio"]),
                         ("32:27", "16:9"))
        frame = self.first_frame_gray(output)
        top = statistics.mean(frame[10 * 720 + 100:10 * 720 + 620])
        self.assertGreater(top, 25)

    def test_hd_sizes_are_square_pixel_thirty_fps(self):
        for size in ("1280x720", "1920x1080"):
            with self.subTest(size=size):
                output = self.folder / f"hd-{size}.ts"
                self.encode(output, "ntsc", size=size)
                video = self.probe(output)["streams"][0]
                self.assertEqual((video["sample_aspect_ratio"],
                                  video["display_aspect_ratio"], video["avg_frame_rate"]),
                                 ("1:1", "16:9", "30/1"))
                self.assert_decodes(output)

    def test_anamorphic_composite_source_keeps_four_by_three(self):
        output = self.folder / "analog-sd.ts"
        self.encode(output, "ntsc", input_sar="8/9")
        video = self.probe(output)["streams"][0]
        self.assertEqual(video["display_aspect_ratio"], "4:3")
        frame = self.first_frame_gray(output)
        top = statistics.mean(frame[10 * 720 + 100:10 * 720 + 620])
        self.assertGreater(top, 25)

    def test_auto_encoder_produces_valid_ntsc(self):
        output = self.folder / "ntsc-auto.ts"
        self.encode(output, "ntsc", video_encoder="auto")
        self.assert_transport_stream(output)
        self.assert_decodes(output)
        self.assert_ntsc_cadence(output)

    def test_fifo_output_used_by_rf_modulators(self):
        fifo = self.folder / "videots"
        output = self.folder / "captured.ts"
        os.mkfifo(fifo)
        received = []

        def drain_fifo():
            with fifo.open("rb") as source:
                received.append(source.read())

        reader = threading.Thread(target=drain_fifo, daemon=True)
        reader.start()
        self.encode(fifo, "ntsc", deinterlace=True)
        reader.join(timeout=5)
        self.assertFalse(reader.is_alive(), "encoder did not close the FIFO")
        output.write_bytes(received[0])
        self.assert_transport_stream(output)


if __name__ == "__main__":
    unittest.main()
