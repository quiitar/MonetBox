#!/usr/bin/env python3
"""Render MonetBox's original SVG into launcher and notification asset paths.

Development-only dependencies: Inkscape CLI and Pillow. Does not run Flutter,
rewrite manifests, touch QS icons, or change package identity.
"""

from pathlib import Path
from tempfile import TemporaryDirectory
import subprocess
import argparse
import os
import xml.etree.ElementTree as ET

from PIL import Image

BRANDING = Path(__file__).resolve().parent
APP = BRANDING.parents[1] / "app"
SVG = BRANDING / "monetbox.svg"
ASSETS = APP / "assets" / "icons"
ANDROID = APP / "android" / "app" / "src" / "main" / "res"
NS = "{http://www.w3.org/2000/svg}"
ET.register_namespace("", NS[1:-1])


def vector_variant(name, destination):
    root = ET.parse(SVG).getroot()
    background = root.find(f"{NS}rect[@id='background']")
    mark = root.find(f"{NS}g[@id='mark']")
    assert background is not None and mark is not None
    if name in {"legacy", "opaque"}:
        root.set("viewBox", "18 18 72 72")
        background.attrib.update(x="18", y="18", width="72", height="72")
        if name == "legacy":
            background.set("rx", "17")
    elif name == "background":
        root.remove(mark)
    elif name in {"foreground", "monochrome", "notification"}:
        root.remove(background)
        if name in {"monochrome", "notification"}:
            mark.set("fill", "#FFFFFF")
            mark.find(f"{NS}path").set("stroke", "#FFFFFF")
        if name == "notification":
            # The adaptive 108dp layer includes extra padding for masking.
            # Center the same open-terminal M in a 24dp notification canvas.
            root.set("viewBox", "22 22 64 64")
    ET.ElementTree(root).write(destination, encoding="utf-8", xml_declaration=True)


def save(image, path, size, opaque=False):
    path.parent.mkdir(parents=True, exist_ok=True)
    image = image.resize((size, size), Image.Resampling.LANCZOS)
    if opaque:
        image = image.convert("RGB")
    image.save(path, format="PNG", optimize=True)


DENSITIES = (("mdpi", 1), ("hdpi", 1.5), ("xhdpi", 2),
             ("xxhdpi", 3), ("xxxhdpi", 4))


def save_notifications(image):
    # Android tints this alpha silhouette; an opaque launcher background would
    # appear as a solid square in the status bar.
    for density, multiplier in DENSITIES:
        size = int(24 * multiplier)
        alpha = image.getchannel("A").resize((size, size), Image.Resampling.LANCZOS)
        # Suppress near-transparent Lanczos ringing at the canvas edge.
        alpha = alpha.point(lambda value: value if value >= 8 else 0)
        icon = Image.new("RGBA", (size, size), (255, 255, 255, 0))
        icon.putalpha(alpha)
        icon.save(ANDROID / f"drawable-{density}" / "ic_monetbox_notification.png",
                  format="PNG", optimize=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--notification-only", action="store_true", help="regenerate only the Android notification mark")
    args = parser.parse_args()
    with TemporaryDirectory() as work:
        work = Path(work)
        env = os.environ.copy()
        env['XDG_CONFIG_HOME'] = str(work / 'config')
        env['XDG_CACHE_HOME'] = str(work / 'cache')
        images = {}
        variants = ("notification",) if args.notification_only else ("legacy", "opaque", "background", "foreground", "monochrome", "maskable", "notification")
        for name in variants:
            source = work / f"{name}.svg"
            target = work / f"{name}.png"
            vector_variant(name, source)
            subprocess.run([
                "inkscape", str(source), "--export-type=png", f"--export-filename={target}",
                "--export-width=1024", "--export-height=1024",
            ], check=True, stdout=subprocess.DEVNULL, env=env)
            with Image.open(target) as rendered:
                images[name] = rendered.convert("RGBA")

        save_notifications(images["notification"])
        if args.notification_only:
            return

        save(images["legacy"], ASSETS / "app_icon.png", 1024)
        save(images["legacy"], BRANDING / "monetbox-icon.png", 512)
        save(images["opaque"], ASSETS / "app_icon_ios.png", 1024, opaque=True)
        for layer in ("background", "foreground", "monochrome"):
            save(images[layer], ASSETS / f"ic_launcher_{layer}.png", 1024)

        # 48dp legacy and 108dp adaptive layers in every Android density.
        for density, multiplier in DENSITIES:
            save(images["legacy"], ANDROID / f"mipmap-{density}" / "ic_launcher.png", int(48 * multiplier))
            for layer in ("background", "foreground", "monochrome"):
                save(images[layer], ANDROID / f"drawable-{density}" / f"ic_launcher_{layer}.png",
                     int(108 * multiplier))

        # Preserve the platform-specific filenames/dimensions in Flutter's
        # existing asset catalogs. iOS files are opaque (OS applies its mask).
        ios = APP / "ios/Runner/Assets.xcassets/AppIcon.appiconset"
        mac = APP / "macos/Runner/Assets.xcassets/AppIcon.appiconset"
        for folder, variant, opaque in ((ios, "opaque", True), (mac, "legacy", False)):
            for path in sorted(folder.glob("*.png")):
                with Image.open(path) as old:
                    size = old.width
                    assert old.height == size, path
                save(images[variant], path, size, opaque=opaque)

        web = APP / "web"
        for size in (192, 512):
            save(images["legacy"], web / "icons" / f"Icon-{size}.png", size)
            save(images["maskable"], web / "icons" / f"Icon-maskable-{size}.png", size, opaque=True)
        save(images["legacy"], web / "favicon.png", 16)
        images["legacy"].save(APP / "windows/runner/resources/app_icon.ico", format="ICO",
                              sizes=[(n, n) for n in (16, 24, 32, 48, 64, 128, 256)])


if __name__ == "__main__":
    main()
