# location 안에 include — 로그인한 사람 누구나 (sso/server.inc 도 같은 server 에 있어야 함)
auth_request /oauth2/auth;
error_page 401 = @sso_login;
# oauth2-proxy 가 로그인을 연장하며 새로 준 쿠키를 브라우저에 전달
auth_request_set $sso_cookie $upstream_http_set_cookie;
add_header Set-Cookie $sso_cookie;
