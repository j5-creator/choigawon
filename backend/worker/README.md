# 최저가ON 상품 검색 API

Cloudflare Worker 기반의 서버 측 검색 프록시입니다. 제휴 API 비밀값은 Flutter 앱에 저장하지 않습니다.

## Routes
- `GET /health`: 상태 확인
- `GET /v1/search?q=상품명`: 승인된 상품 데이터 제공처 검색

## Provider configuration

현재 Worker는 **특정 쇼핑몰 API에 직접 연결된 상태가 아닙니다.** 확인되지 않은 쿠팡 상품 검색 응답 스키마를 추측해 호출하지 않도록, 승인된 제공처가 아래의 정규화된 응답을 반환하는 어댑터 계약으로 구성했습니다.

Required Worker secrets:
- `UPSTREAM_SEARCH_URL`: 제공처의 HTTPS 검색 endpoint
- `UPSTREAM_ACCESS_KEY`: 제공처가 발급한 access key
- `UPSTREAM_SECRET_KEY`: 제공처가 발급한 secret key

Optional Worker variables:
- `UPSTREAM_QUERY_PARAM`: 검색어 파라미터 이름 (기본값 `q`)
- `UPSTREAM_AUTH_MODE`: `coupang_hmac` 또는 기본 Bearer 방식
- `UPSTREAM_AUTH_HEADER`: 기본 Bearer 방식의 헤더 이름 (기본값 `Authorization`)
- `UPSTREAM_AUTH_PREFIX`: 기본 Bearer 방식의 접두사 (기본값 `Bearer `)

HMAC 모드는 요청 URL의 path와 query string을 포함해 CEA HmacSHA256 서명을 생성합니다. 이 모드를 사용하기 전에 반드시 해당 제공처의 최신 공식 인증 명세와 서명 테스트 벡터를 대조해야 합니다. HMAC 코드가 있다고 해서 쿠팡 파트너스 상품 검색 API 사용 권한이나 endpoint가 확인된 것은 아닙니다.

Cloudflare에서 secrets 설정:
```sh
npx wrangler secret put UPSTREAM_SEARCH_URL
npx wrangler secret put UPSTREAM_ACCESS_KEY
npx wrangler secret put UPSTREAM_SECRET_KEY
```

## Normalized provider response

제공처 어댑터는 JSON 배열 또는 `items` 배열을 반환해야 합니다.

```json
{
  "items": [
    {
      "id": "provider-item-id",
      "title": "정확한 상품명",
      "model": "정확한 모델명과 옵션",
      "price": 100000,
      "shipping": 0,
      "shippingKnown": true,
      "merchant": "판매처",
      "productUrl": "https://merchant.example/item",
      "source": "공식 제휴 API",
      "updatedAt": "2026-12-24T00:00:00Z"
    }
  ]
}
```

상품 가격 및 확인된 배송비는 원화 정수여야 합니다. 배송비를 확인하지 못하면 `shippingKnown: false`로 전달하고 배송비를 생략하거나 null로 전달합니다. Worker와 앱은 이 상품의 총액을 계산하거나 최저가 순위에 포함하지 않습니다. URL은 HTTPS만 허용합니다.

## Data integrity and limitations
- 이 Worker는 데이터 제공처의 검색 결과를 공통 형식으로 바꾸는 프록시입니다. 실제 쇼핑몰 연동이나 제휴 승인을 대신하지 않습니다.
- 여러 쇼핑몰 비교를 제공하려면 각 쇼핑몰의 공식 API/제휴 피드와 이용 권한을 별도로 확보해야 합니다.
- 상품명만 비슷한 상품을 동일 모델로 간주하지 않습니다. 모델·옵션 일치 검증은 별도 단계가 필요합니다.
- 실제 결제 단계의 쿠폰·회원가·지역별 배송비는 API 가격과 다를 수 있습니다.
- 검색 결과는 Edge Cache에 30분간 저장됩니다.
- 현재 Cloudflare Worker는 배포되지 않았고, 실제 제공처 자격 증명도 설정되지 않았습니다. 따라서 실제 가격 검색은 아직 작동하지 않습니다.

## Deploy
Cloudflare 계정에서 Worker를 생성하고 이 폴더에서 Wrangler로 배포한 뒤, 앱 빌드에 HTTPS API 주소를 전달합니다. API 비밀값은 채팅이나 Git 저장소에 올리지 말고 Cloudflare Worker secrets로만 설정하세요.
