#!/bin/bash
# /lessons/ (본사 교안) 의 nginx 규칙 시험 — docker 를 쓸 수 있는 사람이 배포 전에 실행: bash nginx/test/lessons.sh
#   진짜 default.conf 와 sso/ 를 시험용 nginx 컨테이너(bonui-lessons-test, 127.0.0.1:8099)에 넣고, 가짜 로그인 확인 서버와
#   지어낸 자료로 요청해 봄. 운영 컨테이너·자료는 건드리지 않음. 이미지는 이미 있는 nginx:latest (내려받지 않음)
#   가짜 로그인: 쿠키 _dlab_sso=staff → 통과(새 쿠키도 줌), other → 403, broken → 500, 그 밖 → 401
set -u
here=$(cd "$(dirname "$0")/.." && pwd)
name=bonui-lessons-test
base=http://127.0.0.1:8099
tmp=$(mktemp -d)
trap 'docker rm -f $name >/dev/null 2>&1; docker network rm $name >/dev/null 2>&1; rm -rf "$tmp"' EXIT

d="$tmp/data"; c="$d/current/정규 교안/DS-1 과목"
mkdir -p "$d/web" "$d/state" "$c/.숨김" "$d/current/정규 교안/DS-2 과목"
echo '{"categories":[]}' > "$d/web/catalog.json"
echo secret > "$d/state/lessons.db"
echo x > "$c/.숨김/a.txt"
for f in '과목정보.html' '웹.html' '그림.svg' '대문자.PDF' '100% 완성 #3+a?.pdf' 'a.pptx' '코드.py' '확장자없음' 'index.html'; do echo '가나다라 0123456789' > "$c/$f"; done
head -c 100000 /dev/zero > "$c/v.mp4"
ln -s '../DS-1 과목' "$d/current/정규 교안/DS-2 과목/같은 폴더"
ln -s ../../../state/lessons.db "$d/current/정규 교안/DS-2 과목/escape.pdf"
ln -s ../../../state "$d/current/정규 교안/DS-2 과목/escape"
cat "$d/current/정규 교안/DS-2 과목/escape.pdf" "$d/current/정규 교안/DS-2 과목/escape/lessons.db" >/dev/null || exit 1  # 밖에서는 이어진 링크여야 시험이 됨
chmod -R a+rX "$tmp"

cat > "$tmp/fake-auth.conf" <<'F'
map $cookie__dlab_sso $fake_status { default 401; staff 202; other 403; broken 500; }
map $cookie__dlab_sso $fake_cookie { default ""; staff "_dlab_sso=new; Path=/"; }
server {
    listen 4180;
    location / {
        add_header Set-Cookie $fake_cookie always;
        if ($fake_status = 401) { return 401; }
        if ($fake_status = 403) { return 403; }
        if ($fake_status = 500) { return 500; }
        return 202;
    }
}
F
chmod a+r "$tmp/fake-auth.conf"

docker network create $name >/dev/null || exit 1
docker run -d --pull never --name $name --network $name --network-alias oauth2-proxy -p 127.0.0.1:8099:80 \
  -v "$here/conf.d/default.conf:/etc/nginx/conf.d/default.conf:ro" -v "$here/conf.d/sso:/etc/nginx/conf.d/sso:ro" \
  -v "$tmp/fake-auth.conf:/etc/nginx/conf.d/fake-auth.conf:ro" -v "$d/current:/srv/lessons/current:ro" -v "$d/web:/srv/lessons/web:ro" nginx:latest >/dev/null || exit 1
sleep 2
docker exec $name nginx -t || { docker logs $name; exit 1; }

fail=0
# t <설명> <로그인: staff|other|broken|-> <상태 코드> <응답 헤더에 있어야 할 정규식 또는 !없어야 할 것> <주소> [curl 옵션…]
t() {
  local what=$1 who=$2 want=$3 header=$4 url=$5; shift 5
  local out code ok=1
  out=$(curl -s -D - -o "$tmp/body" --path-as-is -H 'Host: www.dlab.coding' -b "_dlab_sso=$who" "$@" "$base$url" | tr -d '\r')
  code=$(head -1 <<<"$out" | cut -d' ' -f2)
  [ "$code" = "$want" ] || ok=0
  if [ "${header:0:1}" = '!' ]; then ! grep -qiE -- "${header:1}" <<<"$out" || ok=0; else grep -qiE -- "$header" <<<"$out" || ok=0; fi
  if [ $ok = 1 ]; then echo "통과  $what"; else fail=1; echo "실패  $what  (받은 코드 $code)"; sed 's/^/        /' <<<"$out"; fi
}

F=/lessons/files/%EC%A0%95%EA%B7%9C%20%EA%B5%90%EC%95%88/DS-1%20%EA%B3%BC%EB%AA%A9
E=/lessons/files/%EC%A0%95%EA%B7%9C%20%EA%B5%90%EC%95%88/DS-2%20%EA%B3%BC%EB%AA%A9
G=$E/%EA%B0%99%EC%9D%80%20%ED%8F%B4%EB%8D%94
INFO=$F/%EA%B3%BC%EB%AA%A9%EC%A0%95%EB%B3%B4.html
ODD=$F/100%25%20%EC%99%84%EC%84%B1%20%233%2Ba%3F.pdf
C=/lessons/catalog.json

