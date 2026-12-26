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

The script updates only existing launcher/catalog asset files and the new
monochrome layer. Android 13+ themed-icon resources are declared in
`mipmap-anydpi-v26/ic_launcher.xml` and in the `flutter_launcher_icons` settings
in `app/pubspec.yaml`. Neither generation nor branding changes the Android
application ID or any service/notification/quick-connect glyphs.
