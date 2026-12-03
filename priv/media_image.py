#!/usr/bin/env python3
"""Unfathomably: media_image.py.

Read dimensions and derive a tiny blurhash inside the read-only media sandbox.
Owns private scratch and codec framing, not host file writes or sandbox setup.
The caller's single watchdog bounds the whole pipeline and its descendants.
"""

import json
import os
from pathlib import Path
import re
import stat
import struct
import subprocess
import sys
import tempfile


BASE83 = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz#$%*+,-.:;=?@[]^_{|}~"
IMAGE_MEMORY_MIB = 256
IMAGE_MEMORY_BYTES = IMAGE_MEMORY_MIB * 1024 * 1024
IMAGE_PROCESSING_HEADROOM_BYTES = 96 * 1024 * 1024
RGBA_BYTES_PER_PIXEL = 4
SIMULTANEOUS_IMAGE_BUFFERS = 2
LIMITS = ["-limit", "memory", f"{IMAGE_MEMORY_MIB}MiB", "-limit", "map", "32MiB",
          "-limit", "disk", "32MiB", "-limit", "thread", "2"]
# Scaling may keep both the decoded source and a destination raster alive.
# Reserve 96 MiB for decoder working memory and estimate two RGBA buffers
# against the same 256 MiB ImageMagick cap before attempting optional blurhash.
MAX_IMAGE_PIXELS = (IMAGE_MEMORY_BYTES - IMAGE_PROCESSING_HEADROOM_BYTES) // (
    RGBA_BYTES_PER_PIXEL * SIMULTANEOUS_IMAGE_BUFFERS
)
# A per-axis ceiling prevents degenerate panoramas from forcing very long rows.
MAX_IMAGE_DIMENSION = 16_384
MAX_CAPTURE = 16 * 1024
EXIF_ORIENTATIONS_THAT_SWAP_AXES = {
    b"lefttop",
    b"righttop",
    b"rightbottom",
    b"leftbottom",
}


class ImageDimensionsExceeded(ValueError):
    """An image is outside the bounded raster policy for this server."""


def command(tool, arguments, scratch):
    """Keep successful codec warnings out of structured metadata and hashes."""
    if not isinstance(tool, dict):
        raise ValueError("tool_unavailable")
    prefix = tool["prefix"]
    if not isinstance(prefix, list) or len(prefix) > 128:
        raise ValueError("invalid_command_prefix")
    vector = [tool["argv0"], *prefix, *arguments]
    if not all(isinstance(arg, str) and "\0" not in arg for arg in vector):
        raise ValueError("invalid_command")
    # Some LXC device policies reject reopening /dev/null inside a user
    # namespace. A private empty regular file supplies EOF without changing
    # device permissions or inheriting the application's input stream.
    with tempfile.TemporaryFile(dir=scratch) as input_stream, tempfile.TemporaryFile(dir=scratch) as output, tempfile.TemporaryFile(dir=scratch) as diagnostic:
        # Drivers may launch tools, but a codec must not launch delegates of
        # its own. Install the leaf filter after spawning and before codec exec.
        decoder = Path(__file__).with_name("media_sandbox.py")
        result = subprocess.run([sys.executable, "-I", str(decoder), "--decoder",
                                 "--decoder-executable", tool["path"], "--", *vector], stdin=input_stream,
                                stdout=output, stderr=diagnostic, check=False)
        if result.returncode != 0:
            diagnostic.seek(0)
            message = diagnostic.read(1024).decode("utf-8", errors="replace")
            raise ValueError(f"codec_failed:{result.returncode}:{message}")
        output.seek(0)
        data = output.read(MAX_CAPTURE + 1)
        if len(data) > MAX_CAPTURE:
            raise ValueError("metadata_too_large")
        return data


