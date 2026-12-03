"""Unfathomably: media_image_driver_test.py.

Exercise bounded image framing, optional failures and direct subprocess output.
These driver unit tests do not establish kernel sandbox isolation.
"""

import importlib.util
import os
from pathlib import Path
import struct
import sys
import tempfile
import unittest
from unittest.mock import patch


SOURCE = Path(__file__).resolve().parents[3] / "priv" / "media_image.py"
SPEC = importlib.util.spec_from_file_location("media_image", SOURCE)
DRIVER = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(DRIVER)


class ImageDriverTest(unittest.TestCase):
    def test_dimensions_use_first_frame(self):
        self.assertEqual(DRIVER.dimensions(b"640 480\n32 32\n"), (640, 480))

    def test_dimensions_follow_display_orientation(self):
        cases = {
            b"TopLeft": (640, 480),
            b"TopRight": (640, 480),
            b"BottomRight": (640, 480),
            b"BottomLeft": (640, 480),
            b"LeftTop": (480, 640),
            b"RightTop": (480, 640),
            b"RightBottom": (480, 640),
            b"LeftBottom": (480, 640),
        }
        for orientation, expected in cases.items():
            with self.subTest(orientation=orientation):
                output = b"640 480 " + orientation + b"\n"
                self.assertEqual(DRIVER.dimensions(output), expected)

    def test_invalid_dimensions(self):
        for value in (b"", b"0 1\n", b"2 -1\n", b"2 3oops\n"):
            with self.assertRaises(ValueError):
                DRIVER.dimensions(value)

    def test_image_dimension_limits(self):
        self.assertTrue(DRIVER.image_dimensions_allowed(5000, 4000))
        self.assertFalse(DRIVER.image_dimensions_allowed(5250, 4000))
        self.assertFalse(DRIVER.image_dimensions_allowed(16385, 1))
        self.assertFalse(DRIVER.image_dimensions_allowed(8001, 5000))

    def test_images_over_the_dimension_limit_are_rejected_before_thumbnail_decode(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "large-image.png"
            path.write_bytes(b"image")

            for width, height in ((16385, 1), (5250, 4000), (8001, 5000)):
                with patch.object(DRIVER.tempfile, "TemporaryDirectory") as scratch:
                    scratch.return_value.__enter__.return_value = directory
                    with patch.object(
                        DRIVER,
                        "command",
                        return_value=f"{width} {height}\n".encode(),
                    ) as run_command:
                        with self.assertRaises(DRIVER.ImageDimensionsExceeded):
                            DRIVER.metadata(str(path), {"identify": {}})
                        run_command.assert_called_once()

    def test_hash_framing(self):
        self.assertEqual(DRIVER.valid_hash(b"000000\n", 1, 1), "000000")
        for value in (b"encoder error", b"100000", b"00000!", b"000000000"):
            with self.assertRaises(ValueError):
                DRIVER.valid_hash(value, 1, 1)

    def test_success_diagnostics_do_not_corrupt_output(self):
        with tempfile.TemporaryDirectory() as scratch:
            tool = {"path": sys.executable, "argv0": sys.executable, "prefix": []}
            self.assertEqual(DRIVER.command(tool, ["-c", "import sys;sys.stderr.write('warning');print('result')"], scratch), b"result\n")

    def test_nonzero_and_large_output_fail(self):
        with tempfile.TemporaryDirectory() as scratch:
            tool = {"path": sys.executable, "argv0": sys.executable, "prefix": []}
            for code in ("raise SystemExit(2)", "print('x'*17000)"):
                with self.assertRaises(ValueError):
                    DRIVER.command(tool, ["-c", code], scratch)

    def test_literal_filename_and_private_thumbnail(self):
        with tempfile.TemporaryDirectory() as directory:
            path = os.path.join(directory, "image 'quoted'; untouched.png")
            Path(path).write_bytes(b"original")
            tools = {"identify": {"kind": "identify"}, "convert": {"kind": "convert"}, "encoder": {"kind": "encoder"}}
            scratch_paths = []

            def run(tool, arguments, scratch):
                scratch_paths.append(scratch)
                if tool["kind"] == "identify":
                    self.assertEqual(arguments[-1], path)
                    return b"100 100\n"
                if tool["kind"] == "convert":
                    self.assertIn(path + "[0]", arguments)
                    self.assertIn("-auto-orient", arguments)
                    Path(arguments[-1]).write_bytes(b"GIF89a" + struct.pack("<HH", 20, 20))
                    return b""
                self.assertEqual(arguments[:2], ["5", "5"])
                return b"e" + b"0" * 53

            with patch.object(DRIVER, "command", side_effect=run):
                self.assertEqual(DRIVER.metadata(path, tools)["blurhash"], "e" + "0" * 53)
            self.assertEqual(Path(path).read_bytes(), b"original")
            self.assertTrue(all(not os.path.exists(scratch) for scratch in scratch_paths))

    def test_oriented_dimensions_survive_preview_failure(self):
        with tempfile.TemporaryDirectory() as directory:
            path = os.path.join(directory, "oriented.jpg")
            Path(path).write_bytes(b"original")

            with patch.object(DRIVER.tempfile, "TemporaryDirectory") as scratch:
                scratch.return_value.__enter__.return_value = directory
                with patch.object(
                    DRIVER,
                    "command",
                    side_effect=[b"640 480 RightTop\n", ValueError("bad EXIF")],
                ) as run_command:
                    result = DRIVER.metadata(path, {"identify": {}})

            self.assertEqual(
                result,
                {
                    "width": 480,
                    "height": 640,
                    "blurhash": None,
                    "blurhash_error": "bad EXIF",
                },
            )
            self.assertIn("-auto-orient", run_command.call_args_list[1].args[1])
            self.assertEqual(Path(path).read_bytes(), b"original")

    def test_optional_encoder_failure_preserves_dimensions(self):
        with tempfile.NamedTemporaryFile() as original:
            with patch.object(DRIVER, "command", side_effect=[b"1410 2048\n", ValueError("missing_encoder")]):
                self.assertEqual(DRIVER.metadata(original.name, {"identify": {}}),
                                 {"width": 1410, "height": 2048, "blurhash": None,
                                  "blurhash_error": "missing_encoder"})

    def test_input_symlinks_are_rejected(self):
        with tempfile.TemporaryDirectory() as directory:
            original = Path(directory) / "input"
            original.write_bytes(b"image")
            link = Path(directory) / "link"
            link.symlink_to(original)
            with self.assertRaises(ValueError):
                DRIVER.metadata(str(link), {})


if __name__ == "__main__":
    unittest.main()

# end of media_image_driver_test.py
