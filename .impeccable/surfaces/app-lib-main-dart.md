---
version: 1
slug: "app-lib-main-dart"
primary_target: "app/lib/main.dart"
related_targets: ["app/lib/catalog_screen.dart","app/lib/painting_screen.dart"]
---

# Surface brief — Picture Story app (landing + catalog + detail)

Scope: guest landing, Netflix-style catalog home, painting detail/player. Visitor mode: Experience (the work leads from the first viewport); the landing screen is a minimal Persuade entry.

## Direction contract

THESIS: a cinematic storybook grid — the paintings are the inventory, the interface is the theater. Refuses the generic card-grid-with-app-bar arrangement.

OWN-WORLD: Netflix world, pinned by the owner ("completely like netflix"). Near-black canvas (#141414) filling the whole surface, Netflix red (#E50914) as the single accent, condensed Bebas-style wordmark, landscape tiles on horizontal rails, gradient scrims over artwork, content set in a neutral near-white Helvetica-style stack.

STORY: visitor lands on a dark splash, taps "Continue as guest", and is inside the catalog instantly — hero artwork first, rails of tiles below, one tap to a story.

FIRST VIEWPORT (catalog): top bar with wordmark left and category nav; hero painting full-bleed with bottom gradient scrim, title + description + red play CTA; first rail ("All stories" / category rails) peeking below the fold.

FORM: pinned world — seed: none (pinned), "completely like netflix, you know what I mean — the color styles and the tiles and options". Signature interaction: tile enlarges on hover over a dimmed rail, Netflix-style.

FINISH: unreviewed and undocumented is unfinished; this build ends with the finish review, the verdict, DESIGN.md, and every shipping raster carrying its provenance.
