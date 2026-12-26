# 829 — MonetBox public identity

## Scope

The operator chose **MonetBox** as the client's visible name and requested an original launcher icon. Rename UI/notification/launcher captions, translated strings and platform display names. Keep the existing Android application ID, package names, signing identity, persistent storage, backup formats, share schemes, wire User-Agent, VPN/core/payload logic, and fork OTA endpoint unchanged. Upstream project names, credits and distribution channels remain honestly identified.

## Design

The launcher uses a continuous rounded M-shaped route with two open terminal nodes. The flat espresso/peach color field coordinates with the default expressive theme. The adaptive icon separates foreground/background and provides the same silhouette as a monochrome Android 13+ themed icon. The artwork is owned by this fork, extends no downstream logo, and is readable at small sizes. [Vector master, generator and preview](../../branding/README.md).

The About screen distinguishes the fork source link from the upstream project and labels inherited store entries; it does not offer a cross-signature upgrade. The app package and OTA binary identity remain the same. No APK, tag, repository rename or stable release is part of this task.

## Acceptance

- Actual named Home header, About/Core and Android launcher/notification labels agree; RU/ZH dictionaries have no missing/orphan keys, native labels and visible strings are checked.
- Icon resources exist at every original density, the adaptive foreground and monochrome stay within the safe circle, and legacy/iOS/web/desktop exports remain consistent. The Android package and signing configuration are unchanged.
- Flutter visual fixture uses simulated data and real gestures; current motion behavior and three-tab navigation stay intact. The physical-device APK install and launcher performance are not claimed.
- The presentation and build/release status are accurate and keep upstream GPL attribution. Code stays on the `beta` branch.