def dimensions(data):
    # Animated images can emit one record per frame. Use the first validated
    # pair, not a concatenation that turns several widths into one number.
    lines = data.splitlines()
    if not lines:
        raise ValueError("invalid_dimensions")

    fields = lines[0].split()
    if (len(fields) < 2
            or not re.fullmatch(rb"[1-9][0-9]{0,9}", fields[0])
            or not re.fullmatch(rb"[1-9][0-9]{0,9}", fields[1])):
        raise ValueError("invalid_dimensions")

    width, height = map(int, fields[:2])
    orientation = fields[2].lower().replace(b"-", b"").replace(b"_", b"") if len(fields) > 2 else b""
    if orientation in EXIF_ORIENTATIONS_THAT_SWAP_AXES:
        # EXIF orientations 5 through 8 rotate the image axes on display.
        width, height = height, width

    return width, height


def image_dimensions_allowed(width, height):
    return (width <= MAX_IMAGE_DIMENSION and height <= MAX_IMAGE_DIMENSION
            and width * height <= MAX_IMAGE_PIXELS)


def valid_hash(data, x_components, y_components):
    text = data.decode("ascii").strip()
    expected_flag = x_components - 1 + (y_components - 1) * 9
    if (len(text) != 4 + 2 * x_components * y_components
            or not text or text[0] != BASE83[expected_flag]
            or any(character not in BASE83 for character in text)):
        raise ValueError("invalid_blurhash")
    return text


def metadata(path, tools):
    information = os.lstat(path)
    if not stat.S_ISREG(information.st_mode):
        raise ValueError("invalid_input")
    with tempfile.TemporaryDirectory(prefix="uf-image-", dir="/tmp") as scratch:
        width, height = dimensions(command(
            tools["identify"], [*LIMITS, "-ping", "-format", "%w %h %[orientation]\n", path], scratch))
        result = {"width": width, "height": height, "blurhash": None}
        if not image_dimensions_allowed(width, height):
            raise ImageDimensionsExceeded("image_dimensions_exceeded")
        try:
            thumbnail = os.path.join(scratch, "thumbnail.gif")
            # Select one frame before conversion. The input is an exact
            # read-only grant; the output exists only in private tmpfs.
            command(tools.get("convert"), [*LIMITS, path + "[0]", "-auto-orient", "-quantize", "YUV",
                    "+dither", "-colors", "256", "-thumbnail", "20x20", thumbnail], scratch)
            with open(thumbnail, "rb") as image:
                header = image.read(10)
            if len(header) != 10 or header[:6] not in (b"GIF87a", b"GIF89a"):
                raise ValueError("invalid_thumbnail")
            small_width, small_height = struct.unpack("<HH", header[6:])
            if not (1 <= small_width <= 20 and 1 <= small_height <= 20):
                raise ValueError("invalid_thumbnail_dimensions")
            maximum = max(small_width, small_height)
            x_components = max(int(small_width * 5 / maximum + 0.5), 1)
            y_components = max(int(small_height * 5 / maximum + 0.5), 1)
            encoded = command(tools.get("encoder"),
                              [str(x_components), str(y_components), thumbnail], scratch)
            result["blurhash"] = valid_hash(encoded, x_components, y_components)
        except (OSError, ValueError, KeyError, UnicodeError) as error:
            # Blurhash is optional. Retain valid dimensions when the encoder
            # is absent or cannot decode this image, including grayscale GIFs.
            result["blurhash_error"] = str(error)[:80]
        return result


def main():
    try:
        if len(sys.argv) != 3:
            raise ValueError("invalid_arguments")
        result = metadata(sys.argv[1], json.loads(sys.argv[2]))
    except ImageDimensionsExceeded as error:
        result = {"error": "image_dimensions_exceeded", "detail": str(error)[:1024]}
    except (OSError, ValueError, KeyError, TypeError) as error:
        result = {"error": "image_metadata_failed", "detail": str(error)[:1024]}
    print(json.dumps(result, separators=(",", ":")))


if __name__ == "__main__":
    main()

# end of media_image.py
