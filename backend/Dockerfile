# Stage 1: install production dependencies only
FROM node:24-alpine AS deps
WORKDIR /app
COPY package.json package-lock.json ./
RUN npm ci --omit=dev && npm cache clean --force

# Stage 2: runtime
FROM node:24-alpine
ENV NODE_ENV=production
# The runtime only runs `node src/server.js`: remove npm/yarn, whose bundled libraries carried all HIGH
# findings of this image (undici, brace-expansion - docs/trivy-triage.md v1), and apply Alpine security fixes.
RUN apk upgrade --no-cache \
 && rm -rf /usr/local/lib/node_modules/npm /usr/local/bin/npm /usr/local/bin/npx \
           /opt/yarn-* /usr/local/bin/yarn /usr/local/bin/yarnpkg
WORKDIR /app
COPY --from=deps /app/node_modules ./node_modules
COPY package.json ./
COPY src ./src
USER 1000
EXPOSE 8080
CMD ["node", "src/server.js"]
