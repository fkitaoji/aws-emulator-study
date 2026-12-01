# 開発用 Rails イメージ（web / worker 共通）。ソースはボリュームでマウントする
FROM ruby:3.4
RUN apt-get update -qq && apt-get install -y --no-install-recommends libpq-dev postgresql-client zip \
    && rm -rf /var/lib/apt/lists/*
WORKDIR /app
ENV BUNDLE_PATH=/usr/local/bundle
