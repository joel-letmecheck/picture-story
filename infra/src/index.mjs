// Picture Story App — MVP API
// Single Lambda behind API Gateway HTTP API ($default route, proxy v2 payload).
// Uses the AWS SDK v3 preinstalled in the nodejs20.x runtime.

import {
  DynamoDBClient,
  QueryCommand,
  ScanCommand,
  GetItemCommand,
  PutItemCommand,
  UpdateItemCommand,
} from "@aws-sdk/client-dynamodb";
import { S3Client, PutObjectCommand } from "@aws-sdk/client-s3";
import { getSignedUrl } from "@aws-sdk/s3-request-presigner";
import { unmarshall, marshall } from "@aws-sdk/util-dynamodb";

const ddb = new DynamoDBClient({});
const s3 = new S3Client({});
const TABLE = process.env.TABLE_NAME;
const CDN = process.env.CDN_BASE;
const BUCKET = process.env.ASSETS_BUCKET;
const ADMIN_KEY = process.env.ADMIN_KEY;

const json = (status, body) => ({
  statusCode: status,
  headers: { "content-type": "application/json" },
  body: JSON.stringify(body),
});

const err = (status, msg) => json(status, { error: msg });

// ---------- helpers ----------

const cdnUrl = (key) => `${CDN}/${key}`;

function paintingCard(item) {
  return {
    id: item.id,
    title: item.title,
    categories: item.categoryIds ?? [],
    defaultLang: item.defaultLang,
    images: {
      thumb: cdnUrl(item.images.thumb),
      card: cdnUrl(item.images.card),
    },
  };
}

async function getPaintingMeta(id) {
  const res = await ddb.send(
    new GetItemCommand({
      TableName: TABLE,
      Key: marshall({ PK: `PAINT#${id}`, SK: "META" }),
    })
  );
  return res.Item ? unmarshall(res.Item) : null;
}

async function getAudioTracks(id) {
  const res = await ddb.send(
    new QueryCommand({
      TableName: TABLE,
      KeyConditionExpression: "PK = :pk AND begins_with(SK, :sk)",
      ExpressionAttributeValues: marshall({
        ":pk": `PAINT#${id}`,
        ":sk": "AUDIO#",
      }),
    })
  );
  return (res.Items ?? []).map(unmarshall).map((t) => ({
    lang: t.lang,
    url: cdnUrl(t.audioKey),
    durationSec: t.durationSec ?? null,
    narrator: t.narrator ?? null,
  }));
}

// ---------- public routes ----------

async function listCategories() {
  const res = await ddb.send(
    new ScanCommand({
      TableName: TABLE,
      FilterExpression: "begins_with(PK, :p)",
      ExpressionAttributeValues: marshall({ ":p": "CAT#" }),
    })
  );
  const cats = (res.Items ?? [])
    .map(unmarshall)
    .sort((a, b) => (a.order ?? 999) - (b.order ?? 999))
    .map((c) => ({
      id: c.id,
      name: c.name,
      cover: c.coverKey ? cdnUrl(c.coverKey) : null,
    }));
  return json(200, { categories: cats });
}

async function listPaintings(qs) {
  const category = qs?.category;
  const limit = Math.min(Number(qs?.limit) || 24, 100);
  const cursor = qs?.cursor
    ? JSON.parse(Buffer.from(qs.cursor, "base64url").toString())
    : undefined;

  const common = {
    TableName: TABLE,
    Limit: limit,
    ScanIndexForward: false,
    ...(cursor && { ExclusiveStartKey: marshall(cursor) }),
  };

  const res = category
    ? await ddb.send(
        new QueryCommand({
          ...common,
          IndexName: "GSI1",
          KeyConditionExpression: "GSI1PK = :c",
          ExpressionAttributeValues: marshall({ ":c": `CAT#${category}` }),
        })
      )
    : await ddb.send(
        new QueryCommand({
          ...common,
          IndexName: "GSI2",
          KeyConditionExpression: "GSI2PK = :s",
          ExpressionAttributeValues: marshall({ ":s": "STATUS#published" }),
        })
      );

  const items = (res.Items ?? []).map(unmarshall);
  // GSI1 edge items carry denormalized painting fields; META shape for GSI2.
  const paintings = items.map((i) =>
    paintingCard({ ...i, id: i.paintingId ?? i.id })
  );
  const nextCursor = res.LastEvaluatedKey
    ? Buffer.from(JSON.stringify(unmarshall(res.LastEvaluatedKey))).toString(
        "base64url"
      )
    : null;
  return json(200, { paintings, nextCursor });
}

