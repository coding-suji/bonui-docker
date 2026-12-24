# bonui-docker

학원 서버(`dhhong-server`)의 Docker 서비스 설정. 서버 경로는 `/home/dhhong/docker`.

## 구조 (서비스마다 같은 패턴)

- 서비스별 폴더 `<이름>/docker-compose.yml`
  - `container_name` 지정, `restart: unless-stopped`
  - 외부 네트워크 `bonui_net` (`external: true`) 에 연결
- `nginx/` = nginx 컨테이너 `web` (`nginx:latest`, 80 포트, 서버 경로 `~/docker/nginx`)
  - 재시작: Jenkins restart job 에서 `nginx` 체크 (`nginx -t` 통과해야 재시작)
  - `www/` 에 bonui 정적 파일 (bonui 저장소의 `make install`)
  - `conf.d/<이름>.dlab.coding.conf` 서비스마다 `server_name <이름>.dlab.coding <이름>.coding`
    (예전 `<이름>.coding` 은 옮기는 동안만 같이 받음. 다 옮기면 지우기)
  - 프록시 대상은 컨테이너 이름(`http://jenkins:8080`, `http://slideshow:8765`) 또는 `172.16.0.2:<포트>`
- Jenkins job 은 최상위에 두 개뿐 (폴더 없음, 둘 다 bonui-docker `main` 에서 Pipeline script 를 읽음, 수동 실행)
  - **build** (`Jenkinsfile.build`) = 앱 소스 배포. 체크한 앱의 GitHub 저장소를 받아 이미지 빌드·컨테이너 교체
    - 체크박스: `all`(전체), `campus`, `taja`, `learn`, `entry`, `signage`, `slideshow`, `web`(bonui-web → `nginx/www`)
    - 새 앱은 이 파일의 `APPS` 에 추가 (저장소, compose 의 소스 경로 변수)
  - **restart** (`Jenkinsfile.restart`) = 설정(.env·compose)만 바뀐 서비스 재시작. 이미지는 새로 빌드하지 않음
    - 이미지가 없는 새 앱은 build 를 먼저 (restart 만 하면 `No such image`)
- `Jenkinsfile.restart` = restart job 의 재시작 파이프라인
  - "Build with Parameters" 에서 대상 체크: `all` 또는 서비스 폴더 이름 (`db`, `dns`, `login`, `auth`, `campus`, `taja`, `learn`, `entry`, `mediawiki`, `wiki.js`, `scratch`, `slideshow`, `signage`, `nginx`)
  - 여러 개 체크 가능, 순서는 `ALL` 순서 (DB 먼저, nginx 마지막). 아무것도 안 체크하면 멈춤
  - 서버 `~/docker` 를 job 이 받은 최신본으로 fast-forward 한 뒤 `docker compose up -d --force-recreate --no-build`
  - 새 서비스를 추가하면 이 파일의 `ALL` 목록에만 추가 (체크박스가 자동으로 생김, 반영은 다음 실행부터)
- `dns/` = technitium DNS (`dns.dlab.coding`) — `*.dlab.coding` 레코드 관리
- 주소는 모두 `*.dlab.coding` (`*.coding` 바로 아래가 아님): 브라우저가 `.coding` 을 `.com` 같은 최상위로 보기 때문에,
  한 단계 내려야 모든 서비스가 같은 사이트가 됨 → 로그인 쿠키 공유(SSO), bonui iframe 안에서도 로그인 유지
- 서비스: web, dns, db(postgres), wiki.js, mediawiki, jenkins, scratch, login(keycloak), auth(oauth2-proxy), campus(원생 관리·포인트), taja(타자 연습), learn·learn-runner(코딩 교실), entry(엔트리 편집기), slideshow, signage

## 새 서비스 추가

1. `<이름>/docker-compose.yml` (위 패턴)
2. `nginx/conf.d/<이름>.dlab.coding.conf`
3. DNS: `*.dlab.coding` 와일드카드 레코드가 있으면 따로 할 일 없음
4. `Jenkinsfile.restart` 의 `ALL` 에 추가 (소스를 빌드하는 앱이면 `Jenkinsfile.build` 의 `APPS` 에도) → 커밋·push
5. Jenkins build·restart 를 체크 없이 한 번씩 실행(새 체크박스 등록) → 앱이면 build 에서 `<이름>`, 아니면 restart 에서 `<이름>` → restart 에서 `nginx`

## campus (원생 관리)

