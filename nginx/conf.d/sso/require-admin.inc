# location 안에 include — Keycloak "관리자" 그룹만 (다른 사람은 403)
auth_request /oauth2/auth-admin;
error_page 401 = @sso_login;
auth_request_set $sso_cookie $upstream_http_set_cookie;
add_header Set-Cookie $sso_cookie;
