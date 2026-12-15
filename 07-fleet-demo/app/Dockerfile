# Demo image: nginx serving a static memory game that shows the CPU architecture it runs on.
# Built for linux/amd64 and linux/arm64. There is deliberately no RUN instruction, so the build
# never has to execute foreign-architecture code (no emulation needed on either builder).
FROM nginx:1.27-alpine

# Links the ghcr package to this repository (permissions, and shows up on the repo page).
LABEL org.opencontainers.image.source="https://github.com/israserg/onprem-k3s-training"

COPY index.html /usr/share/nginx/html/index.html
COPY logo.svg style.css game.js /usr/share/nginx/html/
# Executable bit comes from git (mode 755). Plain COPY keeps it; COPY --chmod is not used because
# the Jenkins pipeline builds with Kaniko.
COPY 40-show-arch.sh /docker-entrypoint.d/40-show-arch.sh

EXPOSE 80
