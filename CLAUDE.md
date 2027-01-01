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
- 통합 포털 `www.dlab.coding`(bonui-web)이 campus API 일부를 씀 — nginx `default.conf`
  - `/api/portal/` 학생용: Keycloak 없음, 학생 쿠키 `dlab_student`(`CAMPUS_COOKIE_DOMAIN=.dlab.coding`, taja·learn 과 공용)로 campus 가 확인
  - `/api/staff/` 선생님용: Keycloak `관리자`·`강사`, GET 만. 로그인 전에는 302 가 아니라 **401** (화면의 fetch 용이라 `require-staff.inc` 를 안 씀)
  - `/api/kiosk/` 등하원 태블릿용(`kiosk.html`): Keycloak 없음, 태블릿 쿠키 `dlab_kiosk` 로 campus 가 확인. GET·POST 만, 본문 4k. `campus.dlab.coding` 에서는 404. 직원용 `/api/kiosks` 는 거꾸로 `campus.dlab.coding` 에만
  - 셋 다 `proxy_pass_request_headers off` 라 브라우저 헤더는 적어 둔 것만 넘어감 → campus 가 새 헤더를 읽게 되면 여기에 추가
  - 그 밖의 `/api/` 는 404. `/staff/login` 은 로그인 확인 뒤 `/` 로 (돌아올 주소는 고정)
  - `/` 의 정적 파일은 `Cache-Control: no-cache` (배포 뒤 예전 js 가 남지 않게)
  - 원생 관리 화면은 포털 안 iframe 으로 뜸 → `campus.dlab.coding.conf` 의 `frame-ancestors` 가 `www.dlab.coding` 만 허용
- 백업: 학생 개인정보가 있으므로 `docker exec postgres pg_dump -U admin -n campus bonui` 를 정기적으로 (아직 자동화 안 됨)
- 학원 공용 **포인트**와 **학생 로그인**(이름 + 로그인 번호)도 campus 가 맡음. 학생용 서비스는 bonui_net 에서 `http://campus:8800/api/internal/…` 를
  `X-Service-Token` (= `CAMPUS_SERVICE_TOKEN`) 으로 부름. nginx 는 `campus.dlab.coding/api/internal/` 을 막음
- `CAMPUS_REQUIRE_STAFF=1`: nginx 를 거치지 않은 요청(다른 컨테이너)은 직원용 API 를 못 씀
- 학기·수업·반·결제·등하원·문자의 직원 API 는 모두 `campus.dlab.coding` 의 `location /` (Keycloak 관리자·강사)로 감 → nginx 는 바꿀 것이 없음. www 에는 열리지 않음 (`/api/staff/` 는 GET 만, 그 밖의 `/api/` 는 404)

### 문자 켜는 순서 (비즈엠)

처음에는 시험 모드(`CAMPUS_SMS_MODE` 비움 = `test`): 화면에 기록만 남고 실제로 나가지 않음.
**실제 응답은 아직 본 적 없음**: 비즈엠 규격서 v2.15(2021년판)만 보고 만들었으므로 처음 켤 때 꼭 확인할 것.

1. 비즈엠에서: 계정, 발신프로필키, 발신번호 등록. 서버 IP 등록이 필요할 수 있음 (`E132` = 허용되지 않은 IP, `M107`·`M307` = 발신번호 미등록)
2. `campus/.env` 에 `CAMPUS_BIZM_USERID`·`CAMPUS_BIZM_PROFILE`·`CAMPUS_BIZM_SENDER`, 그리고 **`CAMPUS_SMS_ONLY` 에 내 번호** (git·문서에 적지 말 것)
3. `CAMPUS_SMS_MODE=live` 로 바꾸고 Jenkins restart(`campus` 체크). 화면의 띠가 "정해 둔 번호 1개로만 실제로 나갑니다"인지 확인. 값이 틀리면 campus 가 켜지지 않으니 `docker logs campus` 를 볼 것
4. 원생 관리 → 문자 → 「내 번호로 시험」. 실제로 온 문자, 기록의 상태(보냄·처리 중)와 결과 코드, 「결과 다시 조회」까지 확인. 상태가 "확인 필요"인데 문자는 왔으면 응답 모양이 규격서와 다른 것 → 켜지 말고 `bizm.py` 부터 고칠 것
5. 확인한 뒤 `CAMPUS_SMS_ONLY` 를 비우고 다시 restart → 이때부터 보호자에게 실제로 나감 (등원·하원은 누르면 바로)
- 멈추려면 `CAMPUS_SMS_MODE=test` 로 바꾸고 restart

