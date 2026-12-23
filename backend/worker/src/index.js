const json = (data, status = 200, headers = {}) =>
  new Response(JSON.stringify(data), {
    status,
    headers: {
      "content-type": "application/json; charset=utf-8",
      "cache-control": "no-store",
      ...headers,
    },
  });

const HOUR_MS = 60 * 60 * 1000;

export class CoupangSearchLimiter {
  constructor(state) {
    this.state = state;
  }

  async fetch(request) {
    const url = new URL(request.url);
    const bucket = url.searchParams.get("bucket") || "search";
    const limit = Number(url.searchParams.get("limit") || 10);
    if (!["search", "deeplink"].includes(bucket) ||
        !Number.isSafeInteger(limit) || limit < 1 || limit > 100) {
      return json({ allowed: false, error: "invalid_limiter_request" }, 400);
    }

    const key = `timestamps:${bucket}`;
    const now = Date.now();
    let result;
    await this.state.storage.transaction(async (txn) => {
      const previous = (await txn.get(key)) || [];
      const recent = previous.filter((stamp) =>
        Number.isFinite(stamp) && now - stamp < HOUR_MS
      );
      if (recent.length >= limit) {
        result = {
          allowed: false,
          retryAfterSeconds: Math.max(
            1, Math.ceil((recent[0] + HOUR_MS - now) / 1000),
          ),
        };
        await txn.put(key, recent);
        return;
      }
      recent.push(now);
      await txn.put(key, recent);
      result = { allowed: true, remaining: limit - recent.length };
    });
    return json(result, result.allowed ? 200 : 429);
  }
}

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

async function coupangAuthorization(method, url, accessKey, secretKey) {
  const signedDate = utcSignedDate();
  const message = signedDate + method.toUpperCase() + url.pathname + url.search.slice(1);
  const key = await crypto.subtle.importKey(
    "raw", new TextEncoder().encode(secretKey),
    { name: "HMAC", hash: "SHA-256" }, false, ["sign"],
  );
  const signature = toHex(await crypto.subtle.sign(
    "HMAC", key, new TextEncoder().encode(message),
  ));
  return `CEA algorithm=HmacSHA256,access-key=${accessKey},signed-date=${signedDate},signature=${signature}`;
}

function normalizeCoupangProduct(item) {
  if (!item || typeof item !== "object" ||
      item.productId === undefined || item.productId === null ||
      typeof item.productName !== "string" || !item.productName.trim() ||
      !Number.isSafeInteger(item.productPrice) || item.productPrice < 0 ||
      typeof item.productUrl !== "string") return null;

  let productUrl;
  try {
    productUrl = new URL(item.productUrl);
    if (productUrl.protocol !== "https:" ||
        !/(^|\.)coupang\.com$/i.test(productUrl.hostname)) return null;
  } catch {
    return null;
  }

  return {
    id: String(item.productId),
    title: item.productName.trim(),
    model: "",
    price: item.productPrice,
    shipping: null,
    totalPrice: null,
    shippingKnown: false,
    merchant: "쿠팡",
    productUrl: productUrl.toString(),
    affiliateUrl: null,
    isAffiliateLink: false,
    source: "쿠팡 파트너스 API",
    updatedAt: new Date().toISOString(),
    imageUrl: (() => {
      if (typeof item.productImage !== "string") return null;
      try {
        const image = new URL(item.productImage);
        return image.protocol === "https:" &&
          (image.hostname === "coupangcdn.com" ||
            image.hostname.endsWith(".coupangcdn.com"))
          ? image.toString()
          : null;
      } catch {
        return null;
      }
    })(),
    isRocket: item.isRocket === true,
  };
}

async function consumeQuota(env, bucket, limit) {
  if (!env.COUPANG_LIMITER) return { allowed: false, error: "limiter_missing" };
  const id = env.COUPANG_LIMITER.idFromName("global-coupang-partners");
  const stub = env.COUPANG_LIMITER.get(id);
  const response = await stub.fetch(
    `https://limiter.internal/consume?bucket=${bucket}&limit=${limit}`,
  );
  const data = await response.json();
  return response.ok ? data : { allowed: false, ...data };
}

