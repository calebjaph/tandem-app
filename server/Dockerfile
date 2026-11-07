# syntax=docker/dockerfile:1.7

FROM node:24-alpine AS build
WORKDIR /app
COPY package.json package-lock.json ./
RUN npm ci
COPY tsconfig.json ./
COPY src ./src
RUN npm run build && npm prune --omit=dev

FROM node:24-alpine AS runtime
ENV NODE_ENV=production
WORKDIR /app
RUN addgroup -S tandem && adduser -S -G tandem tandem
COPY --from=build --chown=tandem:tandem /app/package.json ./package.json
COPY --from=build --chown=tandem:tandem /app/node_modules ./node_modules
COPY --from=build --chown=tandem:tandem /app/dist ./dist
USER tandem
EXPOSE 8080
HEALTHCHECK --interval=30s --timeout=5s --start-period=15s --retries=3 \
  CMD wget -qO- http://127.0.0.1:8080/api/health >/dev/null || exit 1
CMD ["node", "dist/index.js"]
