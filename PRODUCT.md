# Product

<!-- impeccable:product-schema 1 -->

## Platform

web

(Flutter single codebase — web is the MVP target; iOS/Android/tablet/desktop
builds share the same design language later.)

## Users

Families — parents playing illustrated audio stories to children. Browsing is
done by an adult; listening is shared with the child. Usage is lean-back,
living-room style, on phones, tablets and desktop.

## Product Purpose

Each painting in the catalog carries a narrated story, available in several
languages. The product makes illustrated storytelling effortless: open a
painting, pick a language, press play.

## Positioning

A painting-first audio storybook: the artwork leads the experience (full-bleed
imagery, no clutter) and the narration carries the story. Not a generic
audiobook or podcast app — the painting IS the content.

## Operating Context

- Anonymous browsing first ("Continue as guest" entry point); sign-in later
  unlocks favorites/progress.
- Content is curated and uploaded by an internal admin team (bulk upload
  pipeline), not user-generated.
- Multilingual content selection is a first-class feature (per painting,
  per story).

## Capabilities and Constraints

- Catalog of HQ paintings grouped in categories; ~<500 items initially.
- Progressive audio streaming via CDN; offline downloads planned.
- Small hosting budget — image variants and low-bitrate audio are load-bearing.
- Confirmed undecided: user accounts (optional sign-in, phase 2), admin web
  panel (phase 2), UI localization (ARB files later).

## Brand Commitments

- Name: "Picture Story" (confirmed working name).
- Visual reference explicitly requested by the owner: Netflix-style dark
  interface — rails of tiles, hero banner, cinematic feel.

## Evidence on Hand

- `SYSTEM_DESIGN.md` — backend architecture (AWS serverless, deployed dev).
- `content/` — admin-supplied source paintings + per-language audio.
- No logo, testimonials, or existing brand assets — do not fabricate any.

## Product Principles

1. The artwork leads: imagery fills the surface; chrome recedes.
2. One tap to story: painting → language → play, in seconds.
3. Cinematic dark canvas: ambient, living-room aesthetic (Netflix-style).
4. Language is content, not settings clutter: selection lives on the story
   itself.
5. Guest-first: no gate, no sign-up wall before listening.
