"""Offline, validated compositor for approved MonetBox Resonance artwork.

Calendar and release-sequence selection belong to the publisher. This module
only renders an explicit ordinary position or explicit holiday theme.
"""
from __future__ import annotations

import argparse
import hashlib
from io import BytesIO
import json
import os
from pathlib import Path
import re
import tempfile
import warnings

if __package__:
    from .banner import TAG, generate_banner
else:
    from banner import TAG, generate_banner

ROOT = Path(__file__).resolve().parents[2]
DEFAULT_ART = ROOT / "scripts/telegram_release/resonance_art"
DEFAULT_HOLIDAY_ART = ROOT / "scripts/telegram_release/resonance_holiday_art"
SIZE = (1200, 630)
SCALE = 2
ART_COUNT = 21
MAX_ART_BYTES = 5 * 1024**2
MAX_MANIFEST_BYTES = 64 * 1024
HOLIDAY_ROUNDS = (
    ("new-year", "christmas", "lunar-new-year", "valentine"),
    ("spring", "easter", "april-fools", "halloween"),
)
COLOR_FIELDS = ("ink", "accent", "muted", "badge_fill", "badge_ink", "rule", "footer_rule")
COMMON_FIELDS = {"name", "filename", "side", "sha256", "size_bytes", *COLOR_FIELDS}
HEX_COLOR = re.compile(r"#[0-9A-Fa-f]{6}\Z")
DIGEST = re.compile(r"[0-9a-f]{64}\Z")


def _index(index: int) -> int:
    if type(index) is not int or index < 0:
        raise ValueError("Resonance index must be a non-negative integer")
    return index % ART_COUNT


def _validate_tag(tag: str) -> None:
    if not isinstance(tag, str) or not TAG.fullmatch(tag) or len(tag) > 24:
        raise ValueError("Expected canonical stable release tag")


def _read_bounded(path: Path, limit: int) -> bytes:
    if path.is_symlink() or path.parent.is_symlink() or not path.is_file():
        raise ValueError("Artwork file is unavailable")
    with path.open("rb") as file:
        raw = file.read(limit + 1)
    if not raw or len(raw) > limit:
        raise ValueError("Artwork file has invalid size")
    return raw


def _check_metadata(meta: dict, *, expected_position=None, expected_theme=None) -> None:
    if type(meta) is not dict:
        raise ValueError("Invalid artwork metadata")
    if (expected_position is None) == (expected_theme is None):
        raise ValueError("Artwork metadata must identify one position or holiday")
    key = "position" if expected_position is not None else "theme"
    if set(meta) != COMMON_FIELDS | {key}:
        raise ValueError("Invalid artwork metadata fields")
    if (type(meta["name"]) is not str or not meta["name"].strip() or len(meta["name"]) > 64
            or meta["side"] not in ("left", "right")
            or type(meta["size_bytes"]) is not int or not 0 < meta["size_bytes"] <= MAX_ART_BYTES
            or type(meta["sha256"]) is not str or not DIGEST.fullmatch(meta["sha256"])
            or any(type(meta[color]) is not str or not HEX_COLOR.fullmatch(meta[color]) for color in COLOR_FIELDS)):
        raise ValueError("Invalid artwork metadata values")
    filename = meta["filename"]
    if type(filename) is not str or Path(filename).name != filename:
        raise ValueError("Invalid artwork filename")
    if expected_position is not None:
        if (type(meta["position"]) is not int or meta["position"] != expected_position
                or not re.fullmatch(rf"{expected_position:02d}-[a-z][a-z0-9-]*\.jpg", filename)):
            raise ValueError("Artwork position or filename mismatch")
    elif meta["theme"] != expected_theme or filename not in (f"{expected_theme}.jpg", f"resonance-{expected_theme}.jpg"):
        raise ValueError("Holiday artwork theme or filename mismatch")


def _unique_object(pairs):
    out = dict(pairs)
    if len(out) != len(pairs):
        raise ValueError("Duplicate artwork metadata key")
    return out


def _read_manifest(path: Path) -> list:
    try:
        data = json.loads(_read_bounded(path, MAX_MANIFEST_BYTES).decode("utf-8"), object_pairs_hook=_unique_object)
    except (OSError, UnicodeError, ValueError, TypeError):
        raise ValueError("Artwork manifest is unavailable or malformed") from None
    if type(data) is not list:
        raise ValueError("Artwork manifest must be a list")
    return data


def artwork(index: int, *, art_dir: Path | str | None = None) -> dict:
    index = _index(index)
    directory = Path(art_dir) if art_dir is not None else DEFAULT_ART
    round_number = index // 7 + 1
    entries = _read_manifest(directory / f"round-{round_number}.json")
    if len(entries) != 7:
        raise ValueError("Ordinary artwork manifest must contain exactly seven entries")
    for i, meta in enumerate(entries, (round_number - 1) * 7 + 1):
        _check_metadata(meta, expected_position=i)
    return entries[index % 7]