t '목록: 로그인 전 401 JSON'            -      401 'content-type: application/json' $C
t '목록: 다른 그룹 403 JSON'            other  403 'content-type: application/json' $C
t '목록: 로그인 서버 고장 503 JSON'     broken 503 'content-type: application/json' $C
t '목록: 선생님'                        staff  200 'content-type: application/json' $C
t '목록: 연장된 쿠키'                   staff  200 'set-cookie: _dlab_sso=new' $C
t '목록: 보안 헤더'                     staff  200 'x-content-type-options: nosniff' $C
t '목록: POST'                          staff  405 '' $C -X POST
t '파일: 로그인 전에는 로그인 화면으로' -      302 'location: http://auth.dlab.coding/oauth2/start\?rd=http://www.dlab.coding/lessons.html' $F/a.pptx
t '파일: 다른 그룹'                     other  403 '!content-disposition' $F/a.pptx
t '파일: 로그인 서버 고장'              broken 500 '!content-disposition' $F/a.pptx
t '파일: 없는 파일도 로그인 전에는 302' -      302 '' $F/none.pdf
t '파일: 없는 파일'                     staff  404 '' $F/none.pdf
t 'pptx 는 내려받기'                    staff  200 "content-disposition: attachment; filename\*=UTF-8''a.pptx" $F/a.pptx
t '파일: 연장된 쿠키'                   staff  200 'set-cookie: _dlab_sso=new' $F/a.pptx
t '파일: nosniff'                       staff  200 'x-content-type-options: nosniff' $F/a.pptx
t '파일: 캐시'                          staff  200 'cache-control: private, no-cache' $F/a.pptx
t '대문자 확장자 pdf 미리보기'          staff  200 'content-disposition: inline' $F/%EB%8C%80%EB%AC%B8%EC%9E%90.PDF
t '# % + ? 이름'                        staff  200 "inline; filename\*=UTF-8''100%25%20" "$ODD"
t '?dl=1 은 내려받기'                   staff  200 'content-disposition: attachment' "$ODD?dl=1"
t '코드는 utf-8 글자'                   staff  200 'content-type: text/plain; charset=utf-8' $F/%EC%BD%94%EB%93%9C.py
t 'svg 는 내려받기'                     staff  200 'content-disposition: attachment' $F/%EA%B7%B8%EB%A6%BC.svg
t '확장자 없는 파일'                    staff  200 'content-type: application/octet-stream' $F/%ED%99%95%EC%9E%A5%EC%9E%90%EC%97%86%EC%9D%8C
t '과목정보: 화면으로'                  staff  200 'content-disposition: inline' $INFO
t '과목정보: 스크립트 막기'             staff  200 "content-security-policy: sandbox .*default-src 'none'" $INFO
t '과목정보: 형식'                      staff  200 'content-type: text/html; charset=utf-8' $INFO
t '다른 html 은 내려받기'               staff  200 'content-disposition: attachment' $F/%EC%9B%B9.html
t '다른 html 도 CSP'                    staff  200 'content-security-policy: sandbox' $F/%EC%9B%B9.html
t '상대 심볼릭 링크'                    staff  200 'content-disposition: attachment' $G/a.pptx
t '밖을 가리키는 링크(파일)'            staff  404 '!content-disposition' $E/escape.pdf
t '밖을 가리키는 링크(폴더)'            staff  404 '!content-disposition' $E/escape/lessons.db
t '영상 일부(Range)'                    staff  206 'content-range: bytes 10-19/100000' $F/v.mp4 -r 10-19
t 'HEAD'                                staff  200 'content-length: 100000' $F/v.mp4 -I
t 'POST'                                staff  405 '' $F/a.pptx -X POST
etag=$(curl -sI -H 'Host: www.dlab.coding' -b _dlab_sso=staff "$base$INFO" | tr -d '\r' | sed -n 's/^etag: //Ip')
t '304 에서도 inline 그대로'            staff  304 'content-disposition: inline' $INFO -H "If-None-Match: $etag"
t '폴더(빗금)'                          staff  404 '' $F/
t '폴더(빗금 없이)'                     staff  301 '' $F
t '맨 위 폴더'                          staff  404 '' /lessons/files/
t '점으로 시작하는 폴더'                staff  404 '' $F/.%EC%88%A8%EA%B9%80/a.txt
t 'state 는 안 열림'                    staff  404 '' /lessons/state/lessons.db
t '../ 로 나가기'                       staff  404 '' /lessons/files/../state/lessons.db
t '%2e%2e%2f 로 나가기'                 staff  404 '' /lessons/files/%2e%2e%2fstate/lessons.db
t 'files.. 로 나가기'                   staff  404 '' /lessons/files../state/lessons.db
t '두 번 인코딩한 ..'                   staff  404 '' /lessons/files/%252e%252e/state/lessons.db
t '/lessons/ 그 밖'                     staff  404 '' /lessons/
t '로그인 확인 주소는 밖에서 못 부름'   staff  404 '' /oauth2/auth-staff
t '다른 API 는 그대로 404'              staff  404 'application/json' /api/students
[ $fail = 0 ] && echo '모두 통과' || echo '실패한 것이 있습니다'
exit $fail
