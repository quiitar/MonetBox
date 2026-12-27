# Theme Studio — optional detailed personalization v2

**Status:** approved design and local typed model; application controls, editor,
portable codec review and catalog acceptance are separate gates. The published
community-themes preview-v1 manifest and fixture remain unchanged.

## Envelope and compatibility

Keep one `ThemeProfile` value for editing and persistence. The existing exact
preview-v1 wire envelope is unchanged; `ThemeProfile.schemaVersion` stays 1.
Version 2 is a strict additive envelope:

```json
{
  "format": "monetbox.theme",
  "schemaVersion": 2,
  "name": "My theme",
  "appearance": {
    "shapeFamily": "expressive", "cornerRadiusDp": 28,
    "density": "comfortable", "spacingDp": 12,
    "dock": "mattePill", "hero": "cookie", "font": "onest",
    "emphasis": "normal", "motion": "normal",
    "cardOpacityPermille": 1000, "backdropOpacityPermille": 0
  },
  "variants": {
    "light": {"source": "seed", "seed": "#176C78"},
    "dark": {"source": "seed", "seed": "#86D4DE"}
  },
  "personalization": {
    "labels": {"nav.home": {"ru": "Мой экран"}},
    "components": {
      "card": {"cornerRadiusDp": 30},
      "hero": {"connectedShape": "cookie", "cookieLobes": 8}
    },
    "motion": {
      "press": {"durationPermille": 900, "intensityPermille": 700}
    }
  }
}
```

V1 rejects a personalization field. V2 requires that exact object with exactly
`labels`, `components`, `motion`, all maps (possibly empty). Unknown versions,
fields, IDs, locales, types, out-of-range values and explicitly null/empty
individual overrides fail. Fields omitted inside a sparse override inherit
the base. Reset removes the field/entry. No user-specific IDs within the
portable package. Existing v1 byte/JSON/Unicode/media/hash safety bounds stay
in force, including no URLs, source settings or executable data.

`wireSchemaVersion` preserves a parsed v2 even after reset. New customization
automatically promotes v1 to v2; default export retains the current schema.
Only an explicit compatibility export `exportLegacyV1(acceptPersonalizationLoss:
true)` may remove customization after a clear warning. No silent downgrade.

## Labels

Exact IDs and maximum Unicode scalar count (trimmed, NFC, safe plain text;
portable codec must apply full Unicode category and lexical checks):

| ID | Max | Rule |
| --- | ---: | --- |
| `nav.home`, `nav.servers`, `nav.settings` | 20 | Cosmetic captions; actual tab, icon and semantics unchanged |
| `servers.tabNodes`, `servers.tabSources` | 32 | Cosmetic captions; actual tab identities remain canonical |
| `settings.appearance`, `settings.studio` | 32 | Cosmetic labels only |
| `home.connectAlias`, `home.disconnectAlias` | 32 | Optional alias **alongside visible canonical action** |
| `source.addAlias`, `source.refreshAlias` | 32 | Optional alias **alongside visible canonical action** |

Each entry maps only `en`, `ru`, `zh` to explicit localized text. Missing locale
uses canonical localized text, never another custom locale implicitly.
Screen readers announce canonical actions and states; aliases must not replace
them. Status and progress, Cancel/Stop, errors, security/consent and destructive
actions, settings privacy controls, OTA, identity/HWID, charges/counters, actual
route and source identities are not configurable. Do not interpret labels as
instructions, Markdown, templates or executable expressions. User scaling
and canonical affordances remain visible.

## Component geometry

All numbers are bounded integer dp unless specified. Meaningful fields by ID:

| Component IDs | Supported fields |
| --- | --- |
| `card`, `routeCard`, `sourceCard`, `sheet`, `dockSurface`, `titlePill`, `snack` | `shapeFamily` (rounded/soft/expressive), `cornerRadiusDp` 16–32, `paddingDp` 8–24, `gapDp` 2–16 |
| `nodeRow` | above + `minRowHeightDp` 48–72 |
| `island` | above + `seamDp` 4–12 + `minRowHeightDp` 48–72 |
| `dockIndicator` | `cornerRadiusDp` 12–16 (fixed 32dp mark) |
| `hero` | `idleShape` and `connectedShape` (cookie/squircle/rounded), `cookieLobes` 6–10, `cookieAmplitudePermille` 30–60, `gapDp` 2–16 |

`titlePill` radius applies only to a multiline pill; single-line remains a
capsule. Dock mark's native targets, icon shapes, focus and labels remain
fixed; it is not a second navigation system. Actual VPN request phases,
pending/cancel/stop geometry, M-monogram and truthful status/performance
remain application-owned. No user paths, scripts, shaders, external fonts or
arbitrary icons. Compact viewport/large text adaptive constraints supersede
requested spacing to keep text and targets readable; do not silently reduce
system type scale or make the touch target smaller than 48dp.

## Motion

Exact groups: `press`, `nav`, `hero`, `sheets`, `expand`, `reorder`,
`refresh`. Each sparse override supports:

- `enabled`: boolean.
- `durationPermille`: integer 750–1250 (relative to current token, smaller
  means faster). Absolute existing budgets still win (e.g. hero pending ≤2.4s).
- `intensityPermille`: integer 0–1000, no amplitudes above the approved base.
- `spatialStyle`: `spring` or `settle`, for all groups except refresh.
  Effects are non-overshooting; color-pair changes stay atomic.

Global motion off or OS reduced motion always disables optional local motion;
subtle caps amplitude and avoids bounce. Functional/native drag, scroll and
predictive-back affordances remain. Genuine pending work can be animated only
while visible/foreground; no extra perpetual frames, fake waits, delayed
status, callbacks, scripts or custom physics equations. Preference changes
during motion retarget or park safely. Any foreground/background role blend
must retain contrast throughout the actual painted frame.

## Integration and verification gates

The pure resolver carries validated `appearance` and `personalization` plus
the endpoint ColorScheme. The same factory must render the real shell and
Studio preview. A requested device-color profile that uses the stored seed
has `devicePaletteUnavailable=true`; preview must disclose fallback rather
than claim Monet. This derived flag is not persisted.

Treat all preview data as data; actual network/VPN/storage actions remain
outside the theme. Before save/apply validate lexical Unicode/NFC, package
hash/media, all three resolved variants and actual composited colors.
Preview each control with the real canonical caption and state, editing
doesn't save; reset a single field or group then explicit Save/Apply. Verify
320dp at 1.7×, RU/EN/ZH + RTL, keyboard/TalkBack, safe targets, system reduced
motion, interrupted state changes and no decorative frames at idle. Preserve
v1 exact fixture roundtrip and v1 catalog validation; do not announce public
v2 compatibility until the future parser, application and catalog agree.