### 학기·결제·등하원·문자 배포 순서 (2026-12, 한 번)

**DB 구조가 바뀜 (campus 마이그레이션 0005)**. SQLite 에서만 시험했고 **Postgres 에서는 아직 한 번도 실행된 적 없음** → 백업부터.

1. 백업: `docker exec postgres pg_dump -U admin -n campus bonui > campus-전.sql` (파일 크기가 0 이 아닌지 볼 것. 학생 개인정보라 git·공유 폴더에 두지 않음)
2. 세 저장소를 `main` 에 push → Jenkins restart(`nginx` 체크) 로 서버 `~/docker`(새 환경 변수가 든 compose)를 최신으로. build 는 이 폴더를 갱신하지 않음. `.env` 는 그대로 두면 시험 모드
3. Jenkins build(`campus` 체크) → `docker logs campus` 에서 0005 가 끝났고 서버가 켜졌는지, 학생·반이 그대로인지 확인
4. Jenkins build(`web` 체크) — 메뉴와 대시보드 타일 (맨 마지막)
- 0005 가 실패하면 앱이 켜지지 않음. Postgres 는 한 트랜잭션이라 구조는 예전 그대로 남을 것 → 예전 campus 이미지로 되돌리고 오류를 고칠 것
- 0005 가 끝난 뒤 예전 앱으로 되돌리려면 이미지만 바꾸지 말고 백업도 되돌려야 함. 그사이의 청구·등하원 기록은 사라짐

### 등하원 태블릿 배포 순서 (한 번)

1. 세 저장소를 `main` 에 push → Jenkins build(`campus` 체크). 마이그레이션 0006 은 새 표 `kiosk_devices` 하나뿐 (기존 표는 그대로). `docker logs campus` 에서 켜졌는지 확인
2. Jenkins restart(`nginx` 체크) — `/api/kiosk/` 가 열림
3. Jenkins build(`web` 체크) — `kiosk.html`
- 확인: `curl -i http://www.dlab.coding/api/kiosk/me` 는 **401 JSON**, `/api/kiosks` 는 404, `http://campus.dlab.coding/api/kiosk/me` 는 404. 태블릿 등록은 `../bonui-web/CLAUDE.md` 의 "등하원 태블릿"
- campus 를 다시 켜면 틀린 횟수 제한만 처음부터 셈. 태블릿 등록은 DB 에 남음

### 포털 배포 순서 (campus · auth · nginx · web)

1. 세 저장소(bonui-campus, bonui-docker, bonui-web)를 `main` 에 push
2. Jenkins restart(`auth`·`nginx` 체크) — 서버 `~/docker` 를 최신으로 받고, 로그아웃 설정·nginx 설정을 반영. `nginx -t` 가 실패하면 nginx 는 예전 설정으로 계속 돌지만, 서버 파일은 이미 새것이라 고치기 전에 `web` 컨테이너를 다시 시작하면 안 됨
3. Jenkins build(`campus` 체크) — 새 API 와 `CAMPUS_COOKIE_DOMAIN`
4. Jenkins build(`web` 체크) — 포털 화면 (맨 마지막: 화면이 위 API 를 씀)
- login(Keycloak)·taja·learn 은 다시 시작하지 않아도 됨. 새 비밀값·DB 작업 없음

배포한 뒤 확인:

- [ ] `docker exec web nginx -t` 통과. `curl -I http://www.dlab.coding/menu.js` 에 `Cache-Control: no-cache`. PC 마다 처음 한 번은 Ctrl+F5 (예전 파일이 남아 있을 수 있음)
- [ ] 로그인 전 `curl -i http://www.dlab.coding/api/staff/me` 가 **401 JSON** (302 아님), `/api/students` 는 404, `/api/portal/me` 는 `{"student":null}`
- [ ] 학생이 포털에서 로그인 → 타자 연습·코딩 교실에 로그인 없이 들어감. 한 곳에서 로그아웃하면 모두 풀림
- [ ] 선생님 로그인 → 대시보드, 원생 관리(학생·반·상담)가 포털 안에 뜸
- [ ] 선생님 로그아웃 → 포털 첫 화면 → 다시 "선생님 로그인" 을 누르면 **비밀번호를 물어봄**. `docker logs --since 5m oauth2-proxy` 에 `backend logout` 오류가 없음
- [ ] 관리자·강사 그룹이 아닌 Keycloak 계정: `/staff/login` 과 `/api/staff/me` 가 **403**, `campus.dlab.coding` 도 403
- [ ] 로그인하고 30분 넘게 지난 뒤에도 선생님 로그인이 유지되고, 그때 로그아웃해도 비밀번호를 물어봄. 브라우저 쿠키가 `_dlab_sso_0`·`_dlab_sso_1` 로 나뉘어 있으면 특히 확인 (auth 항목 참고)

