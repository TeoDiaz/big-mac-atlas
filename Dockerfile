# Build stage — compiles the Elixir release and JS assets
FROM hexpm/elixir:1.18.4-erlang-27.3.4-debian-bookworm-20250428-slim AS build

# Install build tools
RUN apt-get update -y && apt-get install -y build-essential git curl \
    && apt-get clean && rm -f /var/lib/apt/lists/*_*

# Install Node.js 20 for asset compilation
RUN curl -fsSL https://deb.nodesource.com/setup_20.x | bash - \
    && apt-get install -y nodejs \
    && apt-get clean

WORKDIR /app

# Set build environment
ENV MIX_ENV="prod"
ENV ERL_FLAGS="+JPperf true"

# Install hex and rebar
RUN mix local.hex --force && mix local.rebar --force

# Copy dependency specs and fetch deps first (layer cache)
COPY mix.exs mix.lock ./
RUN mix deps.get --only $MIX_ENV
RUN mkdir config

# Copy compile-time config
COPY config/config.exs config/${MIX_ENV}.exs config/
RUN mix deps.compile

# Compile JS/CSS assets
COPY assets/package.json assets/package-lock.json* ./assets/
RUN npm install --prefix assets

COPY priv priv
COPY assets assets

RUN mix assets.deploy

# Compile the application
COPY lib lib
RUN mix compile

# Copy runtime config last (it reads env vars at runtime, not build time)
COPY config/runtime.exs config/

COPY rel rel
RUN mix release

# -----------------------------------------------------------------------
# Production stage — minimal runtime image
FROM debian:bookworm-slim AS app

RUN apt-get update -y && apt-get install -y libstdc++6 openssl libncurses5 locales ca-certificates \
    && apt-get clean && rm -f /var/lib/apt/lists/*_*

# Set locale
RUN sed -i '/en_US.UTF-8/s/^# //g' /etc/locale.gen && locale-gen
ENV LANG="en_US.UTF-8"
ENV LANGUAGE="en_US:en"
ENV LC_ALL="en_US.UTF-8"

WORKDIR /app
RUN chown nobody /app

# Only copy the compiled release
COPY --from=build --chown=nobody:root /app/_build/prod/rel/big_mac_atlas ./

USER nobody

CMD ["/app/bin/server"]
