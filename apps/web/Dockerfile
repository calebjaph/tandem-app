FROM node:24-alpine AS build

WORKDIR /app

COPY package.json package-lock.json ./
RUN npm ci

COPY tsconfig.json vite.config.ts index.html ./
COPY src ./src

ARG VITE_DEFAULT_SERVER_URL=""
ARG VITE_FORCE_RELAY=false
ENV VITE_DEFAULT_SERVER_URL=$VITE_DEFAULT_SERVER_URL
ENV VITE_FORCE_RELAY=$VITE_FORCE_RELAY

RUN npm run build

FROM nginx:alpine

COPY nginx.conf /etc/nginx/conf.d/default.conf
COPY --from=build /app/dist /usr/share/nginx/html

EXPOSE 80
