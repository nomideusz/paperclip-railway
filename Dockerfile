# Official Paperclip image plus a first-boot step that creates the admin
# account from Railway variables (public deployments have no browser claim).
ARG PAPERCLIP_VERSION=2026.1012.0
# upgrade: skip
FROM node:24.24.0-trixie-slim AS node
FROM ghcr.io/paperclipai/paperclip:${PAPERCLIP_VERSION}
# Railway serves the app on a public HTTPS domain: authenticated + public
# exposure (login required, explicit public URL), migrations applied on boot,
# client IPs taken from the one Railway edge hop for rate limits.
ENV PAPERCLIP_DEPLOYMENT_EXPOSURE=public \
    PAPERCLIP_MIGRATION_AUTO_APPLY=true \
    TRUST_PROXY=1
# Node.js 24 before 24.22.1 can be made to corrupt its memory with a crafted
# Brotli body (CVE-2026-111497), and Paperclip unpacks request bodies before it
# checks who sent them. Paperclip 2026.1012.0 ships 24.21.0, so put a fixed
# release of the same major in its place. A newer PAPERCLIP_VERSION keeps its own
# Node.js; the build stops if that one is affected (26 needs 26.15.1 for
# CVE-2026-143945).
COPY --from=node /usr/local/bin/node /opt/railway/node
RUN if node -e 'const [a, b] = process.versions.node.split("."); process.exit(a == 24 && b < 24 ? 0 : 1)'; then \
      install -m 755 /opt/railway/node /usr/local/bin/node; \
    fi \
    && rm /opt/railway/node \
    && node -e 'const [a, b, c] = process.versions.node.split(".").map(Number); \
      const ok = (a === 24 && b >= 24) || (a === 26 && (b > 15 || (b === 15 && c >= 1))) || a > 26; \
      console.log("Node.js", process.version, ok ? "ok" : "is affected by a known hole: set PAPERCLIP_VERSION to another release"); \
      process.exit(ok ? 0 : 1)'
COPY railway-seed-admin.mjs /opt/railway/railway-seed-admin.mjs
COPY railway-entrypoint.sh /opt/railway/railway-entrypoint.sh
ENTRYPOINT ["/usr/bin/tini", "--", "/opt/railway/railway-entrypoint.sh"]
CMD ["node", "--import", "./server/node_modules/tsx/dist/loader.mjs", "server/dist/index.js"]