## 본사 교안 (www 의 `/lessons/`)

본사 교안 복제본을 선생님에게만 보여 줌. 받아 오는 프로그램은 `../bonui-lessons`(컨테이너 아님, 서버의 systemd), 화면은 bonui-web 의 `lessons.html`. **본사 자료는 외부 공개 금지** → 로그인 없이 보이는 주소를 만들지 말 것

- 자료 폴더 `/home/claude/lessons-data` 의 `current/`·`web/` 만 `web` 컨테이너의 `/srv/lessons/` 아래에 따로 연결 (읽기 전용). state·history·reports 는 컨테이너에 없음. 다른 곳이면 `nginx/.env` 의 `LESSONS_DATA_DIR`
- **nginx 가 켜져 있는 동안 `current/`·`web/` 폴더 자체를 지우고 다시 만들거나 바꿔치지 말 것** (안의 파일만 바꿀 것). 컨테이너는 예전 폴더를 계속 봄 → 그랬다면 Jenkins restart(`nginx` 체크)
- `default.conf` 에서 여는 것은 둘뿐, 모두 Keycloak `관리자`·`강사`, GET·HEAD 만. 그 밖의 `/lessons/`(state·history·reports)는 404
  - `/lessons/catalog.json` ← `web/catalog.json`. 오류는 JSON (로그인 전 401)
  - `/lessons/files/<경로>` ← `current/<경로>`. 로그인 전에는 로그인 화면으로 갔다가 `lessons.html` 로 돌아옴 (파일 주소로 돌려보내면 이름의 `#`·`%`·`?`·`+` 가 깨짐)
- 미리보기는 pdf·그림(svg 제외)·mp4/mp3/wav·글자(코드 포함)와 `과목정보.html` 만, 나머지와 `?dl=1` 은 내려받기. 종류를 늘리려면 `default.conf` 의 map 과 `types`, bonui-web 의 `lessons.js`·`dev/lessons_dev.py` 를 같이
- html 의 CSP 에 `allow-same-origin` 이 있는 까닭: 없으면 그 안의 그림 요청에 로그인 쿠키가 안 붙어 그림이 깨짐. **`allow-scripts` 는 절대 넣지 말 것** (둘이 같이 있으면 막는 뜻이 없어짐)
- 심볼릭 링크는 엔진이 `current/` 안의 상대 링크로만 만들 것. state 등 자료 폴더의 다른 곳을 가리키면 컨테이너에 없어 404 (단 nginx 가 링크를 막는 것은 아니라 `/etc/…` 같은 컨테이너 안의 파일은 따라감)
- nginx(컨테이너 안 uid 101)가 읽을 수 있어야 함: 폴더 755, 파일 644 (`web/catalog.json` 도). 못 읽으면 403

배포 순서 (**nginx 설정은 만든 곳에서 실행해 보지 못함** → 1번을 꼭 할 것):

1. `bash nginx/test/lessons.sh` — 시험용 컨테이너에서 규칙 확인 (docker 를 쓸 수 있는 계정으로)
2. 두 폴더가 **모두** 있는지 확인: `ls -ld /home/claude/lessons-data/{web,current}`. 하나라도 없이 nginx 를 켜면 docker 가 root 소유로 만들어 동기화가 실패함
3. bonui-docker 를 `main` 에 push → Jenkins restart(`nginx` 체크). 새 볼륨 때문에 컨테이너를 다시 만들어야 하고(restart 가 그렇게 함), `nginx -s reload` 로는 안 됨. 몇 초 동안 모든 사이트가 끊김
4. bonui-web 을 `main` 에 push → Jenkins build(`web` 체크)

배포한 뒤 확인:

