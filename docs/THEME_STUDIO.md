# Theme Studio (development preview)

**English** · [Русский](THEME_STUDIO.ru.md) · [简体中文](THEME_STUDIO.zh-CN.md)

This guide describes the Theme Studio in development. It is not available in the current stable APK; the instructions below apply to development builds that include the Studio. The ordinary MonetBox appearance remains available without downloading a theme or enabling extra feedback.

## Design your own appearance

1. Open **Settings → Appearance → Theme Studio**. Create a theme using the standard appearance as a starting point or import a `.monettheme` file.
2. Edit light, dark and AMOLED variants, seed or device colours, semantic colours, wallpaper and card opacity. Tune shape, spacing, font, emphasis, navigation dock, connection button and motion for supported components. Some visual labels and ordinary action aliases are editable; truthful connection status, security prompts and other critical labels are not.
3. Preview a simulated Home, Servers or Settings screen, compare with the original, and replay supported motion. This does not start a VPN connection or change the applied theme.
4. **Save** stores a revision in your theme library. **Apply** changes the appearance for the active workspace. Switch back to the standard appearance from the library at any time.

The preview and the applied interface respect accessibility, text size, contrast and system reduced-motion settings. Decorative spacing, opacity or aliases may be adjusted when necessary to keep content readable and controls reachable.

## Personal sound and vibration

Open the **Feedback** editor inside a theme. Start from a preset, edit theme defaults, then refine a category or an individual action. Sound and vibration inherit independently: an action override takes priority over its category, then the theme defaults, then its actual app baseline. Select **Off** to explicitly silence an axis, or **Inherit** to remove that particular override. Presets update the defaults; existing category and action overrides remain intact.

You can select a system cue, one of four short built-in sounds, or import your own short PCM WAV file (20–500 ms after normalization). Adjust relative sound volume, choose a vibration preset or design a bounded pulse pattern with duration, strength and pauses. The supported action list includes navigation, VPN button, subscriptions, settings and Studio actions; items marked preview-only do not drive live actions yet. Automatic VPN connection outcomes use the existing system feedback until they can be reliably attributed to a manual action.

Use **Play sound**, **Vibrate** or **Try both** to audition a draft explicitly. Importing audio, animating the visual specimen, and editing a slider never automatically play the proposed sound.

## Local approval and quick mute

Saving or applying a theme does **not** approve its feedback. Review the exact applied revision and deliberately enable theme feedback. In the Theme Studio library, choose **Manage local feedback** to disable the active theme's feedback or independently allow sound and vibration on this device. Approval is local and tied to the applied revision; applying a replacement, copying or restoring a theme does not transfer it.

Android's sound volume, silent and vibrate modes, Do Not Disturb, touch feedback settings and hardware limitations still take priority. Custom playback is foreground-only and never retries a dropped old action. Some vibration patterns require hardware support. Existing stock VPN safety/connection notifications are separate from draft feedback.

## Share themes safely

Export saves a `.monettheme` package, which may contain your chosen wallpaper, local short WAV clips and proposed feedback rules. Share it only if you intend to share those assets. A theme is not a subscription, VPN configuration or ordinary settings backup: it cannot introduce server credentials, code, permissions or approval on another device. Theme packages and included assets are validated before use.

Browse the [Community Themes repository](https://github.com/quiitar/community-themes) for portable theme examples and format documentation. Its public gallery is a v1 format preview, not a catalog of released v3 feedback themes. Catalog browsing is explicit; a theme never fetches arbitrary external assets.
