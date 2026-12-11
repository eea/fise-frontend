FROM node:22-slim AS builder

COPY . /app/
WORKDIR /app/

RUN buildDeps="ca-certificates patch git make" \
  && apt-get update \
  && apt-get install -y --no-install-recommends $buildDeps \
  && apt-get clean \
  && rm -rf /var/lib/apt/lists/* \
  && cp jsconfig.json.prod jsconfig.json \
  && mkdir -p /app/src/addons \
  && rm -rf /app/src/addons/* \
  && find /app/ -not -user node -exec chown node:node {} \+ \
  && corepack enable

USER node

ARG MAX_OLD_SPACE_SIZE=16384

RUN NODE_OPTIONS=--max_old_space_size=$MAX_OLD_SPACE_SIZE yarn \
  && NODE_OPTIONS=--max_old_space_size=$MAX_OLD_SPACE_SIZE yarn build

FROM node:22-slim

# Only Node itself is needed at runtime: drop the package managers so nothing
# can install or download code inside the pod.
RUN rm -rf /usr/local/lib/node_modules/npm /usr/local/lib/node_modules/corepack \
    /usr/local/bin/npm /usr/local/bin/npx /usr/local/bin/corepack \
    /usr/local/bin/yarn /usr/local/bin/yarnpkg /opt/yarn-*

WORKDIR /app/

# Owned by root, so the app cannot change its own code. Without --chown,
# COPY --from keeps the builder's node:node ownership of the files.
COPY --chown=0:0 --from=builder /app/package.json /app/package.json
COPY --chown=0:0 --from=builder /app/node_modules /app/node_modules
COPY --chown=0:0 --from=builder /app/build /app/build

# With a read-only root filesystem only /tmp is writable.
ENV NODE_ENV=production \
  HOME=/tmp \
  TMPDIR=/tmp

USER 1000:1000

EXPOSE 3000

CMD ["node", "build/server.js"]
