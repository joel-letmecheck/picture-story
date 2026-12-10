# Design — Picture Story

<!-- Written at finish of the Netflix-world redesign (2026-12-10). Describes the shipped system. -->

## World

Streaming-catalog (Netflix-pinned) visual world applied to a painting-story
player. The paintings are the inventory; the interface is a dark theater.
Audience: families — an adult browses, a child listens. Lean-back,
living-room context; dark canvas is a deliberate product choice, not a
category default.

## Tokens

| Token | Value | Use |
|---|---|---|
| `kCanvas` | `#141414` | Page/scaffold background everywhere |
| `kCanvasRaised` | `#181818` | Elevated surfaces, image-error fills |
| `kAccent` | `#E50914` | Wordmark, primary CTA, selected language chip, play button, slider active track, progress indicators |
| `kText` | `#E5E5E5` | Primary text on canvas |
| `kTextDim` | `#B3B3B3` | Secondary text, nav items, timestamps |
| Tile border | `#4D4D4D` | Unselected chip borders |

## Typography

- **Wordmark**: `Bebas Neue` (self-hosted woff2, `app/assets/fonts/`), rendered
  via `Wordmark` widget in `main.dart`, all-caps, `letterSpacing = size * 0.06`,
  always `kAccent`. Never wraps (`softWrap: false`); scale down with `FittedBox`
  on narrow layouts.
- **Display titles** (hero, detail): system sans, `w800`, 44px desktop /
  30px under 420px viewport, white over scrim.
- **Body/UI**: default platform sans (Helvetica-family on web), 14–16px.

## Components

- **Landing** (`landing_screen.dart`): dimmed artwork backdrop (first catalog
  painting's `card` variant, 33% darken + radial vignette → `#F2141414`).
  Wordmark top-left, "Sign in" top-right (stub → snackbar until phase 2).
  Centered: large `FittedBox` wordmark, tagline, red 320px guest CTA.
- **Catalog** (`catalog_screen.dart`): pinned `SliverAppBar` with wordmark +
  category nav items (hidden < 720px, wired to `Scrollable.ensureVisible` on
  the matching rail). Hero = first published painting, 56vh, `cover` fit,
  3-stop bottom scrim, title + 3-line description + white `Play story` /
  translucent `More info` buttons. Below: one horizontal rail per non-empty
  category plus an "All stories" rail.
- **Rail tile**: 300×~170 landscape, 6px radius, `card.webp` cover-cropped.
  Hover (`MouseRegion`): `AnimatedScale` 1.0→1.12, 200ms easeOutCubic, lifts
  with offset shadow and reveals bottom scrim + title + play icon.
- **Detail** (`painting_screen.dart`): artwork `contain` fit full-bleed on
  canvas, 3-stop bottom scrim, back arrow top-left (`#99000000` chip). Panel:
  40px title (30px <420px), 3-line description, language `ChoiceChip` row
  (red fill when selected, grey border otherwise), then player: 64px red
  circular play/pause + seek slider + tabular-figure timestamps.

## Rules

- Text over artwork always sits on a gradient scrim, never on bare image.
- Shadows only for elevation on hover — offset + blur, no halos.
- Accent red is reserved for action/state; never tint large surfaces with it.
- Empty catalog: plain centered message, no illustrative placeholder.
- API failures: named error + Retry, never a silent empty grid.

## Provenance

- `app/assets/fonts/bebas-neue-400-latin.woff2` — Google Fonts fetch via
  `impeccable font-fetch`, 2026-12-10.
- Sample paintings in `content/` are synthetic SVG-generated placeholders —
  replace with real artwork before any external demo.
