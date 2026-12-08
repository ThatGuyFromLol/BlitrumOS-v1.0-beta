#!/usr/bin/env python3
"""Generate small deterministic media files for the Blitrum TGFS demo disk."""

import math
import os
import struct
import sys
import wave


def write_text_files(output_dir):
    files = {
        "README.TXT": (
            "BLITRUM DESKTOP TEST FILES\r\n"
            "Use the TGFS file browser to open each sample.\r\n"
            "COLOR.BMP is a 24-bit Windows bitmap.\r\n"
            "TONE440.WAV and TONE880.WAV are mono 8-bit PCM tones.\r\n"
            "DEMO.BMV is an uncompressed Blitrum animation test.\r\n"
        ),
        "NOTES.TXT": (
            "FILE MANAGER TEST\r\n"
            "This file is stored on the TGFS data disk.\r\n"
            "Use W/S to select files, Enter to open, Esc to return.\r\n"
            "Use N/R/D or the buttons to create, rename, and delete files.\r\n"
        ),
    }

    for name, text in files.items():
        with open(os.path.join(output_dir, name), "wb") as target:
            target.write(text.encode("ascii"))


def write_bmp(output_dir):
    width = 160
    height = 96
    row_size = (width * 3 + 3) & ~3
    image_size = row_size * height
    pixel_offset = 54
    file_size = pixel_offset + image_size
    header = b"BM" + struct.pack(
        "<IHHI", file_size, 0, 0, pixel_offset
    )
    dib = struct.pack(
        "<IIIHHIIIIII",
        40,
        width,
        height,
        1,
        24,
        0,
        image_size,
        2835,
        2835,
        0,
        0,
    )

    bars = [
        (255, 48, 48),
        (255, 160, 32),
        (240, 240, 40),
        (40, 220, 80),
        (40, 200, 240),
        (64, 96, 255),
        (200, 64, 240),
        (240, 240, 240),
    ]
    pixels = bytearray()
    for y in range(height - 1, -1, -1):
        row = bytearray()
        for x in range(width):
            red, green, blue = bars[min(x * len(bars) // width, len(bars) - 1)]
            if 12 <= x < 42 and 12 <= y < 42:
                red, green, blue = 24, 32, 48
            row.extend((blue, green, red))
        row.extend(b"\0" * (row_size - len(row)))
        pixels.extend(row)

    with open(os.path.join(output_dir, "COLOR.BMP"), "wb") as target:
        target.write(header)
        target.write(dib)
        target.write(pixels)


def write_tone(output_dir, frequency):
    sample_rate = 8000
    sample_count = sample_rate // 2
    samples = bytearray(
        max(
            0,
            min(
                255,
                int(
                    128
                    + 112
                    * math.sin(2 * math.pi * frequency * index / sample_rate)
                ),
            ),
        )
        for index in range(sample_count)
    )

    path = os.path.join(output_dir, "TONE%d.WAV" % frequency)
    with wave.open(path, "wb") as target:
        target.setnchannels(1)
        target.setsampwidth(1)
        target.setframerate(sample_rate)
        target.writeframes(samples)


def rgb565(red, green, blue):
    return ((red >> 3) << 11) | ((green >> 2) << 5) | (blue >> 3)


def write_bmv(output_dir):
    width = 96
    height = 64
    fps = 4
    frame_count = 8
    data = bytearray(b"BLITMV1\0")
    data.extend(struct.pack("<HHHH", width, height, fps, frame_count))

    for frame in range(frame_count):
        pixels = bytearray()
        square_x = (frame * 11) % (width - 16)
        square_y = 20 + (frame % 3) * 6
        for y in range(height):
            for x in range(width):
                if square_x <= x < square_x + 16 and square_y <= y < square_y + 16:
                    color = rgb565(255, 240, 64)
                elif x < width // 3:
                    color = rgb565(40, 120 + frame * 12, 220)
                elif x < (width * 2) // 3:
                    color = rgb565(32, 180, 96 + frame * 8)
                else:
                    color = rgb565(180 + frame * 8, 48, 80)
                pixels.extend(struct.pack("<H", color))
        data.extend(pixels)

    with open(os.path.join(output_dir, "DEMO.BMV"), "wb") as target:
        target.write(data)


def main():
    if len(sys.argv) != 2:
        raise SystemExit("usage: create_sample_media.py OUTPUT_DIRECTORY")

    output_dir = sys.argv[1]
    os.makedirs(output_dir, exist_ok=True)
    write_text_files(output_dir)
    write_bmp(output_dir)
    write_tone(output_dir, 440)
    write_tone(output_dir, 880)
    write_bmv(output_dir)


if __name__ == "__main__":
    main()
