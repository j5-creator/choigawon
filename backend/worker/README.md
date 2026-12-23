# 최저가ON 상품 검색 API

Cloudflare Worker 기반의 서버 측 상품 검색 프록시입니다. 앱에는 제휴 API 키를 저장하지 않습니다.

## Routes
- `GET /health`: 상태 확인
- `GET /v1/search?q=상품명`: 정규화된 상품 검색 결과 반환

## Upstream response contract

연결할 공식 제휴/상품 데이터 제공처의 서버 측 어댑터는 다음 JSON 형식으로 응답해야 합니다.

```json
{
  "items": [
    {
      "id": "provider-item-id",
      "title": "정확한 상품명",
      "model": "정확한 모델명과 옵션",
      "price": 100000,
      "shipping": 0,
      "merchant": "판매처",
      "productUrl": "https://merchant.example/item",
      "source": "공식 제휴 API",
      "updatedAt": "2026-12-24T00:00:00Z"
    }
  ]
}
```

상품 가격과 배송비는 원화 정수로 제공해야 합니다. 상품 URL은 HTTPS만 허용합니다. 배송비를 확인할 수 없는 상품은 임의로 0원 처리하지 말고 upstream에서 제외해야 합니다.

## Configure secrets

Cloudflare Worker secrets로 다음 값을 설정합니다.

- `UPSTREAM_SEARCH_URL`: 승인된 제공처의 검색 API 주소
- `UPSTREAM_API_KEY`: 서버 전용 API 키

일반 변수(필요할 때만):
- `UPSTREAM_AUTH_HEADER`: 기본값 `Authorization`
- `UPSTREAM_AUTH_PREFIX`: 기본값 `Bearer `

`UPSTREAM_API_KEY`를 GitHub 코드, Flutter 앱, 공개 환경변수에 넣지 마세요.

## Deploy

Cloudflare 계정에서 Worker를 만든 뒤 이 폴더에서 Wrangler로 배포합니다. 배포 계정과 API 키가 아직 연결되지 않았으므로 현재 코드는 저장소에만 있으며 공개 API로 배포된 상태가 아닙니다.

## Safety

제공처 미설정 시 API는 HTTP 503과 빈 결과를 반환합니다. 실제 데이터가 없는 상태에서 샘플 가격을 실제 최저가로 표시하지 않습니다. 이 Worker는 API 응답을 정규화하는 공통 계층이며, 특정 쇼핑몰 제휴 승인을 대신하지 않습니다.
