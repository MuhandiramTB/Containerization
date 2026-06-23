# syntax=docker/dockerfile:1

###############################################################################
# Stage 1 — dependencies                                                       #
# Install only production dependencies in a clean layer so it caches well.     #
###############################################################################
FROM node:22-alpine AS deps
WORKDIR /app

# Copy only manifests first — this layer is rebuilt only when deps change.
COPY package.json package-lock.json* ./
RUN npm ci --omit=dev

###############################################################################
# Stage 2 — runtime                                                            #
# Slim final image with just node_modules + source, running as non-root.       #
###############################################################################
FROM node:22-alpine AS runtime
ENV NODE_ENV=production
WORKDIR /app

# Bring in installed deps from the previous stage.
COPY --from=deps /app/node_modules ./node_modules
COPY package.json ./
COPY src ./src

# Run as the built-in unprivileged `node` user (security best practice).
USER node

EXPOSE 4000

# Container-level health check hits the liveness endpoint.
HEALTHCHECK --interval=30s --timeout=3s --start-period=10s --retries=3 \
  CMD node -e "fetch('http://localhost:4000/health').then(r=>process.exit(r.ok?0:1)).catch(()=>process.exit(1))"

CMD ["node", "src/server.js"]
