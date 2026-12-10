# Picture Story App — System Design

A cross-platform app (Flutter: iOS, Android, Web, desktop/tablet responsive) that
presents a catalog of high-quality paintings. Each painting plays narrated audio
stories, available in multiple languages. Paintings are organized into
categories. Content is uploaded by an admin team and streamed via AWS.

**Decisions captured from requirements**

- Optional sign-in — anonymous browsing works; sign-in unlocks favorites and
  listening progress sync.
- Audio streams on demand, with offline download support.
- Upload pipeline designed for both scripted uploads and a future web admin
  panel.
- Small scale initially (< 500 paintings, modest traffic) — serverless,
  pay-per-use infrastructure.

---

## 1. High-level architecture

```mermaid
flowchart LR
    subgraph Clients
        A[Flutter App<br/>iOS · Android · Web · Desktop]
        ADM[Admin Panel / CLI<br/>(phase 2 UI)]
    end

    subgraph AWS
        CF[CloudFront CDN]
        APIGW[API Gateway]
        L[Lambda API]
        COG[Cognito User Pool]
        DDB[(DynamoDB)]
        S3RAW[S3 — raw uploads]
        S3PUB[S3 — processed assets]
        PIPE[Processing pipeline<br/>Lambda + MediaConvert]
        EVB[EventBridge]
    end

    A -->|content JSON| APIGW --> L --> DDB
    A -->|images · audio stream/download| CF --> S3PUB
    A -->|optional sign-in| COG
    ADM -->|presigned upload| S3RAW
    ADM -->|metadata CRUD| APIGW
    S3RAW -->|S3 event| PIPE --> S3PUB
    PIPE -->|asset ready| EVB --> L
    L -->|admin auth| COG
```

**Request flows**

1. **Browse** — App calls `GET /categories` / `GET /paintings` → Lambda reads
   DynamoDB → JSON with CloudFront URLs. Public, no auth.
2. **Play** — App opens painting detail → picks audio track for the selected
   language → streams progressive audio from CloudFront (HTTP range requests).
3. **Download** — App downloads the same CloudFront URL to local storage for
   offline playback; a local DB tracks downloaded tracks.
4. **Upload** — Admin requests a presigned URL → uploads image/audio directly to
   the raw bucket → processing pipeline generates image variants and transcodes
   audio → metadata written to DynamoDB with status `draft → published`.

---

## 2. Client — Flutter

Single codebase targets iOS, Android, Web, Windows/macOS, and tablets.
Flutter's audio/image stack is mature on all of these.

### Recommended packages

| Concern | Package | Notes |
|---|---|---|
| Audio playback | `just_audio` + `audio_service` | Streaming, seek, background audio, lock-screen/notification controls on mobile; HTML5 audio on web. |
| Images | `cached_network_image` | Disk cache; serves the resized variants. |
| State management | `flutter_bloc` or `riverpod` | Pick one; either is fine at this size. |
| Networking | `dio` | Interceptors for auth token refresh. |
| Local storage | `isar` or `hive` | Catalog cache, download index, favorites, playback position. |
| Downloads | `dio` + `path_provider` | Simple file downloads to app documents dir. |
| Routing | `go_router` | Required for sensible web URLs (`/painting/123`). |
| Auth | `amazon_cognito_identity_dart_2` or Amplify Auth | Cognito hosted-UI/social sign-in. |
| Localization | `flutter gen-l10n` (ARB files) | App UI strings. |

### App structure

```
lib/
  core/          # theme, responsive breakpoints, config
  features/
    catalog/     # category list, painting grid, search
    painting/    # detail view, language selector, audio player
    player/      # audio service wrapper, mini-player, queue
    downloads/   # offline download manager
    auth/        # optional sign-in, session
    profile/     # favorites, listening history/progress
  l10n/          # ARB files for UI strings
```

### Responsive behavior

