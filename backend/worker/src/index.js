const json = (data, status = 200, headers = {}) =>
  new Response(JSON.stringify(data), {
    status,
    headers: {
      "content-type": "application/json; charset=utf-8",
      "cache-control": "no-store",
      ...headers,
    },
  });

function toHex(buffer) {
  return [...new Uint8Array(buffer)].map((b) => b.toString(16).padStart(2, "0")).join("");
}

function utcSignedDate(now = new Date()) {
  const parts = new Intl.DateTimeFormat("en-GB", {
    timeZone: "UTC", year: "2-digit", month: "2-digit", day: "2-digit",
    hour: "2-digit", minute: "2-digit", second: "2-digit", hourCycle: "h23",
  }).formatToParts(now);
  const v = Object.fromEntries(parts.map((p) => [p.type, p.value]));
  return `${v.year}${v.month}${v.day}T${v.hour}${v.minute}${v.second}Z`;
}

async function hmacAuthorization(method, url, accessKey, secretKey) {
  const signedDate = utcSignedDate();
  const message = signedDate + method.toUpperCase() + url.pathname + url.search;
  const key = await crypto.subtle.importKey(
    "raw", new TextEncoder().encode(secretKey),
    { name: "HMAC", hash: "SHA-256" }, false, ["sign"],
  );
  const signature = toHex(await crypto.subtle.sign(
    "HMAC", key, new TextEncoder().encode(message),
  ));
  return `CEA algorithm=HmacSHA256,access-key=${accessKey},signed-date=${signedDate},signature=${signature}`;
}

function normalizeOffer(item) {
  if (!item || typeof item !== "object") return null;
  if (item.id === undefined || item.id === null ||
      typeof item.title !== "string" || !item.title.trim() ||
      !Number.isSafeInteger(item.price) || item.price < 0 ||
      typeof item.productUrl !== "string") return null;

  let productUrl;
  try {
    productUrl = new URL(item.productUrl);
    if (productUrl.protocol !== "https:") return null;
  } catch {
    return null;
  }

  const shippingKnown = item.shippingKnown === true;
  const shipping = shippingKnown ? item.shipping : null;
  if (shippingKnown && (!Number.isSafeInteger(shipping) || shipping < 0)) return null;

  return {
    id: String(item.id),
    title: item.title.trim(),
    model: typeof item.model === "string" ? item.model : "",
    price: item.price,
    shipping,
    totalPrice: shippingKnown ? item.price + shipping : null,
    shippingKnown,
    merchant: typeof item.merchant === "string" ? item.merchant : "",
    productUrl: productUrl.toString(),
    source: typeof item.source === "string" ? item.source : "제휴 데이터 제공처",
    updatedAt: typeof item.updatedAt === "string" ? item.updatedAt : new Date().toISOString(),
  };
}

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    if (request.method !== "GET") return json({ error: "method_not_allowed" }, 405);
    if (url.pathname === "/health") {
      return json({ status: "ok", service: "choigawon-api", version: 3 });
    }
    if (url.pathname !== "/v1/search") return json({ error: "not_found" }, 404);

    const query = (url.searchParams.get("q") || "").trim();
    if (query.length < 2 || query.length > 100) {
      return json({ error: "invalid_query", message: "검색어는 2~100자여야 합니다." }, 400);
    }

    // A provider must be explicitly configured. No guessed endpoint or mock prices.
    if (!env.UPSTREAM_SEARCH_URL || !env.UPSTREAM_ACCESS_KEY || !env.UPSTREAM_SECRET_KEY) {
      return json({
        error: "provider_not_configured",
        message: "승인된 상품 데이터 제공처와 서버 인증정보가 아직 연결되지 않았습니다.",
        items: [],
      }, 503);
    }

    let upstreamUrl;
    try {
      upstreamUrl = new URL(env.UPSTREAM_SEARCH_URL);
      if (upstreamUrl.protocol !== "https:") throw new Error("HTTPS required");
      upstreamUrl.searchParams.set(env.UPSTREAM_QUERY_PARAM || "q", query);
    } catch {
      return json({ error: "invalid_provider_configuration", items: [] }, 500);
    }

    const cacheKey = new Request(new URL(
      `/v1/search?q=${encodeURIComponent(query)}`, url.origin,
    ));
    const cached = await caches.default.match(cacheKey);
    if (cached) return cached;

    try {
      const headers = { accept: "application/json" };
      if (env.UPSTREAM_AUTH_MODE === "coupang_hmac") {
        headers.Authorization = await hmacAuthorization(
          "GET", upstreamUrl, env.UPSTREAM_ACCESS_KEY, env.UPSTREAM_SECRET_KEY,
        );
      } else {
        headers[env.UPSTREAM_AUTH_HEADER || "Authorization"] =
          (env.UPSTREAM_AUTH_PREFIX ?? "Bearer ") + env.UPSTREAM_SECRET_KEY;
      }

      const upstream = await fetch(upstreamUrl.toString(), {
        headers, signal: AbortSignal.timeout(8000),
      });
      if (!upstream.ok) {
        return json({ error: "provider_error", providerStatus: upstream.status, items: [] }, 502);
      }

      const payload = await upstream.json();
      const rawItems = Array.isArray(payload) ? payload : payload.items;
      if (!Array.isArray(rawItems)) {
        return json({ error: "invalid_provider_schema", items: [] }, 502);
      }
      const items = rawItems.map(normalizeOffer).filter(Boolean);
      const response = json({ query, count: items.length, items }, 200, {
        "cache-control": "public, max-age=0, s-maxage=1800",
      });
      await caches.default.put(cacheKey, response.clone());
      return response;
    } catch {
      return json({ error: "provider_unavailable", items: [] }, 502);
    }
  },
};
