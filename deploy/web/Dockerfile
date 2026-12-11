# Built by `make image` with the web export passed in as the named context "site":
#   docker build --build-context site=build/web -t <registry>/zonebreaker-web:<tag> deploy/web
# nginx-unprivileged runs as user 101 and listens on 8080, as the platform's restricted namespaces require.
FROM nginxinc/nginx-unprivileged:1.27-alpine
USER root
RUN rm /etc/nginx/conf.d/default.conf
COPY nginx.conf /etc/nginx/conf.d/zonebreaker.conf
COPY --from=site . /usr/share/nginx/html/
USER 101
EXPOSE 8080