- Breakpoints: `<600` phone, `600–1024` tablet, `>1024` desktop/web.
- Phone: bottom-nav, single-column lists, full-screen player sheet.
- Tablet/desktop: side navigation rail, multi-column painting grid
  (`SliverGrid` with adaptive column count), persistent mini-player bar.
- Painting detail adapts: stacked image+above-player on phone; image left /
  metadata+player right on wide screens.

### Language handling (two layers)

1. **UI strings** — ARB files shipped with the app (menus, buttons, labels).
2. **Content language** — a user preference selecting which language audio and
   painting descriptions are shown in. Each painting can have a different set
   of available languages; the app shows only what's available, falling back to
   the painting's default language. Store the preference locally (and sync via
   user profile when signed in).

### Offline downloads

- Downloaded files live in `getApplicationDocumentsDirectory()` (OS-encrypted
  on iOS/Android by default; content is public anyway — no DRM needed).
- Isar/Hive table tracks: `paintingId`, `language`, `localPath`, `sizeBytes`,
  `downloadedAt`.
- Player prefers local file when present; streams otherwise.
- Web platform: downloads disabled (or limited to browser cache) — gate the
  feature with `kIsWeb`.

---

## 3. Storage & content delivery

### S3 buckets

| Bucket | Access | Contents |
|---|---|---|
| `psapp-raw-uploads` | Private; admin presigned PUT only | Original uploads: HQ images, source audio. Lifecycle rule → delete after 90 days. |
| `psapp-assets` | Private; CloudFront OAI/OAC only | Processed image variants + transcoded audio. |

### Image processing

On upload to the raw bucket, a Lambda (Node + `sharp`, or Python + Pillow)
generates variants:

```
paintings/{id}/original.avif      # full quality, for detail view / zoom
paintings/{id}/large.webp         # ~1600px, detail view default
paintings/{id}/card.webp          # ~800px, grid cards
paintings/{id}/thumb.webp         # ~320px, lists/placeholders
```

The API returns all variant URLs; `cached_network_image` picks the right one
per breakpoint. AVIF/WebP keep HQ paintings small enough for mobile networks.

### Audio processing

Source uploads (wav/mp3/m4a) are normalized to a single delivery format:

- **Progressive MP3/AAC over HTTPS via CloudFront** — supports HTTP range
  requests for seeking, works natively with `just_audio` on every platform,
  dead simple. **Recommended for MVP.**
- **Bitrate: 64 kbps mono** — these are narrated stories, not music. Mono
  64k AAC is indistinguishable from stereo 128k for speech and cuts audio
  egress roughly 3× (a 10-min story ≈ 5 MB vs ~15 MB).
- HLS (adaptive bitrate via MediaConvert) is an upgrade path if stories get
  long (>30 min) or users are on poor networks — MediaConvert already produces
  HLS; `just_audio` plays it via `AudioSource.uri` on mobile.

### CloudFront

- One distribution in front of `psapp-assets`.
- `Cache-Control: immutable, max-age=31536000` on all processed assets
  (content-addressed keys, so new versions get new paths). Long cache +
  aggressive app-side caching means repeat views cost almost no egress.
- No signed URLs needed — the catalog is public. If you later want
  premium/gated content, add CloudFront signed cookies.
- Optional: a second behavior or distribution for the web app itself if you
  host the Flutter web build on S3.
- **Cost lever:** AWS free tier includes 1 TB/month CloudFront egress
  (always free, not just year 1). At ~5 MB per story + small image variants,
  that covers tens of thousands of listens/month at $0.

---

## 4. API

**Style:** REST over API Gateway HTTP API → Lambda (Node.js or Python).
Cheaper and simpler than AppSync at this scale; the data model is a plain
catalog with no realtime needs.

### Endpoints

