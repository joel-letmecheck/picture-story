# Picture Story App — MVP

Catalogue de peintures HQ avec narration audio multilingue.
Voir `SYSTEM_DESIGN.md` pour l'architecture complète.

## Structure

```
infra/            CloudFormation + Lambda API + deploy.sh
tools/upload/     CLI d'upload en masse (resize + S3 + DynamoDB)
app/              Application Flutter (web en MVP)
content/          Contenu source — dossiers uploadés par le CLI
```

## Backend (AWS, profil `eventpulse-new`, région `ap-south-1`)

Déployer / mettre à jour :

```bash
cd infra
AWS_PROFILE=eventpulse-new ./deploy.sh picture-story-mvp dev
```

Sorties de la stack : `ApiUrl`, `CdnUrl`, `AssetsBucket`, `RawBucket`, `TableName`.
La clé admin est conservée dans `infra/.admin-key-dev` (header `x-admin-key`).

## Upload de contenu en masse

Convention dossier — un dossier = une peinture :

```
content/
  _categories.json                     # optionnel
  <slug-de-la-peinture>/
    image.jpg                          # ou .png/.webp/.avif/.tif
    audio/en.m4a                       # un fichier par langue (.m4a/.mp3/.aac/.wav/.ogg)
    audio/hi.m4a
    meta.json                          # optionnel : title{}, description{},
                                       #   categories[], defaultLang, narrator
```

Lancer :

```bash
cd tools/upload
npm install
node upload.mjs --dir ../content --stack picture-story-mvp --profile eventpulse-new
# --draft pour créer en brouillon, --concurrency N (défaut 4)
```

Le CLI génère `thumb.webp` (320px), `card.webp` (800px), `large.webp` (1600px),
pousse l'original dans le bucket privé, copie les audios tels quels, et publie
les enregistrements DynamoDB. Ré-exécution idempotente.

## App Flutter (web en MVP)

```bash
cd app
flutter run -d web-server --web-port=8080
# ou : flutter build web
```

L'URL de l'API est configurée en dur par défaut (dev) ; surcharger avec :

```bash
flutter run -d web-server --web-port=8080 --dart-define API_URL=https://...
```

## Endpoints API

- `GET /categories` — catégories
- `GET /paintings?category=<id>` — cartes paginées
- `GET /paintings/<id>` — détail + pistes audio par langue
- `GET /health` — statut
- `POST /admin/presign`, `POST /admin/paintings`, `POST /admin/paintings/<id>/publish` — admin (`x-admin-key`)
