// https://docs.sentry.io/platforms/javascript/troubleshooting/#dealing-with-ad-blockers
//
// unlike a plain reverse proxy, sentry requires the envelope to be parsed so the
// DSN (host + project id) can be validated before forwarding - there is no fixed
// upstream host/path to blindly forward to.

const SENTRY_HOST_PATTERN = /^o\d+\.ingest\.(us\.|de\.)?sentry\.io$/

export default {
  async fetch(request) {
    if (request.method !== "POST") {
      return new Response("Method Not Allowed", { status: 405 })
    }

    const envelopeBytes = await request.arrayBuffer()

    let dsn
    try {
      const envelope = new TextDecoder().decode(envelopeBytes)
      const header = JSON.parse(envelope.split("\n")[0])
      dsn = new URL(header.dsn)
    } catch (error) {
      return new Response("invalid envelope", { status: 400 })
    }

    if (!SENTRY_HOST_PATTERN.test(dsn.hostname)) {
      return new Response(`invalid sentry hostname: ${dsn.hostname}`, { status: 400 })
    }

    const projectId = dsn.pathname.replace("/", "")
    if (!projectId) {
      return new Response("invalid sentry project id", { status: 400 })
    }

    const upstreamUrl = `https://${dsn.hostname}/api/${projectId}/envelope/`

    // sentry rate-limits by the connecting IP. without X-Forwarded-For every
    // browser shares this Worker's egress address and one quota. content-type
    // is the envelope media type the SDK already set.
    const headers = new Headers()
    const contentType = request.headers.get("content-type")
    if (contentType) headers.set("Content-Type", contentType)
    const clientIp = request.headers.get("cf-connecting-ip")
    if (clientIp) headers.set("X-Forwarded-For", clientIp)

    const upstreamResponse = await fetch(upstreamUrl, {
      method: "POST",
      headers,
      body: envelopeBytes,
    })

    // one structured line for workers logs when sentry itself returns 429.
    // rate-limit headers only: no envelope body, DSN, or client IP.
    if (upstreamResponse.status === 429) {
      console.warn(
        JSON.stringify({
          status: upstreamResponse.status,
          upstreamHost: dsn.hostname,
          projectId,
          retryAfter: upstreamResponse.headers.get("retry-after"),
          sentryRateLimits: upstreamResponse.headers.get(
            "x-sentry-rate-limits",
          ),
          cfRay: request.headers.get("cf-ray"),
        }),
      )
    }

    return upstreamResponse
  },
}
