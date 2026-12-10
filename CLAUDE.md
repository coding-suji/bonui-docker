# bonui-docker

학원 서버(`dhhong-server`)의 Docker 서비스 설정. 서버 경로는 `/home/dhhong/docker`.

## 구조 (서비스마다 같은 패턴)

- 서비스별 폴더 `<이름>/docker-compose.yml`
  - `container_name` 지정, `restart: unless-stopped`
  - 외부 네트워크 `bonui_net` (`external: true`) 에 연결
- `nginx/` = nginx 컨테이너 `web` (`nginx:latest`, 80 포트, 서버 경로 `~/docker/nginx`)
  - 재시작: Jenkins **Nginx-Restart** job (`nginx/Jenkinsfile.restart`, 수동 실행, `nginx -t` 통과해야 재시작)
  - `www/` 에 bonui 정적 파일 (bonui 저장소의 `make install`)
  - `conf.d/<이름>.coding.conf` 서비스마다 `server_name <이름>.coding` 한 개
  - 프록시 대상은 컨테이너 이름(`http://jenkins:8080`, `http://slideshow:8765`) 또는 `172.16.0.2:<포트>`
- `Jenkinsfile.restart` = Jenkins 폴더 **Docker** 의 job 들이 같이 쓰는 재시작 파이프라인 (수동 실행)
  - job 이름이 대상: `all` 또는 서비스 폴더 이름 (`db`, `dns`, `login`, `mediawiki`, `wiki.js`, `scratch`, `slideshow`, `signage`, `nginx`)
  - 서버 `~/docker` 를 job 이 받은 최신본으로 fast-forward 한 뒤 `docker compose up -d --force-recreate --no-build`
  - 새 서비스를 추가하면 이 파일의 `ALL` 목록과 Docker 폴더에 같은 이름의 job 추가
- `dns/` = technitium DNS (`dns.coding`) — `*.coding` 레코드 관리
- 서비스: web, dns, db(postgres), wiki.js, mediawiki, jenkins, scratch, login(keycloak), slideshow, signage

## 새 서비스 추가

1. `<이름>/docker-compose.yml` (위 패턴)
2. `nginx/conf.d/<이름>.coding.conf`
3. DNS 에 `<이름>.coding` → 서버 IP 레코드 추가 (technitium 웹 UI)
4. `Jenkinsfile.restart` 의 `ALL` 에 추가, Jenkins Docker 폴더에 `<이름>` job 추가 후 실행, 그다음 Docker/nginx 실행

## slideshow

- 이미지는 `../../slideshow-maker` (서버: `/home/dhhong/slideshow-maker`) 에서 빌드, 데이터는 `slideshow_data` 볼륨
- GTX 960 사용: `deploy.resources` GPU 예약 (`gpu, compute, video, utility`) — NVENC 는 libcuda(compute)와 libnvidia-encode(video) 둘 다 필요
- 서버에 nvidia-container-toolkit 이 없으면 컨테이너가 시작되지 않음

## signage

- 이미지는 `../../signage` (서버: `/home/dhhong/signage`) 에서 빌드, 데이터는 서버 폴더 `signage/data` (bind mount, git 제외) — 재배포해도 TV·예약 유지
- 예외적으로 `network_mode: host` (TV 를 켜는 Wake-on-LAN 브로드캐스트가 브리지를 넘지 못함) → bonui_net 미사용, nginx 는 `172.16.0.2:8790`
- `TZ=Asia/Seoul` 이 예약 시각 기준

## 알려진 문제 (아직 손대지 않음)

- `bonui/docker-compose.yml` 은 mediawiki 설정을 복사한 것이고, 정의되지 않은 `mediawiki_net` 을 써서 동작하지 않음
- jenkins 와 `bonui/` 가 둘 다 호스트 8080 포트 사용
- 비밀번호는 서비스 폴더의 `.env` (git 제외, `.env.example` 참고). `mediawiki/LocalSettings.php` 에는 아직 비밀번호·키가 평문으로 커밋되어 있음. 이 파일에 비밀번호를 적지 말 것

## 작업 방식

- 커밋은 `main` 에 바로. 커밋·push 는 요청할 때만
- 질문에는 답만 할 것. 시키지 않은 작업을 하지 않음
