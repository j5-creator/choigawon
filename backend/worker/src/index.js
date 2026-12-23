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
    const windowMs = Number(url.searchParams.get("windowMs") || HOUR_MS);
    if (!["search", "deeplink", "adpick-search"].includes(bucket) ||
        !Number.isSafeInteger(limit) || limit < 1 || limit > 100 ||
        ![60 * 1000, HOUR_MS].includes(windowMs)) {
      return json({ allowed: false, error: "invalid_limiter_request" }, 400);
    }

    const key = `timestamps:${bucket}`;
    const now = Date.now();
    let result;
    await this.state.storage.transaction(async (txn) => {
      const previous = (await txn.get(key)) || [];
      const recent = previous.filter((stamp) =>
        Number.isFinite(stamp) && now - stamp < windowMs
      );
      if (recent.length >= limit) {
        result = {
          allowed: false,
          retryAfterSeconds: Math.max(
            1, Math.ceil((recent[0] + windowMs - now) / 1000),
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

  const freeShipping = item.isFreeShipping === true;

  return {
    id: String(item.productId),
    title: item.productName.trim(),
    model: "",
    price: item.productPrice,
    // Only an explicit free-shipping flag confirms zero shipping cost.
    // All other cases remain unknown until a reliable shipping quote exists.
    shipping: freeShipping ? 0 : null,
    totalPrice: freeShipping ? item.productPrice : null,
    shippingKnown: freeShipping,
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

async function consumeQuota(env, bucket, limit, windowMs = HOUR_MS) {
  if (!env.COUPANG_LIMITER) return { allowed: false, error: "limiter_missing" };
  const id = env.COUPANG_LIMITER.idFromName("global-coupang-partners");
  const stub = env.COUPANG_LIMITER.get(id);
  const response = await stub.fetch(
    `https://limiter.internal/consume?bucket=${bucket}&limit=${limit}&windowMs=${windowMs}`,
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

  // Never infer affiliate-link ownership from response order.
  // Only an exact originalUrl match can be attached to a product.
  return items.map((item) => {
    const affiliateUrl = linksByOriginal.get(item.productUrl) || null;
    return {
      ...item,
      affiliateUrl,
      isAffiliateLink: affiliateUrl !== null,
    };
  });
}

function parseAdpickPrice(value) {
  if (typeof value === "number" && Number.isSafeInteger(value) && value >= 0) return value;
  if (typeof value !== "string") return null;
  const digits = value.replace(/[^0-9]/g, "");
  if (!digits) return null;
  const amount = Number(digits);
  return Number.isSafeInteger(amount) && amount >= 0 ? amount : null;
}

function normalizeAdpickProduct(item, index) {
  if (!item || typeof item.title !== "string" || !item.title.trim() ||
      typeof item.commissionlink !== "string") return null;
  const price = parseAdpickPrice(item.price);
  if (price === null) return null;
  let affiliateUrl;
  try {
    affiliateUrl = new URL(item.commissionlink);
    if (affiliateUrl.protocol !== "https:" ||
        affiliateUrl.hostname.toLowerCase() !== "link.adpick.co.kr") return null;
  } catch {
    return null;
  }
  let imageUrl = null;
  if (typeof item.photo === "string") {
    try {
      const image = new URL(item.photo);
      if (image.protocol === "https:") imageUrl = image.toString();
    } catch {}
  }
  return {
    id: `adpick:${String(item.cp_code || "mall")}:${index}:${affiliateUrl.pathname}`,
    title: item.title.trim(),
    model: "",
    price,
    // Adpick search does not provide delivery fees, so never invent a total.
    shipping: null,
    totalPrice: null,
    shippingKnown: false,
    priceIsIndicative: true,
    merchant: typeof item.cp_name === "string" ? item.cp_name : "제휴 쇼핑몰",
    productUrl: affiliateUrl.toString(),
    affiliateUrl: affiliateUrl.toString(),
    isAffiliateLink: true,
    source: "ADPICK 제휴 상품검색",
    updatedAt: new Date().toISOString(),
    imageUrl,
    isRocket: false,
  };
}

async function searchAdpick(query, env) {
  const endpoint = new URL(`https://biz.adpick.co.kr/api/${encodeURIComponent(env.ADPICK_API_KEY)}/search`);
  endpoint.searchParams.set("q", query);
  endpoint.searchParams.set("limit", "20");
  const response = await fetch(endpoint.toString(), {
    method: "GET",
    headers: { Accept: "application/json" },
    signal: AbortSignal.timeout(12000),
  });
  if (!response.ok) {
    return json({ error: "provider_error", provider: "adpick", providerStatus: response.status, items: [] }, 502);
  }
  let payload;
  try { payload = await response.json(); } catch {
    return json({ error: "invalid_provider_response", items: [] }, 502);
  }
  if (payload?.success !== true || !Array.isArray(payload?.data)) {
    return json({ error: "provider_error", provider: "adpick", message: "애드픽 상품검색 응답이 올바르지 않습니다.", items: [] }, 502);
  }
  const items = payload.data.map(normalizeAdpickProduct).filter(Boolean);
  // Adpick's published guide treats prices as indicative, omits shipping/options,
  // and does not authorize storing or transforming product data. Do not cache,
  // rank, aggregate, or persist this provider's payload.
  return json({
    query, provider: "adpick", count: items.length,
    priceNotice: "표시 가격은 참고값이며 배송비·옵션·쿠폰이 반영되지 않을 수 있습니다. 구매 페이지에서 최종 금액을 확인하세요.",
    items,
  }, 200, { "cache-control": "no-store" });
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
      return json({ status: "ok", service: "choigawon-api", version: 8, providerConfigured: Boolean(env.ADPICK_API_KEY || (env.COUPANG_ACCESS_KEY && env.COUPANG_SECRET_KEY)), providers: { adpick: Boolean(env.ADPICK_API_KEY), coupang: Boolean(env.COUPANG_ACCESS_KEY && env.COUPANG_SECRET_KEY) } });
    }
    if (url.pathname !== "/v1/search") return json({ error: "not_found" }, 404);
    if (request.method !== "GET") return json({ error: "method_not_allowed" }, 405);

    const query = (url.searchParams.get("q") || "").trim();
    if (query.length < 2 || query.length > 100) {
      return json({ error: "invalid_query", message: "검색어는 2~100자여야 합니다." }, 400);
    }

    if (!env.ADPICK_API_KEY && (!env.COUPANG_ACCESS_KEY || !env.COUPANG_SECRET_KEY)) {
      return json({
        error: "provider_not_configured",
        message: "상품검색 제휴 데이터 제공처가 아직 연결되지 않았습니다.",
        items: [],
      }, 503);
    }

    // ADPICK search responses include mall-specific commission links. Its terms
    // do not permit caching or transformation of the product feed, so this path
    // is deliberately live and uncached. Coupang remains a separate fallback.
    if (env.ADPICK_API_KEY) {
      try {
        const quota = await consumeQuota(env, "adpick-search", 10, 60 * 1000);
        if (!quota.allowed) {
          return json({ error: "search_quota_reached", message: "애드픽 검색 API의 분당 호출 한도에 도달했습니다.", items: [] }, 429);
        }
        return await searchAdpick(query, env);
      } catch {
        return json({ error: "provider_unavailable", provider: "adpick", items: [] }, 502);
      }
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


export { normalizeAdpickProduct, parseAdpickPrice };
