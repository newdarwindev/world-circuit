from __future__ import annotations

import io
from pathlib import Path
import unittest

from PIL import Image

from stage_room import Studio, _encode_rgb_png

ROOT = Path(__file__).resolve().parents[3]
FILMSTAGE = ROOT / "native/evidence"
CAM_A = FILMSTAGE / "arenas02/camera-tag-controls.png"
CAM_A_MOVED = FILMSTAGE / "arenas02/camera-tag-started.png"
CAM_B = FILMSTAGE / "arenas01/windowball-controls.png"
CAM_B_MOVED = FILMSTAGE / "arenas01/windowball-started.png"


def image(data: bytes) -> Image.Image:
    return Image.open(io.BytesIO(data)).convert("RGB")


def differs(a: Image.Image, b: Image.Image, box: tuple[int, int, int, int]) -> int:
    ap, bp = a.crop(box).tobytes(), b.crop(box).tobytes()
    return sum(x != y for x, y in zip(ap, bp))


class StageRoomTests(unittest.TestCase):
    def test_two_actual_game_frames_independent_motion_and_slates(self):
        a0, a1 = CAM_A.read_bytes(), CAM_A_MOVED.read_bytes()
        b0, b1 = CAM_B.read_bytes(), CAM_B_MOVED.read_bytes()
        with Studio() as studio:
            base = image(studio.compose(a0, b0))
            a_moved = image(studio.compose(a1, b0))
            b_moved = image(studio.compose(a0, b1))
            slate_a = image(studio.compose(None, b0))
            slate_b = image(studio.compose(a0, None))

        self.assertEqual(base.size, (640, 480))
        self.assertGreater(differs(base, a_moved, (70, 115, 205, 190)), 500)
        self.assertEqual(differs(base, a_moved, (430, 115, 560, 190)), 0)
        self.assertGreater(differs(base, b_moved, (430, 115, 560, 190)), 500)
        self.assertEqual(differs(base, b_moved, (70, 115, 205, 190)), 0)

        # Only the selected missing source is replaced by its source-specific slate.
        self.assertEqual(slate_a.getpixel((476, 176)), base.getpixel((476, 176)))
        self.assertEqual(slate_b.getpixel((162, 176)), base.getpixel((162, 176)))
        self.assertEqual(slate_a.getpixel((162, 176)), (16, 32, 47))
        self.assertEqual(slate_b.getpixel((476, 176)), (31, 19, 43))

    def test_upstream_geometry_foreground_and_aspect_crop(self):
        # 16:9 source with narrow red/blue edge bars. The 192x132 TV viewport
        # crops both bars when fitting by height, leaving its left sample green.
        width, height = 480, 270
        pixels = bytearray(width * height * 3)
        for y in range(height):
            for x in range(width):
                color = (220, 20, 30) if x < 20 else (20, 210, 40) if x >= width - 20 else (30, 180, 50)
                offset = (y * width + x) * 3
                pixels[offset:offset + 3] = bytes(color)
        patterned = _encode_rgb_png(width, height, bytes(pixels))
        with Studio() as studio:
            composed = image(studio.compose(patterned, None))

        self.assertEqual(composed.getpixel((40, 160)), (40, 34, 55))  # synthetic room
        self.assertEqual(composed.getpixel((62, 160)), (128, 92, 52))  # pinned bezel
        self.assertEqual(composed.getpixel((75, 160)), (30, 180, 50))  # cropped source edge
        self.assertEqual(composed.getpixel((245, 215)), (244, 228, 212))  # keyed foreground
        self.assertEqual(composed.getpixel((405, 215)), (244, 228, 212))

    def test_rejects_oversize_dimensions_and_non_png(self):
        with Studio() as studio:
            with self.assertRaises(ValueError):
                studio.compose(b"not a png", None)
            too_wide = _encode_rgb_png(1921, 1, bytes((1, 2, 3)) * 1921)
            with self.assertRaises(ValueError):
                studio.compose(too_wide, None)


if __name__ == "__main__":
    unittest.main()
