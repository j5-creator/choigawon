# 최저가ON 상품 검색 API

Cloudflare Worker 기반의 서버 측 상품 검색 프록시입니다. 제휴 API 키는 Flutter 앱에 저장하지 않습니다.

## Routes
- `GET /health`: 상태 확인
- `GET /v1/search?q=상품명`: 쿠팡 파트너스 상품 검색

## Coupang Partners adapter
- 기본 검색 경로: `/v2/providers/affiliate_open_api/apis/openapi/products/search`
- 서버 비밀값: `COUPANG_ACCESS_KEY`, `COUPANG_SECRET_KEY`
- 선택 환경변수: `COUPANG_SEARCH_URL` (공식 API 게이트웨이 주소를 변경해야 하는 경우에만)
- 요청은 HMAC-SHA256 `CEA` Authorization 헤더로 서명합니다.
- 검색어별 Edge Cache 1시간 적용.
- 응답의 `data.productData`를 앱의 표준 상품 형태로 변환합니다.

Cloudflare에서 secret 설정:
```sh
npx wrangler secret put COUPANG_ACCESS_KEY
npx wrangler secret put COUPANG_SECRET_KEY
```

## 가격 및 배송비 처리
쿠팡 검색 응답에서 무료배송 여부가 명시적으로 `true`인 경우에만 배송비 0원, 합계 계산을 허용합니다. 무료배송 여부가 확인되지 않는 상품은 배송비와 총액을 `null`로 반환하여 최저가 순위에 섞지 않습니다. 실제 결제 단계의 쿠폰·회원가·지역별 배송비는 검색 API 가격과 다를 수 있으므로 상품 페이지에서 재확인해야 합니다.

## Important limitations
- 쿠팡 파트너스는 쿠팡 상품 검색 결과를 제공하는 제휴 데이터 소스입니다. 여러 쇼핑몰을 통합 비교하는 서비스가 아닙니다.
- 이 어댑터는 API 응답 스키마 및 서명 방식에 대한 자동 통합 테스트가 아직 수행되지 않았습니다. 배포 전 실제 승인 계정의 샌드박스/실요청으로 확인해야 합니다.
- API 접근은 계정 승인, 이용약관, 호출 한도에 따릅니다.
- 실제 상품 검색은 Cloudflare Worker 배포와 유효한 제휴 API 자격 증명이 있어야 작동합니다.

## Deploy
이 폴더의 Worker를 Cloudflare 계정에 배포하고 앱 빌드 시 HTTPS API 주소를 전달합니다. 현재는 코드만 저장소에 있으며 공개 API로 배포된 상태가 아닙니다.
