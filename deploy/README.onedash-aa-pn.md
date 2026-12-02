# Перенос сайта и CMS на AA_PN

Собрать образ `docker build -f deploy/Dockerfile.cms -t pochtinormalnye-cms .`. Исходный PHP зафиксирован по digest, Apache `mod_rewrite` включается при сборке. Подключить перенесённое дерево сайта к `/var/www/html` и публиковать контейнер только как `127.0.0.1:8091:80`. Сохранить владельца и права `cms-data`, `uploads`, `cms-backups` и закрытого `cms-config.php`.

`Caddyfile.onedash-aa-pn` направляет CMS на порт 8091, Zoom control-agent на 3098 и его VNC на 6080. Cloudflare `pn-support-chat` остаётся действующим. Для MAX значение `MAX_PROXY_SECRET` передаётся через защищённый файл окружения systemd, а сертификаты доверия устанавливаются отдельно в `/etc/caddy/max-russian-trusted-ca.pem`. Данные доступа, секретные файлы и рабочий ключ TLS в GitHub не хранятся.

Для закрытой проверки задать `PN_SITE_ADDRESS=https://pochtinormalnye.ru:8443`, `PN_SITE_BIND=127.0.0.1` и `PN_SITE_TLS_SNIPPET` как путь к защищённому локальному фрагменту Caddy с действующим сертификатом и ключом. Проверять домен с сохранением имени и TLS, например `curl --connect-to pochtinormalnye.ru:443:127.0.0.1:8443 https://pochtinormalnye.ru/`. Проверить страницы, админку, поиск, sitemap, Zoom и чат. Для `cms-config.php`, `cms-data/` и `deploy/` ожидается отказ в доступе.

Перед приёмкой и переключением сохранять рабочий сайт на старом сервере. Во время согласованного окна обновить пользовательские данные на цели из последней копии и сверить их до включения записи. Проверить автоматический выпуск и продление HTTPS, переадресацию www, подключение Worker MAX к новому origin и новую цель GitHub Actions. Включать ровно один рабочий Zoom sender.