def holiday_artwork(theme: str, *, art_dir: Path | str | None = None) -> dict:
    directory = Path(art_dir) if art_dir is not None else DEFAULT_HOLIDAY_ART
    for number, themes in enumerate(HOLIDAY_ROUNDS, 1):
        if theme in themes:
            entries = _read_manifest(directory / f"holidays-{number}.json")
            if len(entries) != len(themes) or any(type(meta) is not dict for meta in entries):
                raise ValueError("Holiday artwork manifest has invalid entries")
            keys = [meta.get("theme") for meta in entries]
            if any(type(key) is not str for key in keys) or set(keys) != set(themes) or len(set(keys)) != len(keys):
                raise ValueError("Holiday artwork manifest has invalid theme set")
            for meta in entries:
                _check_metadata(meta, expected_theme=meta["theme"])
            return next(meta for meta in entries if meta["theme"] == theme)
    raise ValueError("Unknown holiday artwork theme")


def _load_art(background: Path, metadata: dict):
    from PIL import Image

    if background.name != metadata["filename"]:
        raise ValueError("Artwork basename does not match manifest")
    data = _read_bounded(background, MAX_ART_BYTES)
    if len(data) != metadata["size_bytes"] or hashlib.sha256(data).hexdigest() != metadata["sha256"]:
        raise ValueError("Artwork bytes do not match manifest")
    with Image.open(BytesIO(data)) as check:
        if check.format != "JPEG" or check.size != SIZE or check.mode != "RGB":
            raise ValueError("Artwork must be a 1200×630 RGB JPEG")
        check.verify()
    with Image.open(BytesIO(data)) as image:
        image.load()
        return image.copy()


def _same_path(output: Path, source: Path) -> bool:
    if output.resolve() == source.resolve():
        return True
    try:
        return output.samefile(source)
    except OSError:
        return False


def render_card(tag: str, output: Path | str, background: Path | str, metadata: dict, font_dir: Path | str) -> Path:
    """Render exact approved dynamic typography over validated, text-free art."""
    from PIL import Image, ImageDraw, ImageFont

    _validate_tag(tag)
    if type(metadata) is not dict:
        raise ValueError("Invalid artwork metadata")
    if "position" in metadata:
        position = metadata["position"]
        if type(position) is not int or not 1 <= position <= ART_COUNT:
            raise ValueError("Invalid artwork position")
        _check_metadata(metadata, expected_position=position)
    elif "theme" in metadata:
        theme = metadata["theme"]
        if not any(theme in group for group in HOLIDAY_ROUNDS):
            raise ValueError("Unknown holiday artwork theme")
        _check_metadata(metadata, expected_theme=theme)
    else:
        raise ValueError("Artwork metadata has neither position nor theme")
    output, background, font_dir = Path(output), Path(background), Path(font_dir)
    if any(_same_path(output, source) for source in (background, font_dir / "Onest-Bold.ttf", font_dir / "Onest-Medium.ttf")):
        raise ValueError("Output must not overwrite artwork or font")
    art = _load_art(background, metadata)
    width, height = SIZE
    overlay = Image.new("RGBA", (width * SCALE, height * SCALE))
    draw = ImageDraw.Draw(overlay)

    def font(size, weight="Bold"):
        return ImageFont.truetype(str(font_dir / f"Onest-{weight}.ttf"), max(1, round(size * SCALE)))

    def ink(text, x, y, size, color, weight="Bold", max_width=None):
        f = font(size, weight)
        bounds = draw.textbbox((0, 0), text, font=f)
        while max_width is not None and bounds[2] - bounds[0] > max_width * SCALE and size > 1:
            size *= .97
            f = font(size, weight)
            bounds = draw.textbbox((0, 0), text, font=f)
        draw.text((round(x * SCALE - bounds[0]), round(y * SCALE - bounds[1])), text, font=f, fill=color)

    def line(x0, y0, x1, y1, color):
        draw.line(tuple(round(v * SCALE) for v in (x0, y0, x1, y1)), fill=color, width=2 * SCALE)

    def badge(x, y):
        f = font(31)
        bounds = draw.textbbox((0, 0), "STABLE", font=f)
        pill_height = 59
        pill_width = (bounds[2] - bounds[0]) / SCALE + 52
        draw.rounded_rectangle(tuple(round(v * SCALE) for v in (x, y, x + pill_width, y + pill_height)),
                               radius=round(pill_height * SCALE / 2), fill=metadata["badge_fill"])
        ink("STABLE", x + 26, y + (pill_height - (bounds[3] - bounds[1]) / SCALE) / 2,
            31, metadata["badge_ink"])
        return pill_width

    # Position 1 matches the accepted Resonance reference's optical grid.
    if metadata["side"] == "left":
        ink("MonetBox", 64, 51, 58, metadata["ink"], max_width=550)
        ink("ANDROID  /  VPN CLIENT", 66, 121, 22, metadata["muted"], "Medium", 550)
        line(68, 182, 214, 182, metadata["rule"])
        ink(tag[1:], 61, 212, 159, metadata["accent"], max_width=519)
        pill_width = badge(66, 424)
        ink("RELEASE", 66 + pill_width + 22, 440, 29, metadata["ink"], "Medium", 270)
        line(67, 538, 564, 538, metadata["footer_rule"])
        ink("GITHUB  ·  OTA", 68, 560, 22, metadata["muted"], "Medium", 500)
    else:
        ink("MonetBox", 647, 61, 56, metadata["ink"], max_width=488)
        ink("ANDROID  /  VPN CLIENT", 650, 130, 22, metadata["muted"], "Medium", 485)
        line(651, 182, 1123, 182, metadata["rule"])
        ink(tag[1:], 641, 221, 150, metadata["accent"], max_width=490)
        pill_width = badge(647, 424)
        ink("RELEASE", 647 + pill_width + 21, 440, 29, metadata["ink"], "Medium", 240)
        line(648, 538, 1122, 538, metadata["footer_rule"])
        ink("GITHUB  ·  OTA", 650, 560, 22, metadata["muted"], "Medium", 470)
    poster = Image.alpha_composite(art.convert("RGBA"), overlay.resize(SIZE, Image.Resampling.LANCZOS)).convert("RGB")
    output.parent.mkdir(parents=True, exist_ok=True)
    temp = None
    try:
        with tempfile.NamedTemporaryFile(dir=output.parent, suffix=".png", delete=False) as file:
            temp = Path(file.name)
        poster.save(temp, format="PNG")
        os.replace(temp, output)
    finally:
        if temp is not None:
            temp.unlink(missing_ok=True)
    return output


