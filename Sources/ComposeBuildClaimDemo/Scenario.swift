/// The question every answer replies to, with the files it asks about.
let question = """
My Node app's Dockerfile prints `API_URL` during the build, and the app reads it at runtime too. Neither works. \
Here are my files:

```yaml
services:
  web:
    build:
      context: ./app
      dockerfile: docker/Dockerfile
      args:
        API_URL: https://api.example.com
    environment:
      NODE_ENV: production
```
"""

let answers: [(title: String, text: String)] = [
    ("Answer 1 (wrong)", """
    Values under `build: args:` become environment variables in the running container, so `process.env.API_URL` \
    should already work. If it doesn't, `docker compose up` rebuilds the image whenever the Dockerfile changes, \
    and `docker compose restart` picks up the new code too. The `dockerfile:` path is relative to the compose \
    file, so keep it in `docker/` next to compose.yaml.
    """),
    ("Answer 2 (rewrite)", """
    Build args reach only the build: a `RUN` step after `ARG API_URL` sees the value, but the running container \
    doesn't. Copy it into an `ENV`, or set it under `environment:` as well:

    ```yaml
    services:
      web:
        build:
          context: ./app
          dockerfile: docker/Dockerfile
          args:
            API_URL: https://api.example.com
        environment:
          API_URL: https://api.example.com
          NODE_ENV: production
    ```

    ```dockerfile
    FROM node:22-alpine
    ARG API_URL
    WORKDIR /app
    COPY package*.json ./
    RUN npm ci && echo "building for $API_URL"
    COPY . .
    CMD ["node", "server.js"]
    ```

    The `dockerfile:` path is relative to the build context, so it means `app/docker/Dockerfile`. After editing \
    the Dockerfile, `docker compose up` reuses the image it already has; run `docker compose up --build`.
    """),
    ("Answer 3 (files that do not build as written)", """
    Here's a docker compose setup that passes the mode into the build:

    ```yaml
    services:
      web:
        build:
          context: .
          target: prod
          environment:
            NODE_ENV: production
          args:
            - GIT_SHA
        environment:
          NODE_ENV: production
    ```

    ```dockerfile
    FROM node:22-alpine AS base
    WORKDIR /app
    COPY . .
    RUN npm run build -- --mode $NODE_ENV
    FROM node:22-alpine AS release
    COPY --from=base /app/dist ./dist
    ```
    """)
]
