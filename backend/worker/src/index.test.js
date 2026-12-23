import test from "node:test";
import assert from "node:assert/strict";
import { normalizeAdpickProduct, parseAdpickPrice } from "./index.js";

test("parses Korean formatted prices without inventing values", () => {
  assert.equal(parseAdpickPrice("29,900원"), 29900);
  assert.equal(parseAdpickPrice(12500), 12500);
  assert.equal(parseAdpickPrice("가격 문의"), null);
  assert.equal(parseAdpickPrice(-1), null);
});

test("normalizes an ADPICK offer as indicative with unknown shipping", () => {
  const offer = normalizeAdpickProduct({
    title: "무선 이어폰",
    price: "59,900원",
    photo: "https://cdn.example.com/item.jpg",
    cp_code: "11ST",
    cp_name: "11번가",
    commissionlink: "https://link.adpick.co.kr/abc123",
  }, 0);

  assert.equal(offer.title, "무선 이어폰");
  assert.equal(offer.price, 59900);
  assert.equal(offer.shipping, null);
  assert.equal(offer.totalPrice, null);
  assert.equal(offer.shippingKnown, false);
  assert.equal(offer.priceIsIndicative, true);
  assert.equal(offer.isAffiliateLink, true);
  assert.equal(offer.merchant, "11번가");
});

test("rejects offers without price or a valid ADPICK tracking link", () => {
  assert.equal(normalizeAdpickProduct({
    title: "상품", price: "가격 문의",
    commissionlink: "https://link.adpick.co.kr/abc",
  }, 0), null);
  assert.equal(normalizeAdpickProduct({
    title: "상품", price: "100원",
    commissionlink: "http://link.adpick.co.kr/abc",
  }, 0), null);
  assert.equal(normalizeAdpickProduct({
    title: "상품", price: "100원",
    commissionlink: "https://evil.example/abc",
  }, 0), null);
});