```
# Public
GET  /categories                        → list categories (localized names)
GET  /paintings?category=&lang=&cursor= → paginated painting cards
GET  /paintings/{id}?lang=              → detail + available audio languages
GET  /languages                         → content languages available

# User (optional sign-in — Cognito JWT authorizer)
GET/PUT /me/favorites
GET/PUT /me/progress/{paintingId}       → resume position per language
GET     /me/profile                     → content language preference

# Admin (Cognito group "admins" — same user pool)
POST /admin/uploads/presign             → { fileType } → presigned S3 PUT
POST /admin/paintings                   → create draft with metadata
PUT  /admin/paintings/{id}              → edit titles/desc/categories/status
POST /admin/paintings/{id}/audio        → register audio track per language
POST /admin/paintings/{id}/publish
GET  /admin/paintings?status=draft      → review queue
```

### Notes

- `lang` is advisory — responses always include *all* available languages for
  titles/descriptions, so the app can switch language without refetching.
  Audio track selection happens client-side.
- Pagination via DynamoDB `LastEvaluatedKey` cursors; page size ~20.
- Auth is a JWT authorizer — public routes have no authorizer; `/me/*` and
  `/admin/*` require a valid Cognito token (admin routes also require group
  membership, checked in the Lambda).

---

## 5. Data model — DynamoDB

Single-table design keeps it cheap and fast at this scale. On-demand capacity.

```
PK                  SK                        Item
------------------  ------------------------  ------------------------------
CAT#<catId>         METADATA                  Category { name: {en,hi,...}, coverImage, order }
PAINT#<paintId>     META                      Painting { title: {langs}, description: {langs},
                                              imageKeys{thumb..orig}, defaultLang, status,
                                              createdAt, updatedAt }
PAINT#<paintId>     AUDIO#<lang>              AudioTrack { audioKey, durationSec, format,
                                              narrator, transcript?, status }
PAINT#<paintId>     CAT#<catId>               Painting↔Category edge
USER#<sub>          FAV#<paintId>             Favorite
USER#<sub>          PROG#<paintId>#<lang>     { positionSec, updatedAt }
USER#<sub>          PROFILE                   { contentLang, uiLang }
```

**GSIs**

| GSI | Keys | Query |
|---|---|---|
| `GSI1` — by category | `GSI1PK = CAT#<id>`, `GSI1SK = status + createdAt` | Paintings in a category, published first |
| `GSI2` — catalog list | `GSI2PK = STATUS#published`, `GSI2SK = createdAt` | All published paintings, newest first |

Localized text (title/description/category names) is stored as a flat
`{ "en": "...", "hi": "...", ... }` map — simple, and lets the client render a
fallback chain (`selected → default → first available`) without extra calls.

If the catalog later needs full-text search, add OpenSearch Serverless or just
push to a DynamoDB Streams → search index then; not needed at < 500 items
(filter client-side).

---

## 6. Upload & processing pipeline

```
Admin → POST /admin/uploads/presign → presigned S3 PUT (raw bucket)
Admin → PUT file → S3 raw bucket
        │
        ▼ S3 event notification
   Processing Lambda
        │ image → generate variants → assets bucket
        │ audio → ffmpeg Lambda layer → 64k mono AAC → assets bucket
        │        (MediaConvert only if files regularly exceed Lambda's
        │         15-min limit — usually unnecessary for narrated stories)
        ▼
   EventBridge "AssetProcessed" → Lambda updates DynamoDB status
```

- Painting records are created as `draft` with metadata; assets attach as they
  finish processing. Publishing flips `status` to `published`.
- Multiple audio tracks per painting (one per language) — each uploaded and
  registered independently.
- Phase 1: admins use a small CLI/script (`upload.sh <image> --lang ...`) that
  calls the same admin API. Phase 2: thin admin web panel (React + Cognito
  hosted UI) calling the identical endpoints — no backend changes needed.

---

## 7. Authentication — Cognito

- One User Pool. Email + social providers (Google, and **Apple — required by
  App Store guidelines if you offer third-party sign-in**).
- Group `admins` for the admin API surface.
- Anonymous users hit public endpoints with no token; when signed in, the app
  attaches the ID token to `/me/*` calls.