- 이미지는 `../../bonui-campus` (서버: `/home/dhhong/bonui-campus`) 에서 빌드, 소스 배포는 Jenkins build(`campus` 체크)
- 주소 `http://campus.dlab.coding`, 컨테이너 `campus` (bonui_net, 포트 안 엶 — 학생 개인정보라 nginx 로그인 확인을 반드시 거침)
- nginx 는 `sso/require-staff.inc` (Keycloak `관리자`·`강사` 그룹) + 사용자 이름을 `X-Auth-Request-Preferred-Username` 로 넘김 → 앱의 변경 기록 '누가'
- DB 는 postgres 공용 DB `bonui` 안의 **`campus` 스키마** (사용자 `campus` 는 이 스키마만 씀). 앱이 시작할 때 구조를 최신으로 맞춤 (alembic)
- 처음 한 번
  1. DB 만들기 (비밀번호는 `campus/.env` 의 `CAMPUS_DB_PASSWORD` 와 같게, 여기·git 에 적지 말 것)
     `docker exec -it postgres psql -U admin -d bonui` 에서
     `CREATE USER campus WITH PASSWORD '<비밀번호>';` → `CREATE SCHEMA campus AUTHORIZATION campus;`
  2. `campus/.env` 작성 (`.env.example` 참고)
  3. Jenkins build(`campus` 체크) → restart(`nginx` 체크)
  4. Keycloak `dlab` realm 에 `강사` 그룹이 없으면 만들기 (없으면 관리자만 들어감)
- 백업: 학생 개인정보가 있으므로 `docker exec postgres pg_dump -U admin -n campus bonui` 를 정기적으로 (아직 자동화 안 됨)
- 학원 공용 **포인트**와 **학생 로그인**(이름 + 로그인 번호)도 campus 가 맡음. 학생용 서비스는 bonui_net 에서 `http://campus:8800/api/internal/…` 를
  `X-Service-Token` (= `CAMPUS_SERVICE_TOKEN`) 으로 부름. nginx 는 `campus.dlab.coding/api/internal/` 을 막음
- `CAMPUS_REQUIRE_STAFF=1`: nginx 를 거치지 않은 요청(다른 컨테이너)은 직원용 API 를 못 씀

## taja (타자 연습, 학생용)

- 이미지는 `../../bonui-taja` 에서 빌드, Jenkins build(`taja` 체크)
- 선생님 연습 `http://taja.dlab.coding/teach/` 만 SSO(관리자·강사), 기록·포인트에 안 남음. 앱은 튜터 헤더를 `TAJA_STAFF_FROM=web` 에서 온 것만 믿음
- 주소 `http://taja.dlab.coding` — 학생 화면은 Keycloak 로그인 없음. 학생은 이름 + 로그인 번호로 로그인 (campus 가 확인, 쿠키 `dlab_student` 는 `.dlab.coding`)
- 포인트는 campus 공용 원장에 줌 (`source=typing`). 기록은 postgres 공용 DB `bonui` 의 **`taja` 스키마**
- 처음 한 번
  1. DB: `docker exec -it postgres psql -U admin -d bonui` 에서
     `CREATE USER taja WITH PASSWORD '<비밀번호>';` → `CREATE SCHEMA taja AUTHORIZATION taja;`
  2. 토큰 하나 만들기 `openssl rand -hex 32` → `campus/.env` 의 `CAMPUS_SERVICE_TOKEN`, `taja/.env` 의 `TAJA_SERVICE_TOKEN` 에 같은 값
  3. `taja/.env` 작성 (`.env.example` 참고) → Jenkins build(`campus`·`taja` 체크, campus 는 토큰 반영) → restart(`nginx` 체크)
  4. DNS(technitium)에 `taja.dlab.coding` 추가 (다른 `*.dlab.coding` 과 같은 서버 주소)

## learn (코딩 교실, 학생 + 튜터)

- 이미지는 `../../bonui-learn` 에서 빌드 (앱 `Dockerfile`, 실행기 `runner/Dockerfile`), Jenkins build(`learn` 체크)
- 주소 `http://learn.dlab.coding` — 학생은 타자 연습과 같은 로그인, 튜터 화면 `/teach/` 는 Keycloak 관리자·강사 그룹
- 컨테이너 둘: `learn`(bonui_net + learn_run) 과 `learn-runner`(학생 코드 실행, **learn_run 내부 네트워크에만** → 인터넷·DB·campus 와 끊김,
  read_only, cap_drop ALL, 메모리·CPU·프로세스 제한)
