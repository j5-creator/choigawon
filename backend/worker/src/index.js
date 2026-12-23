const json = (data, status = 200, headers = {}) =>
  new Response(JSON.stringify(data), {
    status,
    headers: {
      "content-type": "application/json; charset=utf-8",
      "cache-control": "no-store",
      ...headers,
    },
  });

function hex(bytes) {
  return [...new Uint8Array(bytes)].map((b) => b.toString(16).padStart(2, "0")).join("");
}

function coupangSignedDate(now = new Date()) {
  const parts = new Intl.DateTimeFormat("en-GB", {
    timeZone: "UTC",
    year: "2-digit",
    month: "2-digit",
    day: "2-digit",
    hour: "2-digit",
    minute: "2-digit",
    second: "2-digit",
    hourCycle: "h23",
  }).formatToParts(now);
  const v = Object.fromEntries(parts.map((p) => [p.type, p.value]));
  return `${v.year}${v.month}${v.day}T${v.hour}${v.minute}${v.second}Z`;
}

async function coupangAuthorization(method, url, accessKey, secretKey, now = new Date()) {
  const signedDate = coupangSignedDate(now);
  const message = signedDate + method.toUpperCase() + url.pathname + url.search;
  const key = await crypto.subtle.importKey(
    "raw",
    new TextEncoder().encode(secretKey),
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const signature = hex(await crypto.subtle.sign("HMAC", key, new TextEncoder().encode(message)));
  return `CEA algorithm=HmacSHA256,access-key=${accessKey},signed-date=${signedDate},signature=${signature}`;
}

function validCoupangProduct(item) {
  if (!item || typeof item !== "object") return false;
  if (item.productId === undefined || item.productId === null) return false;
  if (typeof item.productName !== "string" || !item.productName.trim()) return false;
  if (!Number.isSafeInteger(item.productPrice) || item.productPrice < 0) return false;
  try {
    return new URL(item.productUrl).protocol === "https:";
  } catch {
    return false;
  }
}

async function searchCoupang(query, env) {
  const endpoint = env.COUPANG_SEARCH_URL ||
    "https://api-gateway.coupang.com/v2/providers/affiliate_open_api/apis/openapi/products/search";
  const upstreamUrl = new URL(endpoint);
  if (upstreamUrl.protocol !== "https:") throw new Error("HTTPS required");
  upstreamUrl.searchParams.set("keyword", query);
  upstreamUrl.searchParams.set("limit", "10");

  const headers = {
    accept: "application/json",
    Authorization: await coupangAuthorization(
      "GET",
      upstreamUrl,
      env.COUPANG_ACCESS_KEY,
      env.COUPANG_SECRET_KEY,
    ),
  };
  const upstream = await fetch(upstreamUrl.toString(), {
    headers,
    signal: AbortSignal.timeout(8000),
  });
  if (!upstream.ok) {
    return json({ error: "provider_error", providerStatus: upstream.status, items: [] }, 502);
  }

  let payload;
  try {
    payload = await upstream.json();
  } catch {
    return json({ error: "invalid_provider_response", items: [] }, 502);
  }
  if (payload.rCode !== "0") {
    return json({
      error: "provider_error",
      message: typeof payload.rMessage === "string" ? payload.rMessage : "쿠팡 검색 API 오류",
      items: [],
    }, 502);
  }
  const rawItems = payload?.data?.productData;
  if (!Array.isArray(rawItems)) {
    return json({ error: "invalid_provider_schema", items: [] }, 502);
  }

  const items = rawItems.filter(validCoupangProduct).map((item) => {
    const shippingKnown = item.isFreeShipping === true;
    const shipping = shippingKnown ? 0 : null;
    return {
      id: String(item.productId),
      title: item.productName,
      model: "",
      price: item.productPrice,
      shipping,
      totalPrice: shippingKnown ? item.productPrice : null,
      shippingKnown,
      merchant: "쿠팡",
      productUrl: item.productUrl,
      source: "쿠팡 파트너스 API",
      updatedAt: new Date().toISOString(),
      isRocket: item.isRocket === true,
      isFreeShipping: item.isFreeShipping === true,
      imageUrl: typeof item.productImage === "string" ? item.productImage : null,
    };
  });

  return json(
    { query, count: items.length, items },
    200,
    { "cache-control": "public, max-age=0, s-maxage=3600" },
  );
}

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    if (request.method !== "GET") return json({ error: "method_not_allowed" }, 405);
    if (url.pathname === "/health") {
      return json({ status: "ok", service: "choigawon-api", version: 2 });
    }
    if (url.pathname !== "/v1/search") return json({ error: "not_found" }, 404);

    const query = (url.searchParams.get("q") || "").trim();
    if (query.length < 2 || query.length > 100) {
      return json({ error: "invalid_query", message: "검색어는 2~100자여야 합니다." }, 400);
    }
    if (!env.COUPANG_ACCESS_KEY || !env.COUPANG_SECRET_KEY) {
      return json({
        error: "provider_not_configured",
        message: "쿠팡 파트너스 API 인증 정보가 아직 연결되지 않았습니다.",
        items: [],
      }, 503);
    }

    // Coupang Partners Search API has a strict hourly quota. Cache identical
    // keyword searches at the edge for one hour to avoid wasting search calls.
    const cacheKey = new Request(new URL(`/v1/search?q=${encodeURIComponent(query)}`, url.origin));
    const cache = caches.default;
    const cached = await cache.match(cacheKey);
    if (cached) return cached;

    try {
      const response = await searchCoupang(query, env);
      if (response.status === 200) {
        await cache.put(cacheKey, response.clone());
      }
      return response;
    } catch {
      return json({ error: "provider_unavailable", items: [] }, 502);
    }
  },
};
