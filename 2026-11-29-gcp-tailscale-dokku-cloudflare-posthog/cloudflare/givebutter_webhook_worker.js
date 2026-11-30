// Givebutter donation webhook -> PostHog capture + Meta Conversions API
//
// Ported from the PostHog "Source webhook" transformation (Hog) that used to run this logic
// inside PostHog (Without Meta CAPI part).
// See more
// https://us.posthog.com/project/123456/functions/00000000-0000-0000-0000-000000000000
//
// We use a Cloudflare worker instead of PostHog webhook to document system in repo
//
// UTM fields are used as CARRIERS, not campaign metadata (see app/helpers/givebutter.py):
//   utm_term    -> PostHog distinct ID
//   utm_content -> app order ID
//   utm_source  -> Facebook click ID, in the `fbc` wire format when possible
// utm_medium / utm_campaign are still treated as genuine UTMs.
//
// Givebutter's Embeddable Form has no Meta Pixel support, so the "Donate" Conversions API event
// fired from here is the only Meta signal a donation ever produces.
//
// Plain JavaScript, not TypeScript: the Workers upload API used by cloudflare_worker_version
// has no build step, so only `application/javascript+module` modules can be uploaded.
//
// env bindings (see givebutter_webhook.tf):
//   POSTHOG_HOST, POSTHOG_SECRET_KEY, META_PIXEL_ID, META_PIXEL_KEY
//   POSTHOG_EVENT_NAME, POSTHOG_FALLBACK_DISTINCT_ID - both optional
//   GIVEBUTTER_WEBHOOK_SIGNING_SECRET - the signing secret shown in the Givebutter dashboard
//     (webhook -> View). Givebutter sends it back verbatim on a header literally called
//     "Signature" - not HMAC-signed, just a shared secret compared for equality:
//     https://help.givebutter.com/en/articles/8828428

const BLANK_SENTINELS = new Set([
  "none",
  "null",
  "nil",
  "undefined",
  "nan",
  "n/a",
  "na",
  "-",
  "false",
  "0",
]);
const UNRENDERED_TEMPLATE_PATTERN = /^[{[<].*[}\]>]$/;
const FBC_WIRE_FORMAT_PATTERN = /^fb\.[0-9]\./;
const CARRIER_KEYS = ["utm_term", "utm_content", "utm_source"];
const UTM_ALIAS_KEYS = new Set([
  "source",
  "medium",
  "campaign",
  "name",
  "term",
  "content",
  "id",
]);

// TODO we should add a test suite assertion to ensure this value is kept in sync with facebook.py
const META_GRAPH_API_VERSION = "v21.0";
const DONATION_PAGE_URL = "https://app.example.org/watch";

// ---------------------------------------------------------------------
//  Blank / UTM parsing helpers
// ---------------------------------------------------------------------

function blank(value) {
  const s = String(value ?? "")
    .trim()
    .toLowerCase();
  if (s === "") return true;
  if (BLANK_SENTINELS.has(s)) return true;
  return UNRENDERED_TEMPLATE_PATTERN.test(s);
}

function canonicalUtmKey(rawKey) {
  const key = String(rawKey)
    .trim()
    .toLowerCase()
    .replaceAll("-", "_")
    .replaceAll(" ", "_");

  if (UTM_ALIAS_KEYS.has(key)) {
    return key === "name" ? "utm_campaign" : `utm_${key}`;
  }
  if (["referer", "referer_url", "referrer_url"].includes(key))
    return "referrer";
  return key;
}

function parseUtms(raw) {
  const out = {};
  if (raw == null) return out;

  if (Array.isArray(raw)) {
    for (const entry of raw) {
      if (typeof entry !== "object" || entry === null) continue;
      const key = entry.key ?? entry.name ?? entry.title ?? entry.parameter;
      const value = entry.value;
      if (blank(key) || blank(value)) continue;
      out[canonicalUtmKey(String(key))] = String(value).trim();
    }
    return out;
  }

  if (typeof raw === "string") {
    if (blank(raw)) return out;
    const params = new URLSearchParams(raw.replace(/^\?/, ""));
    params.forEach((value, key) => {
      if (blank(key) || blank(value)) return;
      out[canonicalUtmKey(key)] = value.trim();
    });
    return out;
  }

  if (typeof raw === "object") {
    for (const [key, value] of Object.entries(raw)) {
      if (blank(value)) continue;
      out[canonicalUtmKey(key)] = String(value).trim();
    }
  }

  return out;
}

// ---------------------------------------------------------------------
//  PostHog event
// ---------------------------------------------------------------------

function extractCarriers(utms) {
  const carrier = (key) => (blank(utms[key]) ? null : utms[key]);
  return {
    posthogDistinctId: carrier("utm_term"),
    orderId: carrier("utm_content"),
    facebookClickId: carrier("utm_source"),
  };
}

function lineItemTotals(transactions) {
  const descriptions = [];
  let donationTotal = 0;
  let ticketTotal = 0;

  for (const transaction of transactions ?? []) {
    for (const lineItem of transaction?.line_items ?? []) {
      const subtype = String(lineItem?.subtype ?? "").toLowerCase();
      const total = Number(lineItem?.total ?? 0);
      if (subtype === "donation") donationTotal += total;
      if (subtype === "ticket") ticketTotal += total;
      descriptions.push(String(lineItem?.description ?? ""));
    }
  }

  return { descriptions, donationTotal, ticketTotal };
}

