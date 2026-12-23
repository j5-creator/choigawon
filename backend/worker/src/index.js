const json = (data, status = 200) =>
  new Response(JSON.stringify(data), {
    status,
    headers: {
      "content-type": "application/json; charset=utf-8",
      "cache-control": "no-store",
    },
  });

function validOffer(item) {
  if (!item || typeof item !== "object") return false;
  if (typeof item.id !== "string" || !item.id.trim()) return false;
  if (typeof item.title !== "string" || !item.title.trim()) return false;
  if (!Number.isSafeInteger(item.price) || item.price < 0) return false;
  if (!Number.isSafeInteger(item.shipping) || item.shipping < 0) return false;
  try {
    return new URL(item.productUrl).protocol === "https:";
  } catch {
    return false;
  }
}

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    if (request.method !== "GET") {
      return json({ error: "method_not_allowed" }, 405);
    }

    if (url.pathname === "/health") {
      return json({ status: "ok", service: "choigawon-api", version: 1 });
    }

    if (url.pathname !== "/v1/search") {
      return json({ error: "not_found" }, 404);
    }

    const query = (url.searchParams.get("q") || "").trim();
    if (query.length < 2 || query.length > 100) {
      return json({ error: "invalid_query", message: "검색어는 2~100자여야 합니다." }, 400);
    }

    // No upstream means no real prices are shown. Never substitute sample prices.
    if (!env.UPSTREAM_SEARCH_URL || !env.UPSTREAM_API_KEY) {
      return json({
        error: "provider_not_configured",
        message: "실제 상품 데이터 제공처가 아직 연결되지 않았습니다.",
        items: [],
      }, 503);
    }

    let upstreamUrl;
    try {
      upstreamUrl = new URL(env.UPSTREAM_SEARCH_URL);
      if (upstreamUrl.protocol !== "https:") throw new Error("HTTPS required");
      upstreamUrl.searchParams.set("q", query);
    } catch {
      return json({ error: "invalid_provider_configuration" }, 500);
    }

    const authHeader = env.UPSTREAM_AUTH_HEADER || "Authorization";
    const authPrefix = env.UPSTREAM_AUTH_PREFIX ?? "Bearer ";
    let upstream;
    try {
      upstream = await fetch(upstreamUrl.toString(), {
        headers: {
          accept: "application/json",
          [authHeader]: authPrefix + env.UPSTREAM_API_KEY,
        },
        signal: AbortSignal.timeout(8000),
      });
    } catch {
      return json({ error: "provider_unavailable", items: [] }, 502);
    }

    if (!upstream.ok) {
      return json({ error: "provider_error", providerStatus: upstream.status, items: [] }, 502);
    }

    let payload;
    try {
      payload = await upstream.json();
    } catch {
      return json({ error: "invalid_provider_response", items: [] }, 502);
    }

    const rawItems = Array.isArray(payload) ? payload : payload.items;
    if (!Array.isArray(rawItems)) {
      return json({ error: "invalid_provider_schema", items: [] }, 502);
    }

    const items = rawItems
      .filter(validOffer)
      .slice(0, 50)
      .map((item) => ({
        id: item.id,
        title: item.title,
        model: typeof item.model === "string" ? item.model : "",
        price: item.price,
        shipping: item.shipping,
        totalPrice: item.price + item.shipping,
        merchant: typeof item.merchant === "string" ? item.merchant : "판매처 정보 없음",
        productUrl: item.productUrl,
        source: typeof item.source === "string" ? item.source : "제휴 데이터",
        updatedAt: typeof item.updatedAt === "string" ? item.updatedAt : new Date().toISOString(),
      }))
      .sort((a, b) => a.totalPrice - b.totalPrice);

    return json({ query, count: items.length, items });
  },
};
