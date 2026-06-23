# syntax=docker/dockerfile:1

###############################################################################
# Stage 1 — build                                                              #
# Compile the React app into static assets with Vite.                          #
###############################################################################
FROM node:22-alpine AS build
WORKDIR /app

COPY package.json package-lock.json* ./
RUN npm ci

COPY . .

# Optional API base URL baked in at build time (defaults to same-origin /api).
ARG VITE_API_BASE_URL=""
ENV VITE_API_BASE_URL=$VITE_API_BASE_URL
RUN npm run build

###############################################################################
# Stage 2 — serve                                                              #
# Copy the static bundle into a tiny Nginx image. No Node in the final image.  #
###############################################################################
FROM nginx:1.27-alpine AS serve

# Custom config proxies /api to the backend and serves the SPA.
COPY nginx.conf /etc/nginx/conf.d/default.conf
COPY --from=build /app/dist /usr/share/nginx/html

EXPOSE 80

HEALTHCHECK --interval=30s --timeout=3s --start-period=5s --retries=3 \
  CMD wget -qO- http://localhost:80/ >/dev/null 2>&1 || exit 1

CMD ["nginx", "-g", "daemon off;"]
