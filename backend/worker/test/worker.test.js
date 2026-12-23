import test from "node:test";
import assert from "node:assert/strict";
import worker from "../src/index.js";

const env = {};

test("health route reports service status", async () => {
  const response = await worker.fetch(new Request("https://api.example/health"), env);
  assert.equal(response.status, 200);
  assert.deepEqual(await response.json(), {
    status: "ok",
    service: "choigawon-api",
    version: 7,
    providerConfigured: false,
  });
});

test("unknown routes return 404", async () => {
  const response = await worker.fetch(new Request("https://api.example/unknown"), env);
  assert.equal(response.status, 404);
});

test("non-GET methods are rejected", async () => {
  const response = await worker.fetch(new Request("https://api.example/v1/search?q=phone", {
    method: "POST",
  }), env);
  assert.equal(response.status, 405);
});

test("short search queries are rejected", async () => {
  const response = await worker.fetch(
    new Request("https://api.example/v1/search?q=a"), env,
  );
  assert.equal(response.status, 400);
  assert.equal((await response.json()).error, "invalid_query");
});

test("search queries longer than 100 characters are rejected", async () => {
  const query = "x".repeat(101);
  const response = await worker.fetch(
    new Request(`https://api.example/v1/search?q=${query}`), env,
  );
  assert.equal(response.status, 400);
  assert.equal((await response.json()).error, "invalid_query");
});

test("missing provider credentials never return mock products", async () => {
  const response = await worker.fetch(
    new Request("https://api.example/v1/search?q=wireless%20headphones"), env,
  );
  assert.equal(response.status, 503);
  const body = await response.json();
  assert.equal(body.error, "provider_not_configured");
  assert.deepEqual(body.items, []);
});

test("Coupang search maps product data and never invents shipping", async () => {
  const originalFetch = globalThis.fetch;
  const originalCaches = globalThis.caches;
  const requestedUrls = [];
  let requestedUrl;
  let authorization;
  let upstreamCall = 0;
  globalThis.caches = {
    default: {
      match: async () => undefined,
      put: async () => {},
    },
  };
  globalThis.fetch = async (url, options) => {
    requestedUrl = new URL(url);
    requestedUrls.push(requestedUrl);
    authorization = options.headers.Authorization;
    upstreamCall += 1;
    if (upstreamCall === 1) {
      return new Response(JSON.stringify({
        rCode: "0",
        rMessage: "success",
        data: { productData: [{
          productId: 12345, productName: "Exact model test product",
          productPrice: 99000, productImage: "https://thumbnail.coupangcdn.com/product.jpg",
          productUrl: "https://www.coupang.com/vp/products/12345",
          isRocket: true, isFreeShipping: true,
        }] },
      }), { status: 200, headers: { "content-type": "application/json" } });
    }
    assert.equal(requestedUrl.pathname,
      "/v2/providers/affiliate_open_api/apis/openapi/v1/deeplink");
    assert.equal(options.method, "POST");
    assert.deepEqual(JSON.parse(options.body).coupangUrls,
      ["https://www.coupang.com/vp/products/12345"]);
    return new Response(JSON.stringify({
      rCode: "0", rMessage: "success",
      data: [{ originalUrl: "https://www.coupang.com/vp/products/12345",
        shortenUrl: "https://link.coupang.com/a/test123" }],
    }), { status: 200, headers: { "content-type": "application/json" } });
  };

  try {
    const response = await worker.fetch(
      new Request("https://api.example/v1/search?q=Exact%20model"),
      {
        COUPANG_ACCESS_KEY: "test-access",
        COUPANG_SECRET_KEY: "test-secret",
        COUPANG_LIMITER: {
          idFromName: () => "global",
          get: () => ({
            fetch: async () => new Response(
              JSON.stringify({ allowed: true, remaining: 9 }),
              { status: 200, headers: { "content-type": "application/json" } },
            ),
          }),
        },
      },
    );
    assert.equal(response.status, 200);
    assert.equal(requestedUrls[0].pathname,
      "/v2/providers/affiliate_open_api/apis/openapi/products/search");
    assert.equal(requestedUrls[1].pathname,
      "/v2/providers/affiliate_open_api/apis/openapi/v1/deeplink");
    assert.equal(requestedUrls[0].searchParams.get("keyword"), "Exact model");
    assert.ok(authorization.includes(",signed-date="));
    assert.match(authorization, /signature=[a-f0-9]{64}$/);

    const body = await response.json();
    assert.equal(body.items.length, 1);
    assert.equal(body.items[0].price, 99000);
    assert.equal(body.items[0].imageUrl, "https://thumbnail.coupangcdn.com/product.jpg");
    assert.equal(body.items[0].shippingKnown, true);
    assert.equal(body.items[0].shipping, 0);
    assert.equal(body.items[0].totalPrice, 99000);
    assert.equal(body.items[0].productUrl, "https://www.coupang.com/vp/products/12345");
    assert.equal(body.items[0].affiliateUrl, "https://link.coupang.com/a/test123");
    assert.equal(body.items[0].isAffiliateLink, true);
    assert.equal(upstreamCall, 2);
  } finally {
    globalThis.fetch = originalFetch;
    if (originalCaches === undefined) delete globalThis.caches;
    else globalThis.caches = originalCaches;
  }
});

