# SSO 로그인 (Keycloak + oauth2-proxy) — 보호할 사이트의 server { } 안에 include
#
#   server {
#       include /etc/nginx/conf.d/sso/server.inc;
#       location / {
#           include /etc/nginx/conf.d/sso/require.inc;         # 로그인한 사람 누구나
#           (또는 sso/require-admin.inc)                        # 관리자 그룹만
#           proxy_pass ...;
#       }
#   }
#
#   로그인 안 했으면 http://auth.dlab.coding 로 보내 Keycloak 로그인 후 원래 주소로 돌아옴
#   oauth2-proxy 가 꺼져 있으면 보호된 사이트는 500 (nginx 자체는 뜸)

resolver 127.0.0.11 valid=30s ipv6=off;

# 예전 주소(<이름>.coding)는 로그인 쿠키(.dlab.coding)가 안 붙어 로그인이 계속 반복됨 → dlab 주소로 보냄
if ($host ~ ^([^.]+)\.coding$) {
    return 301 http://$1.dlab.coding$request_uri;
}

# 로그인 확인 (nginx 내부 전용)
location = /oauth2/auth {
    internal;
    set $oauth2 http://oauth2-proxy:4180;
    proxy_pass $oauth2/oauth2/auth;
    proxy_pass_request_body off;
    proxy_set_header Content-Length "";
    proxy_set_header Host $host;
    proxy_set_header X-Forwarded-Proto $scheme;
    proxy_buffer_size 128k;
    proxy_buffers 4 256k;
}

# 로그인 + 관리자 그룹 확인. 그룹 이름 "관리자" 를 URL 인코딩한 값
#   Keycloak 의 그룹 이름을 바꾸면 여기도 바꿔야 함 (python3 -c "import urllib.parse as u;print(u.quote('이름'))")
location = /oauth2/auth-admin {
    internal;
    set $oauth2 http://oauth2-proxy:4180;
    proxy_pass $oauth2/oauth2/auth?allowed_groups=%EA%B4%80%EB%A6%AC%EC%9E%90;
    proxy_pass_request_body off;
    proxy_set_header Content-Length "";
    proxy_set_header Host $host;
    proxy_set_header X-Forwarded-Proto $scheme;
    proxy_buffer_size 128k;
    proxy_buffers 4 256k;
}

# 로그인 + 관리자 또는 강사 그룹 확인 (원생 관리 등 학생 개인정보를 다루는 사이트)
location = /oauth2/auth-staff {
    internal;
    set $oauth2 http://oauth2-proxy:4180;
    proxy_pass $oauth2/oauth2/auth?allowed_groups=%EA%B4%80%EB%A6%AC%EC%9E%90,%EA%B0%95%EC%82%AC;
    proxy_pass_request_body off;
    proxy_set_header Content-Length "";
    proxy_set_header Host $host;
    proxy_set_header X-Forwarded-Proto $scheme;
    proxy_buffer_size 128k;
    proxy_buffers 4 256k;
}

location @sso_login {
    return 302 http://auth.dlab.coding/oauth2/start?rd=$scheme://$host$request_uri;
}
