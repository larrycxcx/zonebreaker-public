# Built by deploy/web/deploy.ps1 with the web export passed in as the named context "site":
#   docker build --build-context site=build/web -t zonebreaker-web:local deploy/web
FROM nginx:1.27-alpine
RUN rm /etc/nginx/conf.d/default.conf
COPY nginx.conf /etc/nginx/conf.d/zonebreaker.conf
COPY --from=site . /usr/share/nginx/html/
EXPOSE 8080 8443
