#!/usr/bin/env node
// Bulk uploader for Picture Story App.
//
// Usage:
//   npm install
//   node upload.mjs --dir ../content --stack picture-story-mvp --profile eventpulse-new [--draft] [--concurrency 4]
//
// Content folder convention:
//   content/
//     _categories.json                  # optional: [{"id":"mythology","name":{"en":"Mythology"},"order":1}]
//     <painting-slug>/
//       image.jpg | image.png | image.webp   (any image file also works — first one wins)
//       audio/<lang>.m4a | .mp3 | .aac | .wav
//       meta.json                       # optional: {title:{en:..}, description:{en:..},
//                                       #           categories:["mythology"], defaultLang:"en", narrator:".."}
//
// Re-running is idempotent — files and records are overwritten in place.

import { readdir, readFile, stat } from "node:fs/promises";
import path from "node:path";
import { S3Client, PutObjectCommand } from "@aws-sdk/client-s3";
import { DynamoDBClient } from "@aws-sdk/client-dynamodb";
import { DynamoDBDocumentClient, PutCommand } from "@aws-sdk/lib-dynamodb";
import {
  CloudFormationClient,
  DescribeStacksCommand,
} from "@aws-sdk/client-cloudformation";
import { fromIni } from "@aws-sdk/credential-providers";
import sharp from "sharp";

// ---------- args ----------

const args = {};
for (let i = 2; i < process.argv.length; i++) {
  const a = process.argv[i];
  if (a.startsWith("--")) {
    const k = a.slice(2);
    args[k] = process.argv[i + 1]?.startsWith("--") || i + 1 >= process.argv.length
      ? true
      : process.argv[++i];
  }
}

const DIR = args.dir;
const PROFILE = args.profile ?? "eventpulse-new";
const STACK = args.stack ?? "picture-story-mvp";
const REGION = args.region ?? "ap-south-1";
const DRAFT = !!args.draft;
const CONCURRENCY = Number(args.concurrency) || 4;

if (!DIR) {
  console.error("missing --dir <content folder>");
  process.exit(1);
}

const credentials = fromIni({ profile: PROFILE });
const s3 = new S3Client({ region: REGION, credentials });
const ddb = DynamoDBDocumentClient.from(
  new DynamoDBClient({ region: REGION, credentials })
);
const cfn = new CloudFormationClient({ region: REGION, credentials });

// ---------- stack outputs ----------

const stacks = await cfn.send(new DescribeStacksCommand({ StackName: STACK }));
const outputs = Object.fromEntries(
  (stacks.Stacks?.[0]?.Outputs ?? []).map((o) => [o.OutputKey, o.OutputValue])
);
const ASSETS = outputs.AssetsBucket;
const RAW = outputs.RawBucket;
const TABLE = outputs.TableName;
const CDN = outputs.CdnUrl;
if (!ASSETS || !RAW || !TABLE) {
  console.error(`stack "${STACK}" missing expected outputs — deployed?`);
  process.exit(1);
}
console.log(`stack: ${STACK}\nassets: ${ASSETS}\nraw:    ${RAW}\ntable:  ${TABLE}\n`);

// ---------- helpers ----------

const IMAGE_EXT = new Set([".jpg", ".jpeg", ".png", ".webp", ".avif", ".tif", ".tiff"]);
const AUDIO_EXT = new Set([".m4a", ".mp3", ".aac", ".wav", ".ogg"]);
const AUDIO_MIME = {
  ".m4a": "audio/mp4",
  ".aac": "audio/aac",
  ".mp3": "audio/mpeg",
  ".wav": "audio/wav",
  ".ogg": "audio/ogg",
};
const IMMUTABLE = "public, max-age=31536000, immutable";

const slug = (s) =>
  s.toLowerCase().replace(/[^a-z0-9]+/g, "-").replace(/^-+|-+$/g, "");

async function put(bucket, key, body, contentType, cacheControl = IMMUTABLE) {
  await s3.send(
    new PutObjectCommand({ Bucket: bucket, Key: key, Body: body, ContentType: contentType, CacheControl: cacheControl })
  );
}

const VARIANTS = [
  ["thumb", 320],
  ["card", 800],
  ["large", 1600],
];

