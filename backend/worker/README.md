# 최저가ON 상품 검색 API

Cloudflare Worker 기반의 쿠팡 파트너스 상품 검색 어댑터입니다. 인증정보는 앱에 넣지 않고 Cloudflare Worker secrets에만 저장합니다.

## Routes
- `GET /health`: 상태 확인
- `GET /v1/search?q=상품명`: 쿠팡 파트너스 검색 API 호출

## Credentials
Cloudflare에서 아래 secrets를 등록합니다.
```sh
npx wrangler secret put COUPANG_ACCESS_KEY
npx wrangler secret put COUPANG_SECRET_KEY
```
이 프로젝트의 Worker는 쿠팡 파트너스 API endpoint에 CEA HmacSHA256 Authorization 서명을 생성해 요청하도록 구현되어 있습니다. 실제 사용은 파트너스 계정의 API 이용 승인과 유효한 키가 있어야 합니다.

## Price integrity
- 검색 API가 반환한 상품 가격을 표시합니다.
- 응답에서 배송비가 확정되지 않으므로 현재 배송비와 총액은 확인 전 상태로 반환합니다.
- 배송비가 불명확한 상품은 총액 최저가 순위에 포함하지 않습니다.
- 상품명 유사성만으로 모델·옵션이 동일하다고 판단하지 않습니다.
- 실제 결제 시 쿠폰, 회원가, 지역별 배송비가 달라질 수 있으므로 상품 페이지에서 확인해야 합니다.

## Limits and status
- 동일 검색어 결과는 Cloudflare Edge Cache에 1시간 저장합니다.
- API 호출량은 제공처 정책과 계정별 한도에 따릅니다. 캐시는 호출량을 줄이는 보조 수단이며 시간당 한도를 전역적으로 보장하지는 않습니다.
- Worker 코드는 저장소에 있으며 아직 Cloudflare에 배포되지 않았습니다.
- 쿠팡 파트너스 인증정보가 아직 설정되지 않았으므로 실제 검색은 작동하지 않습니다.
- 쿠팡 단일 제공처 검색은 여러 쇼핑몰 통합 가격비교가 아닙니다. 다른 쇼핑몰은 공식 API/제휴 피드를 별도로 확보해야 합니다.

## Deploy
Cloudflare 계정에서 이 폴더를 Worker로 배포하고 secrets를 등록한 뒤, Flutter 앱 빌드에 HTTPS API 주소를 전달합니다. API 키를 채팅이나 Git 저장소에 올리지 마세요.