- 앱은 튜터 헤더(`X-Auth-Request-*`)를 `LEARN_STAFF_FROM=web`(nginx 컨테이너)에서 온 것만 믿음 — 실행기 쪽에서 꾸민 헤더를 막음
- nginx `learn.dlab.coding.conf`: `/teach`·`/api/teach` 만 SSO, `/` 는 튜터 헤더를 비움, 실시간은 WebSocket(`/api/ws`, `/api/teach/ws`)
- 포인트는 campus 공용 원장 (`source=learn`), 기록은 postgres `bonui` 의 **`learn` 스키마**, 올린 파일은 `learn/data/` (uid 1000 이 쓸 수 있어야 함, **DB 와 함께 백업**)
- 영상 올리기 때문에 nginx `client_max_body_size 2100m` (튜터만, 학생은 2m). C 과목 때문에 실행기 `/tmp` 는 `exec`
- 처음 한 번
  1. DB: `CREATE USER learn WITH PASSWORD '<비밀번호>';` → `CREATE SCHEMA learn AUTHORIZATION learn;`
  2. `learn/.env` 작성 (`.env.example`): `LEARN_SERVICE_TOKEN` = campus 의 `CAMPUS_SERVICE_TOKEN`, `RUNNER_TOKEN` 은 새로 (`openssl rand -hex 24`)
  3. campus 를 먼저 새 버전으로 (내부 API `classes`·`classes/{id}/students`·`points/adjust` 가 필요) → Jenkins build(`learn` 체크) → restart(`nginx` 체크)
  4. DNS 에 `learn.dlab.coding` 추가, `Jenkinsfile.restart` 의 `ALL` 에 `learn`

## entry (엔트리 편집기, learn 의 단계별 미션)

- 이미지는 `../../bonui-entry` 에서 빌드, Jenkins build(`entry` 체크). 엔트리 원본을 받아 파일만 내주는 nginx (학생 정보·DB·로그인 없음)
- 주소 `http://entry.dlab.coding` — 학생 브라우저가 learn 화면 안에서 엶. learn 의 `LEARN_ENTRY_URL` 기본값이 이 주소라 따로 적지 않아도 됨
- 학생이 만든 그림·소리 때문에 nginx `learn.dlab.coding.conf` 의 `/api/items/번호/mission/file` 만 6m
- 처음 한 번 (아직 안 함)
  1. DNS(technitium)에 `entry.dlab.coding` 추가 (다른 `*.dlab.coding` 과 같은 서버 주소)
  2. Jenkins build 를 체크 없이 한 번 실행 (일부러 멈춤, `entry` 체크박스가 생김)
  3. restart(`nginx` 체크) — 서버 `~/docker` 를 최신으로 받는 것은 restart 뿐이라 build 보다 먼저. entry 가 아직 없어도 nginx 는 뜸
  4. build(`entry`·`learn` 체크)

## slideshow

- 이미지는 `../../slideshow-maker` (서버: `/home/dhhong/slideshow-maker`) 에서 빌드, 데이터는 `slideshow_data` 볼륨
- GTX 960 사용: `deploy.resources` GPU 예약 (`gpu, compute, video, utility`) — NVENC 는 libcuda(compute)와 libnvidia-encode(video) 둘 다 필요
- 서버에 nvidia-container-toolkit 이 없으면 컨테이너가 시작되지 않음

## signage

- 이미지는 `../../signage` (서버: `/home/dhhong/signage`) 에서 빌드, 데이터는 서버 폴더 `signage/data` (bind mount, git 제외) — 재배포해도 TV·예약 유지
- 예외적으로 `network_mode: host` (TV 를 켜는 Wake-on-LAN 브로드캐스트가 브리지를 넘지 못함) → bonui_net 미사용, nginx 는 `172.16.0.2:8790`
- `TZ=Asia/Seoul` 이 예약 시각 기준

## login (Keycloak, SSO)

- 주소 `http://login.dlab.coding`, 컨테이너 `keycloak` (bonui_net), DB 는 postgres 의 `keycloak`
- **당분간 http 만** (도메인 구매·인증서 등록 전까지). 사설 IP(학원 LAN) 접속은 Keycloak 기본값(`sslRequired: external`)으로 허용
  - 로그인 쿠키 공유가 http 에서도 되는 이유: 모두 `*.dlab.coding` 이라 같은 사이트
  - https 로 바꿀 때: `KC_HOSTNAME`, nginx 인증서, 각 서비스에 등록한 리디렉트 주소, bonui iframe 주소
