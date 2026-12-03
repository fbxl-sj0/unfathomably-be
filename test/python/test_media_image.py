#!/usr/bin/env python3
"""Project: Unfathomably BE

File: test_media_image.py

Purpose:
    Qualify the media image driver's pixel limits and error protocol without
    invoking external image codecs or creating large raster fixtures.

Responsibilities:
    - cover pixel-area and per-axis boundary decisions
    - prove oversized inputs stop before thumbnail conversion
    - verify the structured error returned to the Elixir caller

This file intentionally does not test:
    - ImageMagick, blurhash, or sandbox integration
    - upload-filter behavior, which is covered by ExUnit
    - operating-system resource limits
"""

import contextlib
import importlib.util
import io
import json
from pathlib import Path
import tempfile
import unittest
from unittest import mock


DRIVER_PATH = Path(__file__).resolve().parents[2] / "priv" / "media_image.py"
DRIVER_SPEC = importlib.util.spec_from_file_location("unfathomably_media_image", DRIVER_PATH)
MEDIA_IMAGE = importlib.util.module_from_spec(DRIVER_SPEC)
DRIVER_SPEC.loader.exec_module(MEDIA_IMAGE)


class MediaImageLimitTest(unittest.TestCase):
    def test_pixel_area_and_axis_boundaries(self):
        self.assertTrue(MEDIA_IMAGE.image_dimensions_allowed(16_384, 1_280))
        self.assertFalse(MEDIA_IMAGE.image_dimensions_allowed(16_384, 1_281))
        self.assertFalse(MEDIA_IMAGE.image_dimensions_allowed(16_385, 1))
        self.assertTrue(MEDIA_IMAGE.image_dimensions_allowed(1, 1))

    def test_oversized_image_stops_before_thumbnail_conversion(self):
        with tempfile.NamedTemporaryFile() as image:
            with mock.patch.object(MEDIA_IMAGE.tempfile, "TemporaryDirectory") as scratch:
                scratch.return_value.__enter__.return_value = "unused-scratch"
                with mock.patch.object(
                    MEDIA_IMAGE, "command", return_value=b"16385 1 TopLeft\n"
                ) as command:
                    with self.assertRaises(MEDIA_IMAGE.ImageDimensionsExceeded):
                        MEDIA_IMAGE.metadata(image.name, {"identify": {}})

                command.assert_called_once()

    def test_main_returns_the_typed_dimension_error(self):
        output = io.StringIO()
        with mock.patch.object(MEDIA_IMAGE.sys, "argv", ["media_image.py", "image", "{}"]):
            with mock.patch.object(
                MEDIA_IMAGE,
                "metadata",
                side_effect=MEDIA_IMAGE.ImageDimensionsExceeded("image_dimensions_exceeded"),
            ):
                with contextlib.redirect_stdout(output):
                    MEDIA_IMAGE.main()

        self.assertEqual(
            json.loads(output.getvalue()),
            {"error": "image_dimensions_exceeded", "detail": "image_dimensions_exceeded"},
        )


if __name__ == "__main__":
    unittest.main()

# end of test_media_image.py