function customFieldProperties(customFields) {
  const out = {};
  for (const field of customFields ?? []) {
    const title = String(field?.title ?? "");
    if (!title || blank(field?.value)) continue;
    out[`gb_cf_${title.trim().toLowerCase().replaceAll(" ", "_")}`] =
      field.value;
  }
  return out;
}

function resolveDistinctId(data, carriers, env) {
  if (!blank(carriers.posthogDistinctId))
    return { id: carriers.posthogDistinctId, source: "utm_term" };
  if (!blank(env.POSTHOG_FALLBACK_DISTINCT_ID))
    return { id: env.POSTHOG_FALLBACK_DISTINCT_ID, source: "input" };
  if (!blank(data.email))
    return { id: String(data.email).trim().toLowerCase(), source: "email" };
  if (!blank(data.id)) return { id: String(data.id), source: "transaction_id" };
  return { id: null, source: null };
}

function buildPostHogEvent(body, env) {
  const data = body?.data;
  if (!data) return { ok: false, error: 'No "data" object on the payload' };

  const utms = parseUtms(data.utm_parameters);
  const addr = data.address ?? {};
  const givingSpace = data.giving_space ?? {};
  const carriers = extractCarriers(utms);
  const { descriptions, donationTotal, ticketTotal } = lineItemTotals(
    data.transactions,
  );

  const properties = {
    givebutter_event: body?.event,
    transaction_id: data.id,
    status: data.status,
    session_id: data.session_id,
    external_id: data.external_id,
    transacted_at: data.transacted_at,

    givebutter_campaign_id: data.campaign_id,
    givebutter_campaign_code: data.campaign_code,
    givebutter_team_id: data.team_id,
    givebutter_member_id: data.member_id,
    givebutter_fund_id: data.fund_id,
    givebutter_fund_code: data.fund_code,
    givebutter_plan_id: data.plan_id,
    is_recurring: !blank(data.plan_id),

    // Givebutter sends MAJOR units (250 = $250.00), not cents
    amount: Number(data.amount ?? 0),
    donated: Number(data.donated ?? 0),
    fee: Number(data.fee ?? 0),
    fee_covered: Number(data.fee_covered ?? 0),
    payout: Number(data.payout ?? 0),
    donor_covered_fee: Number(data.fee_covered ?? 0) > 0,
    currency: data.currency,
    payment_method: data.payment_method ?? data.method,

    donor_email: data.email,
    donor_company: data.company,
    communication_opt_in: data.communication_opt_in,
    donor_country: addr.country,
    donor_state: addr.state,
    donor_city: addr.city,
    donor_zip: addr.zipcode,

    giving_space_name: givingSpace.name,
    has_message: !blank(givingSpace.message),

    has_posthog_id: !blank(carriers.posthogDistinctId),
    has_order_id: !blank(carriers.orderId),
    has_fbclid: !blank(carriers.facebookClickId),

    line_items: descriptions,
    donation_total: donationTotal,
    ticket_total: ticketTotal,

    ...customFieldProperties(data.custom_fields),
  };

  if (!blank(carriers.orderId)) properties.order_id = carriers.orderId;

  if (!blank(carriers.facebookClickId)) {
    if (FBC_WIRE_FORMAT_PATTERN.test(carriers.facebookClickId)) {
      properties.fbc = carriers.facebookClickId;
    } else {
      properties.fbclid = carriers.facebookClickId;
    }
    properties.paid_click = true;
  }

  const realUtms = {};
  for (const [key, value] of Object.entries(utms)) {
    if (CARRIER_KEYS.includes(key)) continue;
    realUtms[key] = value;
    properties[key] = value;
  }
  if (!blank(realUtms.referrer)) properties.$referrer = realUtms.referrer;

  const { id: distinctId, source: distinctSource } = resolveDistinctId(
    data,
    carriers,
    env,
  );
  if (blank(distinctId)) {
    return {
      ok: false,
      error:
        "No usable distinct_id (utm_term, email and transaction id all empty)",
    };
  }
  properties.distinct_id_source = distinctSource;

  const personSet = {
    email: data.email,
    first_name: data.first_name,
    last_name: data.last_name,
    name: `${data.first_name ?? ""} ${data.last_name ?? ""}`.trim(),
    phone: data.phone,
    is_donor: true,
  };
  if (!blank(carriers.orderId)) personSet.last_order_id = carriers.orderId;
  properties.$set = personSet;

  const setOnce = {};
  for (const [key, value] of Object.entries(realUtms))
    setOnce[`$initial_${key}`] = value;
  properties.$set_once = setOnce;

  const eventName =
    env.POSTHOG_EVENT_NAME ||
    `givebutter_${String(body?.event ?? "webhook").replaceAll(".", "_")}`;

  return {
    ok: true,
    data,
    carriers,
    event: { event: eventName, distinct_id: distinctId, properties },
  };
}