async function createAffiliateLinks(items, env) {
  const sourceUrls = items.map((item) => item.productUrl);
  if (sourceUrls.length === 0) return items;

  // Keep deeplink calls under an independent rolling-hour budget.
  const quota = await consumeQuota(env, "deeplink", 100);
  if (!quota.allowed) return items;

  const endpoint = new URL(
    "https://api-gateway.coupang.com/v2/providers/affiliate_open_api/apis/openapi/v1/deeplink",
  );
  const response = await fetch(endpoint.toString(), {
    method: "POST",
    headers: {
      Authorization: await coupangAuthorization(
        "POST", endpoint, env.COUPANG_ACCESS_KEY, env.COUPANG_SECRET_KEY,
      ),
      "Content-Type": "application/json;charset=UTF-8",
      Accept: "application/json",
    },
    body: JSON.stringify({ coupangUrls: sourceUrls }),
    signal: AbortSignal.timeout(10000),
  });
  if (!response.ok) return items;

  let payload;
  try {
    payload = await response.json();
  } catch {
    return items;
  }
  if (String(payload?.rCode ?? "0") !== "0" || !Array.isArray(payload?.data)) {
    return items;
  }

  const linksByOriginal = new Map();
  for (const link of payload.data) {
    if (typeof link?.shortenUrl !== "string") continue;
    try {
      const shortUrl = new URL(link.shortenUrl);
      if (shortUrl.protocol !== "https:" ||
          !/(^|\.)link\.coupang\.com$/i.test(shortUrl.hostname)) continue;
      if (typeof link.originalUrl === "string") {
        linksByOriginal.set(link.originalUrl, shortUrl.toString());
      }
    } catch {
      // Ignore malformed provider URLs.
    }
  }

  // If the provider omits originalUrl, only use a one-to-one ordered response.
  const orderedLinks = payload.data.length === items.length
    ? payload.data.map((entry) => {
        try {
          const value = new URL(entry.shortenUrl);
          return value.protocol === "https:" &&
            /(^|\.)link\.coupang\.com$/i.test(value.hostname)
            ? value.toString() : null;
        } catch {
          return null;
        }
      })
    : [];

  return items.map((item, index) => {
    const affiliateUrl = linksByOriginal.get(item.productUrl) || orderedLinks[index] || null;
    return {
      ...item,
      affiliateUrl,
      isAffiliateLink: affiliateUrl !== null,
    };
  });
}

async function searchCoupang(query, env) {
  const endpoint = new URL(
    "https://api-gateway.coupang.com/v2/providers/affiliate_open_api/apis/openapi/products/search",
  );
  endpoint.searchParams.set("keyword", query);
  endpoint.searchParams.set("limit", "10");

  const response = await fetch(endpoint.toString(), {
    method: "GET",
    headers: {
      Authorization: await coupangAuthorization(
        "GET", endpoint, env.COUPANG_ACCESS_KEY, env.COUPANG_SECRET_KEY,
      ),
      "Content-Type": "application/json;charset=UTF-8",
      Accept: "application/json",
    },
    signal: AbortSignal.timeout(10000),
  });

  if (!response.ok) {
    return json({ error: "provider_error", providerStatus: response.status, items: [] }, 502);
  }

  let payload;
  try {
    payload = await response.json();
  } catch {
    return json({ error: "invalid_provider_response", items: [] }, 502);
  }

  if (String(payload?.rCode ?? "0") !== "0") {
    return json({
      error: "provider_error",
      message: typeof payload?.rMessage === "string" ? payload.rMessage : "쿠팡 파트너스 API 오류",
      items: [],
    }, 502);
  }

  const rawItems = payload?.data?.productData;
  if (!Array.isArray(rawItems)) {
    return json({ error: "invalid_provider_schema", items: [] }, 502);
  }

  const products = rawItems.map(normalizeCoupangProduct).filter(Boolean);
  const items = await createAffiliateLinks(products, env);
  return json({ query, count: items.length, items }, 200, {
    "cache-control": "public, max-age=0, s-maxage=3600",
  });
}

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    if (url.pathname === "/health" && request.method === "GET") {
      return json({ status: "ok", service: "choigawon-api", version: 6 });
    }
    if (url.pathname !== "/v1/search") return json({ error: "not_found" }, 404);
    if (request.method !== "GET") return json({ error: "method_not_allowed" }, 405);

    const query = (url.searchParams.get("q") || "").trim();
    if (query.length < 2 || query.length > 100) {
      return json({ error: "invalid_query", message: "검색어는 2~100자여야 합니다." }, 400);
    }

    if (!env.COUPANG_ACCESS_KEY || !env.COUPANG_SECRET_KEY) {
      return json({
        error: "provider_not_configured",
        message: "쿠팡 파트너스 API 인증정보가 아직 연결되지 않았습니다.",
        items: [],
      }, 503);
    }

    const cacheKey = new Request(new URL(
      `/v1/search?q=${encodeURIComponent(query)}`, url.origin,
    ));
    const cached = await caches.default.match(cacheKey);
    if (cached) return cached;

    try {
      const quota = await consumeQuota(env, "search", 10);
      if (!quota.allowed) {
        return json({
          error: "search_quota_reached",
          message: "쿠팡 검색 API의 시간당 호출 한도에 도달했습니다. 잠시 후 다시 시도해주세요.",
          retryAfterSeconds: quota.retryAfterSeconds ?? 3600,
          items: [],
        }, 429, { "retry-after": String(quota.retryAfterSeconds ?? 3600) });
      }

      const response = await searchCoupang(query, env);
      if (response.status === 200) {
        await caches.default.put(cacheKey, response.clone());
      }
      return response;
    } catch {
      return json({ error: "provider_unavailable", items: [] }, 502);
    }
  },
};
