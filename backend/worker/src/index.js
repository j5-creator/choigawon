const json = (data, status = 200, headers = {}) =>
  new Response(JSON.stringify(data), {
    status,
    headers: {
      "content-type": "application/json; charset=utf-8",
      "cache-control": "no-store",
      ...headers,
    },
  });

const SEARCH_LIMIT = 10;
const WINDOW_MS = 60 * 60 * 1000;

export class CoupangSearchLimiter {
  constructor(state) {
    this.state = state;
  }

  async fetch() {
    const now = Date.now();
    let result;
    await this.state.storage.transaction(async (txn) => {
      const previous = (await txn.get("search_timestamps")) || [];
      const recent = previous.filter((stamp) =>
        Number.isFinite(stamp) && now - stamp < WINDOW_MS
      );
      if (recent.length >= SEARCH_LIMIT) {
        result = {
          allowed: false,
          retryAfterSeconds: Math.max(
            1, Math.ceil((recent[0] + WINDOW_MS - now) / 1000),
          ),
        };
        await txn.put("search_timestamps", recent);
        return;
      }
      recent.push(now);
      await txn.put("search_timestamps", recent);
      result = { allowed: true, remaining: SEARCH_LIMIT - recent.length };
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
    if (productUrl.protocol !== "https:") return null;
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
    source: "쿠팡 파트너스 API",
    updatedAt: new Date().toISOString(),
    imageUrl: typeof item.productImage === "string" ? item.productImage : null,
    isRocket: item.isRocket === true,
  };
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

  const items = rawItems.map(normalizeCoupangProduct).filter(Boolean);
  return json({ query, count: items.length, items }, 200, {
    "cache-control": "public, max-age=0, s-maxage=3600",
  });
}

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    if (request.method !== "GET") return json({ error: "method_not_allowed" }, 405);
    if (url.pathname === "/health") {
      return json({ status: "ok", service: "choigawon-api", version: 5 });
    }
    if (url.pathname !== "/v1/search") return json({ error: "not_found" }, 404);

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

    if (!env.COUPANG_LIMITER) {
      return json({
        error: "rate_limiter_not_configured",
        message: "검색 API 호출 한도 보호 장치가 설정되지 않았습니다.",
        items: [],
      }, 503);
    }

    try {
      const limiterId = env.COUPANG_LIMITER.idFromName("global-coupang-search");
      const limiter = env.COUPANG_LIMITER.get(limiterId);
      const quotaResponse = await limiter.fetch("https://limiter.internal/consume");
      const quota = await quotaResponse.json();
      if (!quotaResponse.ok || quota.allowed !== true) {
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