async function getPainting(id) {
  const meta = await getPaintingMeta(id);
  if (!meta || meta.status !== "published") return err(404, "not found");
  const audio = await getAudioTracks(id);
  return json(200, {
    id: meta.id,
    title: meta.title,
    description: meta.description ?? {},
    categories: meta.categoryIds ?? [],
    defaultLang: meta.defaultLang,
    images: {
      thumb: cdnUrl(meta.images.thumb),
      card: cdnUrl(meta.images.card),
      large: cdnUrl(meta.images.large),
    },
    audio,
  });
}

// ---------- admin routes (x-admin-key) ----------

async function presign(body) {
  const { key, contentType } = body ?? {};
  if (!key || !/^[\w\-./]+$/.test(key)) return err(400, "invalid key");
  const url = await getSignedUrl(
    s3,
    new PutObjectCommand({
      Bucket: BUCKET,
      Key: key,
      ContentType: contentType ?? "application/octet-stream",
      CacheControl: "public, max-age=31536000, immutable",
    }),
    { expiresIn: 900 }
  );
  return json(200, { url, cdnUrl: cdnUrl(key) });
}

async function createPainting(body) {
  const { id, title, description, categoryIds, images, audio, defaultLang } =
    body ?? {};
  if (!id || !title || !images) return err(400, "id, title, images required");
  const now = new Date().toISOString();
  const status = "draft";
  await ddb.send(
    new PutItemCommand({
      TableName: TABLE,
      Item: marshall({
        PK: `PAINT#${id}`,
        SK: "META",
        id,
        title,
        description: description ?? {},
        categoryIds: categoryIds ?? [],
        images,
        defaultLang: defaultLang ?? "en",
        status,
        createdAt: now,
        updatedAt: now,
      }),
    })
  );
  for (const t of audio ?? []) {
    await ddb.send(
      new PutItemCommand({
        TableName: TABLE,
        Item: marshall({
          PK: `PAINT#${id}`,
          SK: `AUDIO#${t.lang}`,
          lang: t.lang,
          audioKey: t.audioKey,
          durationSec: t.durationSec ?? null,
          narrator: t.narrator ?? null,
        }),
      })
    );
  }
  return json(201, { id, status });
}

async function publishPainting(id) {
  const meta = await getPaintingMeta(id);
  if (!meta) return err(404, "not found");
  const now = new Date().toISOString();
  await ddb.send(
    new UpdateItemCommand({
      TableName: TABLE,
      Key: marshall({ PK: `PAINT#${id}`, SK: "META" }),
      UpdateExpression:
        "SET #s = :s, updatedAt = :u, GSI2PK = :g2pk, GSI2SK = :g2sk",
      ExpressionAttributeNames: { "#s": "status" },
      ExpressionAttributeValues: marshall({
        ":s": "published",
        ":u": now,
        ":g2pk": "STATUS#published",
        ":g2sk": meta.createdAt,
      }),
    })
  );
  for (const catId of meta.categoryIds ?? []) {
    await ddb.send(
      new PutItemCommand({
        TableName: TABLE,
        Item: marshall({
          PK: `PAINT#${id}`,
          SK: `CAT#${catId}`,
          paintingId: id,
          title: meta.title,
          images: meta.images,
          defaultLang: meta.defaultLang,
          categoryIds: meta.categoryIds,
          GSI1PK: `CAT#${catId}`,
          GSI1SK: meta.createdAt,
        }),
      })
    );
  }
  return json(200, { id, status: "published" });
}

// ---------- router ----------

export const handler = async (event) => {
  const method = event.requestContext?.http?.method ?? "GET";
  const path = event.rawPath ?? "/";
  const qs = event.queryStringParameters ?? {};
  const body = event.body ? JSON.parse(event.body) : undefined;

  try {
    if (method === "GET" && path === "/categories") return await listCategories();
    if (method === "GET" && path === "/paintings") return await listPaintings(qs);
    const m = path.match(/^\/paintings\/([\w-]+)$/);
    if (method === "GET" && m) return await getPainting(m[1]);
    if (method === "GET" && path === "/languages")
      return json(200, { languages: ["en", "hi"] });
    if (method === "GET" && path === "/health") return json(200, { ok: true });

    if (path.startsWith("/admin/")) {
      if (event.headers?.["x-admin-key"] !== ADMIN_KEY)
        return err(401, "unauthorized");
      if (method === "POST" && path === "/admin/presign")
        return await presign(body);
      if (method === "POST" && path === "/admin/paintings")
        return await createPainting(body);
      const pub = path.match(/^\/admin\/paintings\/([\w-]+)\/publish$/);
      if (method === "POST" && pub) return await publishPainting(pub[1]);
    }

    return err(404, "not found");
  } catch (e) {
    console.error(e);
    return err(500, "internal error");
  }
};
