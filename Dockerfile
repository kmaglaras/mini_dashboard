# ---- Build stage: compile the app and assets into a release ----
FROM hexpm/elixir:1.20.5-erlang-28.5.0.10-alpine-3.25.1 AS builder
RUN apk add --no-cache git
WORKDIR /app
ENV MIX_ENV=prod
RUN mix local.hex --force && mix local.rebar --force

# Dependencies first, so they're cached between builds
COPY mix.exs mix.lock ./
RUN mix deps.get --only prod
COPY config/config.exs config/prod.exs config/
RUN mix deps.compile && mix assets.setup

# App code and assets
COPY priv priv
COPY lib lib
COPY assets assets
RUN mix compile && mix assets.deploy

COPY config/runtime.exs config/
RUN mix release

# ---- Run stage: slim image with just the release ----
FROM alpine:3.25.1
RUN apk upgrade --no-cache && apk add --no-cache libstdc++ openssl ncurses-libs ca-certificates
ENV LANG=C.UTF-8 MIX_ENV=prod PHX_SERVER=true
WORKDIR /app
COPY --from=builder --chown=nobody:root /app/_build/prod/rel/mini_dashboard ./
USER nobody
CMD ["/app/bin/mini_dashboard", "start"]