- [ ] `docker exec web nginx -t`, `docker exec web ls /srv/lessons` 가 `current`·`web` 둘뿐
- [ ] 쓰기 막힘: `docker exec web touch /srv/lessons/current/x` 와 `…/web/x` 가 `Read-only file system`
- [ ] `docker exec -u nginx web head -c 100 /srv/lessons/web/catalog.json` 이 읽힘
- [ ] 로그인 없이: `curl -i http://www.dlab.coding/lessons/catalog.json` 은 **401 JSON**, `curl -i http://www.dlab.coding/lessons/files/x.pdf` 는 **302**(auth.dlab.coding), `curl -i http://www.dlab.coding/lessons/state/lessons.db` 는 **404**, `curl -I http://www.dlab.coding/lessons.html` 은 200
- [ ] 시크릿 창과 학생 로그인으로 `lessons.html` → 로그인 안내만 보이고 메뉴에 "본사 교안" 이 없음
- [ ] 선생님 로그인 → 과목 열기, pdf 미리보기, mp4 중간으로 건너뛰기, pptx 내려받기(한글 이름), 과목 정보의 그림이 보임
- [ ] 관리자·강사가 아닌 Keycloak 계정: 두 주소 모두 403
- [ ] 로그인 30분 뒤에도 파일이 열림 (쿠키 연장)

## taja (타자 연습, 학생용)

- 이미지는 `../../bonui-taja` 에서 빌드, Jenkins build(`taja` 체크)
- 선생님 연습 `http://taja.dlab.coding/teach/` 만 SSO(관리자·강사), 기록·포인트에 안 남음. 앱은 튜터 헤더를 `TAJA_STAFF_FROM=web` 에서 온 것만 믿음
- 주소 `http://taja.dlab.coding` — 학생 화면은 Keycloak 로그인 없음. 학생은 이름 + 로그인 번호로 로그인 (campus 가 확인, 쿠키 `dlab_student` 는 `.dlab.coding`)
- 판 뒤집기(여러 명 게임)는 WebSocket(`/api/flip`, `/teach/api/flip`). 게임 상태는 앱 메모리에만 있음(프로세스 하나라 redis 없음) → 수업 중에 taja 를 배포·재시작하면 하던 게임이 사라짐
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
  - 관리자·강사 구별은 `X-Auth-Request-Groups`. 이것을 쓰는 learn 을 처음 올릴 때는 **restart(`nginx`) 먼저 → build(`learn`)** (거꾸로 하면 강사가 헤더를 꾸며 관리자가 될 수 있음)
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
  - 보호하지 않음: www(`default.conf`, 단 `/api/staff/`·`/staff/login`·`/lessons/` 는 관리자·강사)·slideshow (누구나), scratch(학생용), wiki·wikijs·jenkins(각자 OIDC 로 연결 예정), dns, login
- 보호된 사이트의 예전 주소 `<이름>.coding` 은 dlab 주소로 301 (쿠키가 안 붙어 로그인이 반복되므로)
- oauth2-proxy 가 꺼져 있으면 보호된 사이트는 500
- 로그아웃: `http://auth.dlab.coding/oauth2/sign_out` → oauth2-proxy 쿠키를 지우고 **Keycloak 세션도 끝낸 뒤** `www.dlab.coding` 으로 (공용 PC 에서 다음 사람은 비밀번호를 다시 넣어야 함)
  - `OAUTH2_PROXY_BACKEND_LOGOUT_URL` (`auth/docker-compose.yml`): oauth2-proxy 가 서버에서 Keycloak 로그아웃 주소를 `id_token_hint` 와 함께 부름. 돌아갈 주소는 nginx `auth.dlab.coding.conf`
  - **실패해도 화면에는 안 보임** (쿠키는 지워지고 Keycloak 세션만 남음). `docker logs oauth2-proxy` 에서 `backend logout` 확인. 실패하는 경우:
    Keycloak 이 꺼져 있거나 주소(realm·호스트)가 틀림 · 쿠키에 id_token 이 없음(`SESSION_COOKIE_MINIMAL`) · `_dlab_sso` 쿠키가 이미 없거나 깨짐(이때는 로그도 "getting authenticated session" 오류뿐) · Keycloak 서명 키를 바꾼 직후
  - id_token 유효 시간이 지난 것은 괜찮음 (Keycloak 은 서명만 확인)
  - 로그인이 4KB 를 넘으면 쿠키가 `_dlab_sso_0`, `_dlab_sso_1` 로 나뉨. 지금 `sso/*.inc` 는 연장된 쿠키를 하나만 전달하므로 30분 뒤 연장 때 깨질 수 있음 (아직 확인 안 함)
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