def _guard_output(root: Path, output: Path, directory: Path) -> None:
    assets = root / "app/assets"
    reserved = (directory, root / "scripts/telegram_release/resonance_art", root / "scripts/telegram_release/resonance_holiday_art")
    if (any(output.resolve().is_relative_to(path.resolve()) for path in reserved)
            or any(_same_path(output, path) for path in (assets / "icons/app_icon.png", assets / "fonts/Onest-Bold.ttf", assets / "fonts/Onest-Medium.ttf"))):
        raise ValueError("Output must not overwrite artwork or original branded assets")
    # Path containment alone misses hard-link aliases outside an artwork folder.
    # Protect them before an optional renderer failure could enter stock fallback.
    for path in reserved:
        try:
            entries = tuple(path.iterdir()) if path.is_dir() else ()
        except OSError:
            continue
        if any(source.is_file() and _same_path(output, source) for source in entries):
            raise ValueError("Output must not overwrite artwork through a file alias")


def generate_resonance_banner(tag: str, output: Path | str, index: int, *, root: Path | str = ROOT,
                              art_dir: Path | str | None = None, fallback_to_default: bool = True) -> Path:
    """Render a zero-based sequence index, wrapping after three rounds of seven."""
    _validate_tag(tag)
    _index(index)
    root, output = Path(root), Path(output)
    directory = Path(art_dir) if art_dir is not None else root / "scripts/telegram_release/resonance_art"
    _guard_output(root, output, directory)
    try:
        meta = artwork(index, art_dir=directory)
        return render_card(tag, output, directory / meta["filename"], meta, root / "app/assets/fonts")
    except Exception:
        if not fallback_to_default:
            raise
        warnings.warn("Resonance artwork unavailable; using the original MonetBox banner.", RuntimeWarning, stacklevel=2)
        generate_banner(tag, output, root=root)
        return output


def generate_resonance_holiday_banner(tag: str, output: Path | str, theme: str, *, root: Path | str = ROOT,
                                      art_dir: Path | str | None = None, fallback_to_default: bool = True) -> Path:
    """Render an explicitly selected holiday, never consuming an ordinary index."""
    _validate_tag(tag)
    if not any(theme in group for group in HOLIDAY_ROUNDS):
        raise ValueError("Unknown holiday artwork theme")
    root, output = Path(root), Path(output)
    directory = Path(art_dir) if art_dir is not None else root / "scripts/telegram_release/resonance_holiday_art"
    _guard_output(root, output, directory)
    try:
        meta = holiday_artwork(theme, art_dir=directory)
        return render_card(tag, output, directory / meta["filename"], meta, root / "app/assets/fonts")
    except Exception:
        if not fallback_to_default:
            raise
        warnings.warn("Resonance holiday artwork unavailable; using the original MonetBox banner.", RuntimeWarning, stacklevel=2)
        generate_banner(tag, output, root=root)
        return output


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--tag", required=True)
    parser.add_argument("--output", type=Path, required=True)
    selector = parser.add_mutually_exclusive_group(required=True)
    selector.add_argument("--index", type=int)
    selector.add_argument("--theme", choices=[theme for group in HOLIDAY_ROUNDS for theme in group])
    parser.add_argument("--strict-artwork", action="store_true")
    args = parser.parse_args()
    try:
        if args.index is not None:
            generate_resonance_banner(args.tag, args.output, args.index, fallback_to_default=not args.strict_artwork)
        else:
            generate_resonance_holiday_banner(args.tag, args.output, args.theme, fallback_to_default=not args.strict_artwork)
    except (OSError, ValueError) as error:
        parser.exit(1, f"Banner rendering failed: {error}\n")


if __name__ == "__main__":
    main()
