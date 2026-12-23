# 최저가ON 상품 검색 API

Cloudflare Worker 기반의 제휴 쇼핑몰 상품 검색 API입니다. 상품 데이터 제공처의 인증정보는 앱에 넣지 않고 Cloudflare Worker secrets에만 저장합니다.

## Multi-mall search (ADPICK)
- `GET /v1/search?q=상품명` uses ADPICK multi-mall search when `ADPICK_API_KEY` is configured.
- ADPICK returns mall product titles, indicative prices, images, and commission links in a single search response. The API guide states that price may differ from the actual sale price, shipping/options are not included, and product information may not be stored or transformed. Therefore this integration is live/uncached, keeps provider ordering, does not compute a cross-mall lowest-price ranking, and must not be used for saved product history or favorites unless ADPICK gives written permission.
- Add `ADPICK_API_KEY` as a Cloudflare Worker secret only after registering the app as a promotional channel and confirming API permission and terms with ADPICK.
- ADPICK links use `link.adpick.co.kr` and are returned per product. The user's Coupang affiliate URL is not automatically applied to products sold by other malls.
- The current response does not include verified shipping fees or exact option identifiers. UI must label the price as indicative and ask users to confirm the final amount on the merchant page.
- The ADPICK API search endpoint is limited to 10 requests/minute; this Worker applies a global 10-search rolling-minute cap. Coupang Partners search remains limited to 10 calls/hour.


## Routes
- `GET /health`: 서버 상태와 쿠팡 파트너스 인증정보 등록 여부(`providerConfigured`) 확인. 키 값 자체는 응답에 포함하지 않습니다.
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
- API의 `isFreeShipping: true`가 명시된 상품만 배송비 0원으로 확정하고 총액을 상품 가격과 동일하게 계산합니다.
- 무료배송이 명시되지 않은 상품은 배송비와 총액을 미확인 상태로 유지하며, 총액 최저가 순위에서 제외합니다.
- 상품명 유사성만으로 모델·옵션이 동일하다고 판단하지 않습니다.
- 실제 결제 시 쿠폰, 회원가, 지역별 배송비가 달라질 수 있으므로 상품 페이지에서 확인해야 합니다.

## Limits and status
- 동일 검색어 결과는 Cloudflare Edge Cache에 1시간 저장합니다.
- Durable Object는 전체 사용자의 쿠팡 상품 검색 호출을 최근 1시간 기준 10회, 딥링크 등 기타 API 호출을 별도 카운터로 최근 1시간 기준 100회 제한합니다. 이는 쿠팡 파트너스 공식 가이드의 Search 10회/시간, 그 외 API 100회/시간 기준을 반영한 보수적 전역 제한입니다.
- 딥링크 생성에 실패하면 일반 상품 URL을 반환하고 앱에서 제휴 추적이 되지 않는 링크임을 표시합니다.
- Worker 코드는 저장소에 있으며 아직 Cloudflare에 배포되지 않았습니다.
- 검색 결과의 상품 URL은 별도 딥링크 API 요청을 통해 `link.coupang.com` 추적 URL로 변환합니다. API 응답의 원본 URL 매칭이 확인된 경우에만 제휴 링크로 표시합니다.
- 쿠팡 파트너스 인증정보가 아직 설정되지 않았으므로 실제 검색은 작동하지 않습니다.
- 쿠팡 단일 제공처 검색은 여러 쇼핑몰 통합 가격비교가 아닙니다. 다른 쇼핑몰은 공식 API/제휴 피드를 별도로 확보해야 합니다.

## Approved data-source strategy
- Coupang Partners product search is the current affiliate-backed source. It does not currently provide confirmed shipping costs in the normalized response, so those offers must remain outside confirmed total-price ranking until shipping is verified.
- Naver Developer Center Shopping Search API is not a viable new integration: Naver announced that the Shopping Search API ended on 2026-07-31 and that no replacement API would be provided for that API. Do not build against the retired endpoint.
- The SK Open API 11st product page currently documents category lookup and error codes, not a public multi-merchant product-price search feed; do not treat it as a price-search provider.
- LinkPrice is the next multi-merchant feed candidate: its official page describes a Hot Deal API for real-time merchant popular and lowest-priced product data, plus a deep-link API. Its affiliate guide says the publisher must register the promotional site/app and request merchant approvals; some merchants approve automatically while others may take more than a week. API-key issuance, Hot Deal API access, participating merchants, product fields (especially model/options/shipping), deeplink tracking, terms, and eligibility must be confirmed with LinkPrice before implementation. Do not claim cross-store price coverage until those details are verified.
- Do not scrape shopping sites or use unofficial endpoints. Add a provider only after its official access terms and response schema are confirmed.
- 실제 사용 시 쿠팡 파트너스 운영정책에 맞춰 활동 채널을 등록하고, 제휴 활동에 따른 경제적 이해관계 표시 문구를 사용자에게 명확히 노출합니다.

## Deploy
프로젝트 루트가 아닌 `backend/worker` 디렉터리에서 실행합니다.

### GitHub Actions로 배포
1. GitHub 저장소 Settings → Secrets and variables → Actions에 아래 Repository secrets를 등록합니다.
   - `CLOUDFLARE_API_TOKEN`: Cloudflare API Token (Account의 Workers Scripts:Edit 권한 포함)
   - `CLOUDFLARE_ACCOUNT_ID`: Cloudflare 계정 ID
2. Actions → Deploy Cloudflare Worker → Run workflow를 실행합니다.
3. 배포가 끝나면 `https://choigawon-api.<your-subdomain>.workers.dev/health`를 열어 `status: ok`를 확인합니다.
4. Cloudflare Dashboard → Workers & Pages → choigawon-api → Settings → Variables and Secrets에서 `COUPANG_ACCESS_KEY`, `COUPANG_SECRET_KEY`를 Secret으로 등록합니다. 두 값은 GitHub 코드나 앱에 넣지 않습니다.

이 저장소의 수동 배포 workflow는 Worker 테스트를 먼저 실행하고 통과한 경우에만 배포합니다. Cloudflare 계정 ID와 API Token은 저장소 관리자가 GitHub Secrets에 직접 등록해야 하며, 이 저장소에는 인증정보를 커밋하지 않습니다.

```sh
npm install
npx wrangler login
npx wrangler secret put COUPANG_ACCESS_KEY
npx wrangler secret put COUPANG_SECRET_KEY
npx wrangler deploy
```

배포 후 Worker의 HTTPS 주소에 `/health`를 붙여 상태를 확인합니다. 정상 응답은 `status: ok`입니다.

Flutter 앱은 API 주소를 빌드 시 전달해야 합니다.

```sh
flutter build apk --release --dart-define=API_BASE_URL=https://YOUR-WORKER.workers.dev
```

`YOUR-WORKER`는 실제 배포된 Worker 주소로 바꿉니다. API 키는 앱 빌드 인자에 넣지 않습니다. API 키는 Worker secrets에만 저장하고 채팅이나 Git 저장소에 올리지 마세요.


## Configure ADPICK (when account/API access is approved)
```sh
npx wrangler secret put ADPICK_API_KEY
```
Do not commit the API key or send it in chat. The current workflow deployment must be updated to include this optional secret or it can be added directly in Cloudflare Dashboard → Workers & Pages → choigawon-api → Settings → Variables and Secrets.