- Sign-in is purely additive — nothing blocks anonymous use.

---

## 8. Environments & infra-as-code

| Env | Purpose |
|---|---|
| `dev` | Sandbox AWS account or separated stack; test content. |
| `prod` | Live catalog. |

- IaC: **AWS CDK (TypeScript)** or Terraform — one stack for S3/CloudFront,
  one for API/Lambda/DynamoDB, one for Cognito. All assets get
  env-prefixed names.
- CI/CD: GitHub Actions → `cdk deploy` per env; Flutter builds via
  `flutter build apk/ipa/web`; Fastlane for store submission when ready.

---

## 9. Cost — keeping it near zero

This design is deliberately shaped to ride AWS free tiers. The only real
variable is **data egress**, so every choice below is about minimizing bytes
served.

| Service | Assumption | ~Cost |
|---|---|---|
| CloudFront egress | < 1 TB/month | **$0** (1 TB free tier, always free) |
| S3 | ~20 GB processed assets | ~$0.50 |
| S3 egress direct | only if CloudFront bypassed | first 100 GB/mo free |
| Lambda + API GW | ~500k requests | ~$1 (1M req/mo Lambda free tier) |
| DynamoDB | on-demand, < 1 GB, < 1M reads | < $1 |
| Cognito | < 50k MAU | $0 (free tier) |
| Audio transcode | ffmpeg Lambda layer | ~$0 (vs MediaConvert ~$0.02/min) |
| **Total** | at <500 paintings, modest traffic | **≈ $2–5/mo** |

### Cost controls baked in

- **64 kbps mono audio** — biggest single saver; speech needs nothing more.
- **WebP/AVIF image variants** — card grid serves ~50–100 KB images, not the
  multi-MB original. Original only loads on the detail screen.
- **`immutable` cache headers** — repeat listens/views mostly hit CloudFront
  edge cache and the app's disk cache, not S3 or the network.
- **On-demand everything** — no idle servers, no provisioned capacity.
- **Budgets alert** — set an AWS Budgets alarm at $10/mo on day one so any
  surprise (e.g. a leaked public URL getting hammered) is caught early.

### If egress ever outgrows the free tier

The assets bucket is behind one CloudFront distribution — swapping the
storage/delivery layer to **Cloudflare R2** (zero egress fees, S3-compatible
API) later requires no app or API changes. Only worth it if you're
consistently pushing multiple TB/month; until then CloudFront's free tier is
the cheaper option.

---

## 10. Build phases

1. **Foundations** — CDK stacks, buckets, CloudFront, Cognito, DynamoDB, API
   skeleton; seed data.
2. **Upload pipeline** — presigned uploads, image variants, audio transcode,
   admin API + upload script.
3. **Flutter MVP** — categories → painting grid → detail + streaming player
   with language selector; phone + responsive layouts.
4. **User features** — optional sign-in, favorites, progress sync, offline
   downloads.
5. **Admin panel** — web UI on the existing admin API; polish, store
   submission, web deploy to CloudFront.

---

## 11. Key trade-offs / notes

- **Flutter on web/desktop**: works well for this app shape. Caveats — web has
  no true offline file downloads (gate the feature), and SEO doesn't matter
  for an app-style site (canvas-rendered). If SEO ever matters for the web
  version, render a separate lightweight landing site.
- **Amplify vs. hand-rolled CDK**: Amplify is faster to scaffold but harder to
  keep clean across envs; CDK gives explicit control. Either works — CDK is
  recommended here for clarity.
- **Progressive audio vs. HLS**: progressive is simpler and free of MediaConvert
  packaging costs; switch to HLS only if analytics show seek/buffer pain.
- **No backend compute for playback**: audio/images are pure CDN objects —
  scales to any traffic with zero backend changes.
- **Moderation/quality control**: the `draft → published` status gives an
  editorial gate for free; extend with a `review` status later if multiple
  admins collaborate.