async function sendToPostHog(env, phEvent) {
  const response = await fetch(`${env.POSTHOG_HOST}/i/v0/e/`, {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: JSON.stringify({ api_key: env.POSTHOG_SECRET_KEY, ...phEvent }),
  });

  if (!response.ok) {
    console.error(
      "posthog capture failed",
      response.status,
      await response.text(),
    );
  }
}

// ---------------------------------------------------------------------
//  Meta Conversions API
// ---------------------------------------------------------------------

async function sha256Hex(value) {
  const bytes = new TextEncoder().encode(value);
  const digest = await crypto.subtle.digest("SHA-256", bytes);
  return Array.from(new Uint8Array(digest))
    .map((b) => b.toString(16).padStart(2, "0"))
    .join("");
}

async function buildMetaUserData(data, carriers, request) {
  const userData = {
    client_ip_address: request.headers.get("cf-connecting-ip") ?? undefined,
    client_user_agent: request.headers.get("user-agent") ?? undefined,
  };

  if (!blank(data.email))
    userData.em = [await sha256Hex(data.email.trim().toLowerCase())];

  // only a fully-formed `fb.<subdomainIndex>.<clickTime>.<fbclid>` value is usable - a bare
  // fbclid needs a click timestamp to be valid, and guessing "now" would misattribute it
  if (
    !blank(carriers.facebookClickId) &&
    FBC_WIRE_FORMAT_PATTERN.test(carriers.facebookClickId)
  ) {
    userData.fbc = carriers.facebookClickId;
  }

  return userData;
}

async function sendToMeta(env, { data, carriers }, request) {
  const isQrDonation = parseUtms(data.utm_parameters).utm_medium === "qr";

  // we receive *all* givebutter events, some which are completely unrelated to web donations
  // for this reason, we exclude any events that do not have a valid order ID unless it's a QR code which would most likely be from someone scanning the code while using the app
  //
  // our donation embeds always carry the app order ID in utm_content
  // qr donations are also eligible without a app order marker
  // TODO we should pass url through specific error
  if (blank(carriers.orderId) && !isQrDonation) return;

  const donationValue = Number(data.amount ?? data.donated ?? 0);
  const event = {
    event_name: "Donate",
    event_time: data.transacted_at
      ? Math.floor(Date.parse(data.transacted_at) / 1000)
      : Math.floor(Date.now() / 1000),
    action_source: "website",
    // meta ads requires a source URL for website events; donations almost always happen on /watch
    event_source_url: DONATION_PAGE_URL,
    event_id: data.id ? String(data.id) : undefined,
    user_data: await buildMetaUserData(data, carriers, request),
    custom_data: {
      currency: data.currency ?? "USD",
      value: donationValue,
    },
  };

  const url = `https://graph.facebook.com/${META_GRAPH_API_VERSION}/${env.META_PIXEL_ID}/events`;
  const response = await fetch(url, {
    method: "POST",
    headers: {
      "content-type": "application/json",
      authorization: `Bearer ${env.META_PIXEL_KEY}`,
    },
    body: JSON.stringify({ data: [event] }),
  });

  if (!response.ok) {
    throw new Error(
      `meta capi event failed: ${response.status} ${await response.text()}`,
    );
  }
}

// ---------------------------------------------------------------------
//  Request handling
// ---------------------------------------------------------------------

// hashing both sides before comparing avoids leaking the secret through a short-circuiting
// `===` on the raw strings - this endpoint is public and this header is the only auth we get
async function signatureMatches(provided, expected) {
  const [providedHash, expectedHash] = await Promise.all([
    sha256Hex(provided),
    sha256Hex(expected),
  ]);
  return providedHash === expectedHash;
}

export default {
  async fetch(request, env) {
    if (request.method !== "POST") {
      return new Response("Method not allowed", { status: 405 });
    }

    if (blank(env.GIVEBUTTER_WEBHOOK_SIGNING_SECRET)) {
      console.error("givebutter webhook signing secret not configured");
      return new Response("Server misconfigured", { status: 500 });
    }

    if (blank(env.META_PIXEL_ID) || blank(env.META_PIXEL_KEY)) {
      console.error("meta pixel id/key not configured");
      return new Response("Server misconfigured", { status: 500 });
    }

    // Givebutter's "Signature" header is the signing secret sent back verbatim, not an
    // HMAC digest - see the GIVEBUTTER_WEBHOOK_SIGNING_SECRET comment at the top of the file
    const providedSignature = request.headers.get("signature");
    if (
      blank(providedSignature) ||
      !(await signatureMatches(
        providedSignature,
        env.GIVEBUTTER_WEBHOOK_SIGNING_SECRET,
      ))
    ) {
      console.warn("incoming request denied due to bad signature header");
      return new Response("Unauthorized", { status: 401 });
    }

    const body = await request.json();
    const result = buildPostHogEvent(body, env);
    if (!result.ok) {
      return Response.json({ error: result.error }, { status: 400 });
    }

    await Promise.all([
      sendToPostHog(env, result.event),
      sendToMeta(env, result, request),
    ]);

    return Response.json({ ok: true });
  },
};
