FROM node:22-bookworm-slim
WORKDIR /app/studio
COPY studio/package*.json ./
RUN npm ci --omit=dev && mkdir /data && chown node:node /data
COPY studio/*.js studio/plans.json ./
COPY studio/public ./public
COPY build/web /app/build/web
USER node
ENV NODE_ENV=production DB_FILE=/data/studio.db
EXPOSE 8080
HEALTHCHECK CMD node -e "fetch('http://localhost:8080/health').then(r=>process.exit(r.ok?0:1))"
CMD ["node","server.js"]
