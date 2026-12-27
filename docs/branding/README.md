# MonetBox launcher identity

![MonetBox launcher preview](monetbox-icon.png)

The mark is an original routing monogram: one continuous rounded **M** with two
open terminal nodes. The shape stays readable at small launcher sizes and its
identity is independent of color. The default launcher uses a flat espresso
field (`#301A13`) and peach glyph (`#FFBDA5`); Android's themed-icon mode uses the
same silhouette, with the system supplying the colors.

[`monetbox.svg`](monetbox.svg) is the vector master and adaptive-layer 108×108
viewport. All visible mark pixels fit inside Android's central 66dp safe circle.
The legacy and iOS exports use the central 72dp viewport. iOS uses an opaque
field because the operating system applies its own corner mask; web maskable
icons retain the full-bleed 108dp field.

Regenerate asset PNGs from this source with Inkscape CLI and Pillow:

```sh
python3 docs/branding/generate_icons.py
```

The script updates launcher/catalog asset files, the adaptive monochrome layer,
and the notification glyph. Android 13+ themed-icon resources are declared in
`mipmap-anydpi-v26/ic_launcher.xml` and in the `flutter_launcher_icons` settings
in `app/pubspec.yaml`. Neither generation nor branding changes the Android application ID or the
quick-connect tile glyph. All notification builders use the same branded
`ic_monetbox_notification` small icon. It uses the original M silhouette and
open terminals, on a transparent 24dp canvas. Android supplies the monochrome
notification tint; the colored launcher artwork is not used as a small icon.
To regenerate only the notification assets and validate all density sizes and
notification-builder references:

```sh
python3 docs/branding/generate_icons.py --notification-only
python3 docs/branding/test_notification_icon.py
```

The independently created [ecosystem illustration](ecosystem.svg) is distributed under [AGPL-3.0-only](../../LICENSES/AGPL-3.0-only.txt). The launcher assets and inherited application code retain their existing terms.
