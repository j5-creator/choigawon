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
    version: 4,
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
  let requestedUrl;
  let authorization;
  globalThis.caches = {
    default: {
      match: async () => undefined,
      put: async () => {},
    },
  };
  globalThis.fetch = async (url, options) => {
    requestedUrl = new URL(url);
    authorization = options.headers.Authorization;
    return new Response(JSON.stringify({
      rCode: "0",
      rMessage: "success",
      data: {
        productData: [{
          productId: 12345,
          productName: "Exact model test product",
          productPrice: 99000,
          productImage: "https://image.example/product.jpg",
          productUrl: "https://www.coupang.com/vp/products/12345",
          isRocket: true,
        }],
      },
    }), { status: 200, headers: { "content-type": "application/json" } });
  };

  try {
    const response = await worker.fetch(
      new Request("https://api.example/v1/search?q=Exact%20model"),
      { COUPANG_ACCESS_KEY: "test-access", COUPANG_SECRET_KEY: "test-secret" },
    );
    assert.equal(response.status, 200);
    assert.equal(requestedUrl.pathname,
      "/v2/providers/affiliate_open_api/apis/openapi/products/search");
    assert.equal(requestedUrl.searchParams.get("keyword"), "Exact model");
    assert.match(authorization, /^CEA algorithm=HmacSHA256,access-key=test-access,signed-date=\\d{6}T\\d{6}Z,signature=[a-f0-9]{64}$/);

    const body = await response.json();
    assert.equal(body.items.length, 1);
    assert.equal(body.items[0].price, 99000);
    assert.equal(body.items[0].shippingKnown, false);
    assert.equal(body.items[0].shipping, null);
    assert.equal(body.items[0].totalPrice, null);
    assert.equal(body.items[0].productUrl, "https://www.coupang.com/vp/products/12345");
  } finally {
    globalThis.fetch = originalFetch;
    if (originalCaches === undefined) delete globalThis.caches;
    else globalThis.caches = originalCaches;
  }
});
