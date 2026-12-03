#!/usr/bin/env python3
"""Generate Steam library artwork for Plasticity from the user's own install.

Three styles, chosen with --style:

  colour  violet parallax haze (sampled from the icon), arcs, dust, vignette
  desat   monochrome logo, near-grey two-layer wash
  flat    monochrome logo, no gradient, faint white arcs

The icon is read from the app's own app.asar (512x512, crisp). If that is
missing, it falls back to the 256x256 DIB in the stub via wrestool.

Nothing vendor-branded is shipped: every image is composed on the machine that
has the app installed.
"""

import argparse
import glob
import io
import json
import math
import os
import random
import struct
import subprocess
import sys

from PIL import Image, ImageDraw, ImageFilter, ImageFont, ImageOps

FONT_BOLD = os.environ.get("PLASTICITY_FONT_BOLD", "")
FONT_MONO = os.environ.get("PLASTICITY_FONT_MONO", "")
WRESTOOL = os.environ.get("PLASTICITY_WRESTOOL", "wrestool")

HERE = os.path.dirname(os.path.abspath(__file__))


def die(msg):
    print(f"plasticity-steam-artwork: {msg}", file=sys.stderr)
    sys.exit(2)


# ---------------------------------------------------------------- icon sources

def icon_from_asar(path):
    """Read .webpack/renderer/img/icon.png out of an Electron asar archive."""
    try:
        with open(path, "rb") as f:
            head = f.read(16)
            if len(head) < 16:
                return None
            _, padded, _sz, jlen = struct.unpack("<IIII", head)
            f.seek(16)
            header = json.loads(f.read(jlen))
            node = header["files"][".webpack"]["files"]["renderer"]["files"]["img"]["files"]["icon.png"]
            offset, size = int(node["offset"]), int(node["size"])
            f.seek(8 + padded + offset)
            data = f.read(size)
        if not data.startswith(b"\x89PNG"):
            return None
        return Image.open(io.BytesIO(data)).convert("RGBA")
    except (OSError, KeyError, ValueError, json.JSONDecodeError):
        return None


def icon_from_dib(exe):
    """Extract the 256x256 RT_ICON from the stub and decode it as a DIB."""
    if not os.path.exists(exe):
        return None
    try:
        raw = subprocess.check_output(
            [WRESTOOL, "-x", "--raw", "-t", "3", "-n", "4", exe],
            stderr=subprocess.DEVNULL,
        )
    except (OSError, subprocess.CalledProcessError):
        return None
    if len(raw) < 40:
        return None
    width, height = struct.unpack("<ii", raw[4:12])
    height //= 2  # the mask convention doubles the height field
    if width <= 0 or height <= 0:
        return None
    data = bytearray(raw)
    struct.pack_into("<i", data, 8, height)
    pixels = bytes(data[40:40 + width * height * 4])
    img = Image.frombytes("RGBA", (width, height), pixels, "raw", "BGRA")
    return img.transpose(Image.FLIP_TOP_BOTTOM)


def load_icon(prefix):
    apps = sorted(
        glob.glob(os.path.join(prefix, "pfx/drive_c/Plasticity/app-*")),
        key=os.path.getmtime,
        reverse=True,
    )
    for app in apps:
        asar = os.path.join(app, "resources", "app.asar")
        if os.path.exists(asar):
            icon = icon_from_asar(asar)
            if icon is not None:
                return icon
    stub = os.path.join(prefix, "pfx/drive_c/Plasticity/Plasticity.exe")
    icon = icon_from_dib(stub)
    if icon is None:
        die("could not read the icon from app.asar or from the stub; is Plasticity installed in this prefix?")
    return icon


def monochrome(icon):
    r, g, b, a = icon.split()
    grey = ImageOps.grayscale(Image.merge("RGB", (r, g, b)))
    return Image.merge("RGBA", (grey, grey, grey, a))


# ------------------------------------------------------------------ primitives

