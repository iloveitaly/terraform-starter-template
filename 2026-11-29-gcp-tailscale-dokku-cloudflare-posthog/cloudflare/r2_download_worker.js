// Authenticated read proxy in front of a private R2 bucket.
//
// Works like CloudFront signed cookies, but with a JWT: the backend mints one HS256 token
// scoped to an object-key prefix, and the client presents it on every request, avoiding
// per-object SigV4 presigned URLs.
//
//   GET /files/<object_key>
//   Authorization: Bearer <jwt>
//
// env bindings (see r2_download.tf):
//   BUCKET      r2_bucket binding, read-only usage
//   JWT_SECRET  HS256 secret, same value the backend signs with (DOWNLOAD_JWT_SECRET)

const BEARER_PREFIX = "Bearer ";

// URL namespace; everything after it is the R2 object key
const FILES_PATH_PREFIX = "/files/";

// only HS256 is accepted - hard-checking the header alg blocks `none` and algorithm confusion
const JWT_ALGORITHM = "HS256";

// per-user, multi-GB ciphertext - never let the CF cache hold it
const RESPONSE_CACHE_CONTROL = "private, no-store";

function base64UrlDecode(input) {
  const padded = input
    .replace(/-/g, "+")
    .replace(/_/g, "/")
    .padEnd(Math.ceil(input.length / 4) * 4, "=");
  return Uint8Array.from(atob(padded), (c) => c.charCodeAt(0));
}

function decodeJsonSegment(segment) {
  return JSON.parse(new TextDecoder().decode(base64UrlDecode(segment)));
}

function isExpired(claims) {
  return claims.exp <= Math.floor(Date.now() / 1_000);
}

// returns the verified claims, or null if the token is malformed, mis-signed, or expired
async function verifyDownloadToken(token, secret) {
  const parts = token.split(".");
  if (parts.length !== 3) {
    return null;
  }

  const [headerSegment, payloadSegment, signatureSegment] = parts;

  let header, claims;
  try {
    header = decodeJsonSegment(headerSegment);
    claims = decodeJsonSegment(payloadSegment);
  } catch {
    return null;
  }

  if (header.alg !== JWT_ALGORITHM) {
    return null;
  }

  const key = await crypto.subtle.importKey(
    "raw",
    new TextEncoder().encode(secret),
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["verify"],
  );

  // subtle.verify is constant-time, so the signature check cannot leak timing
  const signed = new TextEncoder().encode(`${headerSegment}.${payloadSegment}`);
  const valid = await crypto.subtle.verify(
    "HMAC",
    key,
    base64UrlDecode(signatureSegment),
    signed,
  );
  if (!valid) {
    return null;
  }

  if (typeof claims.exp !== "number" || isExpired(claims)) {
    return null;
  }

  if (typeof claims.prefix !== "string" || !claims.prefix.endsWith("/")) {
    return null;
  }

  return claims;
}

function bearerToken(request) {
  const authorization = request.headers.get("Authorization") ?? "";
  if (!authorization.startsWith(BEARER_PREFIX)) {
    return null;
  }

  return authorization.slice(BEARER_PREFIX.length).trim() || null;
}

// object key from the URL path, or null when it is outside /files/, empty, or attempts traversal
function objectKeyFromRequest(request) {
  const pathname = new URL(request.url).pathname;
  if (!pathname.startsWith(FILES_PATH_PREFIX)) {
    return null;
  }

  const key = decodeURIComponent(pathname.slice(FILES_PATH_PREFIX.length));
  if (key === "" || key.split("/").includes("..")) {
    return null;
  }

  return key;
}

// R2Range is one of {offset, length?}, {length}, or {suffix}; normalize to absolute offset + length
function resolveRange(range, size) {
  if (range.suffix !== undefined) {
    const length = Math.min(range.suffix, size);
    return { offset: size - length, length };
  }

  const offset = range.offset ?? 0;
  return { offset, length: range.length ?? size - offset };
}

function forbidden(reason) {
  return new Response(reason, {
    status: 403,
    headers: { "Cache-Control": RESPONSE_CACHE_CONTROL },
  });
}

export default {
  async fetch(request, env) {
    if (request.method !== "GET" && request.method !== "HEAD") {
      return new Response("Method Not Allowed", {
        status: 405,
        headers: { Allow: "GET, HEAD" },
      });
    }

    const token = bearerToken(request);
    if (!token) {
      return forbidden("missing bearer token");
    }

    const claims = await verifyDownloadToken(token, env.JWT_SECRET);
    if (!claims) {
      // clients treat a 403 from storage as a signal to request a fresh token
      return forbidden("invalid or expired token");
    }

    const key = objectKeyFromRequest(request);
    if (!key) {
      return new Response("Not Found", { status: 404 });
    }

    if (!key.startsWith(claims.prefix)) {
      console.warn("token prefix does not cover key", {
        key,
        prefix: claims.prefix,
        sub: claims.sub,
        grant: claims.grant,
      });
      return forbidden("token does not grant access to this object");
    }

    // Range + conditional headers are passed straight through so resumed/partial downloads work
    const object =
      request.method === "HEAD"
        ? await env.BUCKET.head(key)
        : await env.BUCKET.get(key, {
            range: request.headers,
            onlyIf: request.headers,
          });

    if (object === null) {
      return new Response("Not Found", { status: 404 });
    }

    const headers = new Headers();
    object.writeHttpMetadata(headers);
    headers.set("ETag", object.httpEtag);
    headers.set("Accept-Ranges", "bytes");
    headers.set("Cache-Control", RESPONSE_CACHE_CONTROL);

    if (request.method === "HEAD") {
      headers.set("Content-Length", String(object.size));
      return new Response(null, { status: 200, headers });
    }

    // R2 returns an R2Object without a body when an onlyIf precondition fails
    if (!("body" in object)) {
      return new Response(null, { status: 412, headers });
    }

    // R2 populates object.range even when no Range header was sent, so key the 206 off the request
    if (request.headers.has("Range") && object.range) {
      const { offset, length } = resolveRange(object.range, object.size);
      headers.set(
        "Content-Range",
        `bytes ${offset}-${offset + length - 1}/${object.size}`,
      );
      headers.set("Content-Length", String(length));
      return new Response(object.body, { status: 206, headers });
    }

    headers.set("Content-Length", String(object.size));
    return new Response(object.body, { status: 200, headers });
  },
};
