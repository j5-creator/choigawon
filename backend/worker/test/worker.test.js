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