- 관리 화면은 http 주소에서 열리지 않음 (Web Crypto 는 https·localhost 전용) → `KC_HOSTNAME_ADMIN=http://localhost:8180`
  - 관리자 PC: `ssh -L 8180:127.0.0.1:8180 dhhong@서버` 후 `http://localhost:8180/admin/`
  - 사용자 계정 화면(`/realms/<realm>/account`)도 같은 이유로 http 에서 안 열림 → 비밀번호 변경은 관리자가
- nginx `login.dlab.coding.conf` 는 `resolver 127.0.0.11` + 변수로 프록시 (keycloak 이 꺼져 있어도 nginx 는 뜸)
- 처음 한 번
  1. DB 만들기 (비밀번호는 `login/.env` 의 `KEYCLOAK_DB_PASSWORD` 와 같게, 여기·git 에 적지 말 것)
     `docker exec -it postgres psql -U admin -d bonui` 에서
     `CREATE USER keycloak WITH PASSWORD '...';` / `CREATE DATABASE keycloak OWNER keycloak;`
  2. `login/.env` 작성 (`.env.example` 참고) → Jenkins restart(`login`·`nginx` 체크)
  3. SSH 터널로 관리 화면 → 임시 관리자(`KEYCLOAK_ADMIN`)로 로그인 → 정식 관리자 계정 만들고 임시 계정 삭제
  4. realm `dlab` 만들기 → 그룹(`관리자`, `강사`)·사용자 → 서비스별 client (oauth2-proxy, 이후 wiki.js, Jenkins, MediaWiki)

## auth (oauth2-proxy, 사이트 앞 로그인)

- 컨테이너 `oauth2-proxy` (bonui_net), 주소 `http://auth.dlab.coding` (로그인 시작·콜백·로그아웃)
- Keycloak `dlab` realm 의 client `oauth2-proxy` 사용. 비밀값은 `auth/.env` (`.env.example` 참고)
- 로그인 쿠키 `_dlab_sso` 는 `.dlab.coding` 전체에 공유 → 한 번 로그인하면 보호된 사이트 모두 통과
- nginx 에서 사이트별로 켬: server 에 `include .../sso/server.inc;`, location 에 `sso/require.inc` (로그인한 누구나)
  또는 `sso/require-admin.inc` (Keycloak `관리자` 그룹만, 그룹 이름은 `server.inc` 에 URL 인코딩으로 들어 있음)
  - 지금 보호: signage(관리자만), campus(관리자·강사, `sso/require-staff.inc`)
  - 보호하지 않음: www(`default.conf`)·slideshow (누구나), scratch(학생용), wiki·wikijs·jenkins(각자 OIDC 로 연결 예정), dns, login
- 보호된 사이트의 예전 주소 `<이름>.coding` 은 dlab 주소로 301 (쿠키가 안 붙어 로그인이 반복되므로)
- oauth2-proxy 가 꺼져 있으면 보호된 사이트는 500
- 로그아웃: `http://auth.dlab.coding/oauth2/sign_out` (oauth2-proxy 쿠키만 지움, Keycloak 세션은 남음)
- 처음 한 번 (Keycloak 관리 화면, `dlab` realm)
  1. Clients → Create client: Client ID `oauth2-proxy`, Client authentication On, Standard flow 만 On
     Valid redirect URIs `http://auth.dlab.coding/oauth2/callback`, Web origins `+`
  2. Client scopes → `oauth2-proxy-dedicated` → Add mapper → By configuration
     - Group Membership: 이름·Token Claim Name `groups`, Full group path **Off**
     - Audience: Included Client Audience `oauth2-proxy`, Add to access token On
  3. Credentials 의 Client secret 과 쿠키 비밀값을 서버 `auth/.env` 에 → Jenkins restart(`auth`·`nginx` 체크)

## 알려진 문제 (아직 손대지 않음)

- `bonui/docker-compose.yml` 은 mediawiki 설정을 복사한 것이고, 정의되지 않은 `mediawiki_net` 을 써서 동작하지 않음
- jenkins 와 `bonui/` 가 둘 다 호스트 8080 포트 사용
- 비밀번호는 서비스 폴더의 `.env` (git 제외, `.env.example` 참고). `mediawiki/LocalSettings.php` 에는 아직 비밀번호·키가 평문으로 커밋되어 있음. 이 파일에 비밀번호를 적지 말 것

## 작업 방식

- 커밋은 `main` 에 바로. 커밋·push 는 요청할 때만
- 질문에는 답만 할 것. 시키지 않은 작업을 하지 않음