async function uploadPainting(dirName, dirPath) {
  const id = slug(dirName);
  const entries = await readdir(dirPath);

  let meta = {};
  if (entries.includes("meta.json")) {
    meta = JSON.parse(await readFile(path.join(dirPath, "meta.json"), "utf8"));
  }

  const imageFiles = entries.filter((f) => IMAGE_EXT.has(path.extname(f).toLowerCase()));
  const imageFile = imageFiles.find((f) => path.parse(f).name === "image") ?? imageFiles[0];
  if (!imageFile) return { id, skipped: "no image" };

  const audioDir = path.join(dirPath, "audio");
  const audioFiles = entries.includes("audio") && (await stat(audioDir)).isDirectory()
    ? (await readdir(audioDir)).filter((f) => AUDIO_EXT.has(path.extname(f).toLowerCase()))
    : [];

  const imagePath = path.join(dirPath, imageFile);
  const imageBuf = await readFile(imagePath);

  // variants -> assets bucket
  const images = {};
  for (const [name, width] of VARIANTS) {
    const buf = await sharp(imageBuf)
      .resize({ width, withoutEnlargement: true })
      .webp({ quality: name === "large" ? 88 : 82 })
      .toBuffer();
    const key = `paintings/${id}/${name}.webp`;
    await put(ASSETS, key, buf, "image/webp");
    images[name] = key;
  }

  // original -> raw bucket (private)
  const origExt = path.extname(imageFile).toLowerCase();
  await put(RAW, `originals/${id}${origExt}`, imageBuf, "application/octet-stream", "private");

  // audio -> assets bucket
  const audio = [];
  for (const f of audioFiles) {
    const ext = path.extname(f).toLowerCase();
    const lang = slug(path.basename(f, ext));
    const key = `paintings/${id}/audio/${lang}${ext}`;
    await put(ASSETS, key, await readFile(path.join(audioDir, f)), AUDIO_MIME[ext]);
    audio.push({ lang, audioKey: key });
  }

  // dynamodb
  const now = new Date().toISOString();
  const status = DRAFT ? "draft" : "published";
  const categoryIds = (meta.categories ?? []).map(slug);
  const metaItem = {
    PK: `PAINT#${id}`,
    SK: "META",
    id,
    title: meta.title ?? { en: dirName.replace(/[-_]+/g, " ") },
    description: meta.description ?? {},
    categoryIds,
    images,
    defaultLang: meta.defaultLang ?? audio[0]?.lang ?? "en",
    status,
    createdAt: meta.createdAt ?? now,
    updatedAt: now,
    ...(status === "published" && {
      GSI2PK: "STATUS#published",
      GSI2SK: meta.createdAt ?? now,
    }),
  };
  await ddb.send(new PutCommand({ TableName: TABLE, Item: metaItem }));

  for (const t of audio) {
    await ddb.send(
      new PutCommand({
        TableName: TABLE,
        Item: {
          PK: `PAINT#${id}`,
          SK: `AUDIO#${t.lang}`,
          lang: t.lang,
          audioKey: t.audioKey,
          narrator: meta.narrator ?? null,
        },
      })
    );
  }

  if (status === "published") {
    for (const catId of categoryIds) {
      await ddb.send(
        new PutCommand({
          TableName: TABLE,
          Item: {
            PK: `PAINT#${id}`,
            SK: `CAT#${catId}`,
            paintingId: id,
            title: metaItem.title,
            images,
            defaultLang: metaItem.defaultLang,
            categoryIds,
            GSI1PK: `CAT#${catId}`,
            GSI1SK: metaItem.createdAt,
          },
        })
      );
    }
  }

  return { id, audio: audio.length, categories: categoryIds, status };
}

async function upsertCategories(file) {
  const cats = JSON.parse(await readFile(file, "utf8"));
  for (const c of cats) {
    await ddb.send(
      new PutCommand({
        TableName: TABLE,
        Item: {
          PK: `CAT#${slug(c.id)}`,
          SK: "METADATA",
          id: slug(c.id),
          name: c.name,
          coverKey: c.coverKey ?? null,
          order: c.order ?? 999,
        },
      })
    );
  }
  console.log(`categories: upserted ${cats.length}`);
}

// ---------- run ----------

const top = await readdir(DIR);
if (top.includes("_categories.json")) {
  await upsertCategories(path.join(DIR, "_categories.json"));
}

const dirs = [];
for (const name of top) {
  const p = path.join(DIR, name);
  if ((await stat(p)).isDirectory()) dirs.push(name);
}
console.log(`paintings: ${dirs.length} directories found\n`);

let done = 0;
const queue = [...dirs];
await Promise.all(
  Array.from({ length: CONCURRENCY }, async () => {
    while (queue.length) {
      const d = queue.shift();
      try {
        const r = await uploadPainting(d, path.join(DIR, d));
        done++;
        console.log(
          r.skipped
            ? `  SKIP ${r.id} (${r.skipped})`
            : `  ok   ${r.id} — ${r.audio} audio, [${r.categories}] ${r.status}`
        );
      } catch (e) {
        console.error(`  FAIL ${d}: ${e.message}`);
      }
    }
  })
);
console.log(`\ndone: ${done}/${dirs.length} paintings uploaded`);