def radial_alpha(diam, falloff=2.0):
    n = 512
    img = Image.new("L", (n, n), 0)
    px = img.load()
    c = (n - 1) / 2
    r = n / 2
    for y in range(n):
        for x in range(n):
            d = math.hypot(x - c, y - c) / r
            if d < 1:
                px[x, y] = int(255 * (1 - d) ** falloff)
    return img.resize((diam, diam), Image.BICUBIC)


def glow(diam, colour, opacity, falloff):
    a = radial_alpha(diam, falloff).point(lambda v: int(v * opacity))
    layer = Image.new("RGBA", (diam, diam), colour + (0,))
    layer.putalpha(a)
    return layer


def arc_layer(size, cx, cy, radii, colour, alpha, width, blur):
    w, h = size
    layer = Image.new("RGBA", size, (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    for r in radii:
        d.arc([cx - r, cy - r, cx + r, cy + r], 120, 330, fill=colour + (alpha,), width=width)
    return layer.filter(ImageFilter.GaussianBlur(blur))


def dust(size, count, area, colour, alpha, rmax, blur, seed):
    w, h = size
    rnd = random.Random(seed)
    layer = Image.new("RGBA", size, (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    x0, y0, x1, y1 = area
    for _ in range(max(1, count)):
        x = rnd.uniform(x0, x1)
        y = rnd.uniform(y0, y1)
        r = rnd.uniform(0.6, rmax)
        a = int(alpha * rnd.uniform(0.4, 1.0))
        d.ellipse([x - r, y - r, x + r, y + r], fill=colour + (a,))
    return layer.filter(ImageFilter.GaussianBlur(blur))


# ----------------------------------------------------------------- backgrounds

def background(style, size):
    w, h = size
    sx, sy = w / 3840, h / 1240
    s = min(sx, sy)

    base = {"colour": (10, 10, 13), "desat": (12, 12, 12), "flat": (16, 16, 16)}[style]
    img = Image.new("RGBA", size, base + (255,))

    if style == "colour":
        # Rooted under the icon: the light reads as coming from the logo itself.
        img.alpha_composite(glow(int(3200 * s), (85, 77, 203), 0.50, 2.2), (int(-1070 * sx), int(-620 * sy)))
        img.alpha_composite(glow(int(4800 * s), (58, 38, 100), 0.30, 2.4), (int(-1200 * sx), int(-1250 * sy)))
        img.alpha_composite(glow(int(4200 * s), (124, 147, 213), 0.14, 2.8), (int(1500 * sx), int(-1800 * sy)))
        img.alpha_composite(arc_layer(size, 4700 * sx, 780 * sy, [r * s for r in (1500, 1720, 1940, 2160)], (255, 255, 255), 10, 2, 7.0 * s))
        img.alpha_composite(arc_layer(size, 3900 * sx, 980 * sy, [r * s for r in (820, 1010, 1200)], (220, 235, 255), 9, 2, 3.0 * s))
        img.alpha_composite(arc_layer(size, 3450 * sx, 1080 * sy, [r * s for r in (420, 560, 700)], (104, 255, 33), 7, 1, 1.2 * s))
        area_factor = (w * h) / (3840 * 1240)
        img.alpha_composite(dust(size, int(70 * area_factor), (1000 * sx, 80 * sy, 3800 * sx, 1180 * sy), (200, 210, 255), 26, 1.6, 9.0 * s, 1))
        img.alpha_composite(dust(size, int(110 * area_factor), (900 * sx, 100 * sy, 3800 * sx, 1180 * sy), (220, 225, 240), 20, 1.1, 3.0 * s, 2))
        img.alpha_composite(dust(size, int(160 * area_factor), (800 * sx, 120 * sy, 3800 * sx, 1180 * sy), (240, 240, 245), 16, 0.8, 0.6, 3))
        vig = Image.new("L", size, 0)
        dv = ImageDraw.Draw(vig)
        dv.ellipse([-600 * sx, -500 * sy, w + 600 * sx, h + 500 * sy], fill=255)
        vig = vig.filter(ImageFilter.GaussianBlur(220 * s))
        dark = Image.new("RGBA", size, (0, 0, 0, 90))
        img = Image.composite(img, Image.alpha_composite(img, dark), vig)
    elif style == "desat":
        img.alpha_composite(glow(int(5200 * s), (60, 62, 70), 0.55, 2.4), (int(-2064 * sx), int(-1980 * sy)))
        img.alpha_composite(glow(int(5200 * s), (44, 45, 52), 0.40, 2.8), (int(-1800 * sx), int(-1620 * sy)))
        img.alpha_composite(arc_layer(size, 4300 * sx, 620 * sy, [r * s for r in (1000, 1180, 1360)], (255, 255, 255), 14, max(1, int(2 * s)), 0))
    else:  # flat
        img.alpha_composite(arc_layer(size, 4300 * sx, 620 * sy, [r * s for r in (1000, 1180, 1360)], (255, 255, 255), 14, max(1, int(2 * s)), 0))
    return img


# ---------------------------------------------------------------------- layouts

def font(path, size):
    return ImageFont.truetype(path, size)


def hero(icon, style):
    # The title is baked in at its original position. Steam's own logo overlay is
    # suppressed by the transparent logo asset, because that overlay is anchored
    # bottom-left at a fixed screen size and cannot be moved onto this layout.
    w, h = 3840, 1240
    img = background(style, (w, h))
    ic = icon.copy()
    ic.thumbnail((512, 512), Image.LANCZOS)
    img.alpha_composite(ic, (280, 364))
    d = ImageDraw.Draw(img)
    d.text((1000, 330), "Plasticity", font=font(FONT_BOLD, 320), fill=(242, 242, 242, 255), anchor="la")
    d.rectangle([0, 0, 14, h - 1], fill=(104, 255, 33, 255))
    d.rectangle([1004, 760, 1604, 770], fill=(104, 255, 33, 255))
    d.text((1004, 820), "SOLID  &  SURFACE  MODELING", font=font(FONT_MONO, 54), fill=(104, 255, 33, 255), anchor="la")
    d.text((1004, 910), "STEAM / PROTON / WIN32", font=font(FONT_MONO, 36), fill=(143, 143, 143, 255), anchor="la")
    f_badge = font(FONT_MONO, 28)
    bw = d.textbbox((0, 0), "UNOFFICIAL PACKAGING", font=f_badge)[2]
    d.text((w - bw - 80, 980), "UNOFFICIAL PACKAGING", font=f_badge, fill=(243, 101, 255, 255), anchor="la")
    return img.convert("RGB")


def portrait(icon, style):
    w, h = 600, 900
    img = background(style, (w, h))
    ic = icon.copy()
    ic.thumbnail((230, 230), Image.LANCZOS)
    img.alpha_composite(ic, ((w - ic.width) // 2, 70))
    d = ImageDraw.Draw(img)
    d.text((w // 2, 380), "Plasticity", font=font(FONT_BOLD, 72), fill=(242, 242, 242, 255), anchor="ma")
    d.rectangle([w // 2 - 50, 480, w // 2 + 50, 486], fill=(104, 255, 33, 255))
    d.text((w // 2, 520), "SOLID & SURFACE", font=font(FONT_MONO, 18), fill=(104, 255, 33, 255), anchor="ma")
    d.text((w // 2, 552), "MODELING", font=font(FONT_MONO, 18), fill=(104, 255, 33, 255), anchor="ma")
    d.text((w // 2, 600), "STEAM / PROTON / WIN32", font=font(FONT_MONO, 13), fill=(143, 143, 143, 255), anchor="ma")
    d.text((w // 2, h - 40), "UNOFFICIAL PACKAGING", font=font(FONT_MONO, 12), fill=(243, 101, 255, 255), anchor="ma")
    return img.convert("RGB")


def header(icon, style):
    w, h = 460, 215
    img = background(style, (w, h))
    ic = icon.copy()
    ic.thumbnail((96, 96), Image.LANCZOS)
    img.alpha_composite(ic, (22, (h - ic.height) // 2))
    d = ImageDraw.Draw(img)
    d.text((132, 74), "Plasticity", font=font(FONT_BOLD, 44), fill=(242, 242, 242, 255), anchor="la")
    d.text((134, 132), "SOLID & SURFACE MODELING", font=font(FONT_MONO, 11), fill=(104, 255, 33, 255), anchor="la")
    return img.convert("RGB")


def logo():
    # Fully transparent: Steam renders this layer over the hero at a fixed
    # bottom-left position, which would duplicate the baked-in title.
    return Image.new("RGBA", (760, 240), (0, 0, 0, 0))


def icon_image(icon):
    img = Image.new("RGBA", (256, 256), (0, 0, 0, 0))
    ic = icon.copy()
    ic.thumbnail((256, 256), Image.LANCZOS)
    img.alpha_composite(ic, ((256 - ic.width) // 2, (256 - ic.height) // 2))
    return img


# -------------------------------------------------------------------------- cli

def main():
    ap = argparse.ArgumentParser(
        prog="plasticity-steam-artwork",
        description="Write Steam library artwork for Plasticity, generated from the installed executable.",
    )
    ap.add_argument("--appid", help="Steam appid of the shortcut (default: basename of --prefix)")
    ap.add_argument("--prefix", help="compatdata/<appid> directory")
    ap.add_argument("--grid", help="Steam grid directory (default: first userdata profile)")
    ap.add_argument("--style", choices=["colour", "desat", "flat"], default="colour")
    ap.add_argument("--dry-run", action="store_true")
    args = ap.parse_args()

    compatdata = os.environ.get("STEAM_COMPATDATA", os.path.expanduser("~/.local/share/Steam/steamapps/compatdata"))
    prefix = args.prefix
    if not prefix:
        if not args.appid:
            die("pass --appid or --prefix")
        prefix = os.path.join(compatdata, args.appid)
    prefix = prefix.rstrip("/")
    if not os.path.isdir(os.path.join(prefix, "pfx")):
        die(f"not a prefix directory (no pfx/): {prefix}")
    appid = args.appid or os.path.basename(prefix)

    stub = os.path.join(prefix, "pfx/drive_c/Plasticity/Plasticity.exe")
    if not os.path.exists(stub):
        die(f"Plasticity.exe (stub) not found: {stub}")

    grid = args.grid
    if not grid:
        userdata = sorted(glob.glob(os.path.expanduser("~/.steam/steam/userdata/*/")))
        if not userdata:
            die("no Steam userdata directory found; pass --grid")
        grid = os.path.join(userdata[0], "config/grid")
    grid = grid.rstrip("/")

    names = [f"{appid}_icon.png", f"{appid}_hero.png", f"{appid}_logo.png", f"{appid}p.png", f"{appid}.png"]
    if args.dry_run:
        print(f"appid:  {appid}")
        print(f"prefix: {prefix}")
        print(f"grid:   {grid}")
        print(f"style:  {args.style}")
        print("would write:")
        for n in names:
            print(f"  {grid}/{n}")
        return

    os.makedirs(grid, exist_ok=True)

    icon = load_icon(prefix)
    mono = monochrome(icon)
    use = icon if args.style == "colour" else mono

    outputs = {
        f"{appid}_icon.png": icon_image(use),
        f"{appid}_hero.png": hero(use, args.style),
        f"{appid}_logo.png": logo(),
        f"{appid}p.png": portrait(use, args.style),
        f"{appid}.png": header(use, args.style),
    }
    for name, img in outputs.items():
        img.save(os.path.join(grid, name))

    print(f"wrote {args.style} artwork for appid {appid} into {grid}:")
    for n in names:
        print(f"  {n}")
    print("Restart Steam to pick it up.")


if __name__ == "__main__":
    main()
