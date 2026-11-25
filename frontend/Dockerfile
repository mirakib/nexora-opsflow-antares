FROM node:24-alpine AS build
WORKDIR /app
COPY package.json package-lock.json ./
RUN npm ci
COPY index.html vite.config.js ./
COPY src ./src
RUN npm run build

# nginx mainline on a supported Alpine. 1.27-alpine (Alpine 3.21, end of life) and 1.30-alpine3.24 both failed
# the DR-2 gate with fixable CRITICALs; apk upgrade applies the Alpine security fixes released after the base
# image was published (docs/trivy-triage.md v1).
FROM nginxinc/nginx-unprivileged:1.31-alpine3.24
USER root
RUN apk upgrade --no-cache
COPY nginx.conf /etc/nginx/conf.d/default.conf
COPY --from=build /app/dist /usr/share/nginx/html
USER 101
EXPOSE 8080