test("deeplink quota is checked separately and falls back to the ordinary product URL", async () => {
  const originalFetch = globalThis.fetch;
  const originalCaches = globalThis.caches;
  let upstreamCalls = 0;
  let quotaBuckets = [];
  globalThis.caches = {
    default: { match: async () => undefined, put: async () => {} },
  };
  globalThis.fetch = async () => {
    upstreamCalls += 1;
    return new Response(JSON.stringify({
      rCode: "0",
      data: { productData: [{
        productId: 321, productName: "MODEL-Z headphones",
        productPrice: 50000,
        productUrl: "https://www.coupang.com/vp/products/321",
      }] },
    }), { status: 200, headers: { "content-type": "application/json" } });
  };
  try {
    const response = await worker.fetch(
      new Request("https://api.example/v1/search?q=MODEL-Z"),
      {
        COUPANG_ACCESS_KEY: "test-access",
        COUPANG_SECRET_KEY: "test-secret",
        COUPANG_LIMITER: {
          idFromName: () => "global",
          get: () => ({
            fetch: async (url) => {
              const bucket = new URL(url).searchParams.get("bucket");
              quotaBuckets.push(bucket);
              return bucket === "search"
                ? new Response(JSON.stringify({ allowed: true, remaining: 9 }), { status: 200 })
                : new Response(JSON.stringify({ allowed: false, retryAfterSeconds: 120 }), { status: 429 });
            },
          }),
        },
      },
    );
    assert.equal(response.status, 200);
    const body = await response.json();
    assert.deepEqual(quotaBuckets, ["search", "deeplink"]);
    assert.equal(upstreamCalls, 1);
    assert.equal(body.items[0].isAffiliateLink, false);
    assert.equal(body.items[0].affiliateUrl, null);
    assert.equal(body.items[0].productUrl, "https://www.coupang.com/vp/products/321");
    assert.equal(body.items[0].shippingKnown, false);
    assert.equal(body.items[0].shipping, null);
    assert.equal(body.items[0].totalPrice, null);
  } finally {
    globalThis.fetch = originalFetch;
    if (originalCaches === undefined) delete globalThis.caches;
    else globalThis.caches = originalCaches;
  }
});

test("global limiter allows at most ten searches in a rolling hour", async () => {
  let stored = [];
  const state = {
    storage: {
      transaction: async (callback) => callback({
        get: async (key) => key === "timestamps:search" ? stored : undefined,
        put: async (key, value) => { if (key === "timestamps:search") stored = value; },
      }),
    },
  };
  const limiter = new (await import("../src/index.js")).CoupangSearchLimiter(state);
  for (let i = 0; i < 10; i++) {
    const response = await limiter.fetch(new Request("https://limiter.internal/consume?bucket=search&limit=10"));
    assert.equal(response.status, 200);
    assert.equal((await response.json()).allowed, true);
  }
  const blocked = await limiter.fetch(new Request("https://limiter.internal/consume?bucket=search&limit=10"));
  assert.equal(blocked.status, 429);
  const body = await blocked.json();
  assert.equal(body.allowed, false);
  assert.ok(body.retryAfterSeconds > 0);
});


test("health reports configured provider credentials without exposing their values", async () => {
  const response = await worker.fetch(
    new Request("https://api.example/health"),
    { COUPANG_ACCESS_KEY: "secret-access", COUPANG_SECRET_KEY: "secret-value" },
  );
  assert.equal(response.status, 200);
  const body = await response.json();
  assert.equal(body.providerConfigured, true);
  assert.equal(JSON.stringify(body).includes("secret-access"), false);
  assert.equal(JSON.stringify(body).includes("secret-value"), false);
});
