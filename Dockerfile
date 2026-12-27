FROM ruby:3.4.13-slim-bookworm@sha256:b9ca1b2b1f19a50b4f496c5c3af813151dd03a19ee053c157c4ee569c1e581bb AS base
WORKDIR /app
RUN apt-get update && apt-get install -y --no-install-recommends libmariadb3 libyaml-0-2 && \
    rm -rf /var/lib/apt/lists/*

# Vulnerability database for bin/bundler-audit, pinned to one commit and fetched at build time only.
# The app stage gets the files but no git, and nothing is downloaded at run time.
# To update: change ADVISORY_DB_COMMIT (full 40-character SHA of rubysec/ruby-advisory-db), and rebuild.
# The commit used is also written to /opt/ruby-advisory-db.commit in the image (SHA and commit date).
FROM base AS advisory-db
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates git && \
    rm -rf /var/lib/apt/lists/*
ARG ADVISORY_DB_COMMIT=b1a41cd1d1464a317abc560eec50da5e5000af9e
RUN git init /opt/ruby-advisory-db && \
    git -C /opt/ruby-advisory-db fetch --depth 1 https://github.com/rubysec/ruby-advisory-db.git "$ADVISORY_DB_COMMIT" && \
    git -C /opt/ruby-advisory-db checkout --detach FETCH_HEAD && \
    test "$(git -C /opt/ruby-advisory-db rev-parse HEAD)" = "$ADVISORY_DB_COMMIT" && \
    git -C /opt/ruby-advisory-db log -1 --format='%H %cI' > /opt/ruby-advisory-db.commit && \
    echo "advisory-db commit: $(cat /opt/ruby-advisory-db.commit)" && \
    rm -rf /opt/ruby-advisory-db/.git

FROM base AS build-tools
RUN apt-get update && apt-get install -y --no-install-recommends \
      build-essential default-libmysqlclient-dev libyaml-dev pkg-config && \
    rm -rf /var/lib/apt/lists/*

FROM build-tools AS gems
ENV BUNDLE_FROZEN=1
COPY Gemfile Gemfile.lock .ruby-version ./
RUN bundle install

# Updates Gemfile.lock after Gemfile changes. BUNDLE_FROZEN is not set here, unlike the gems stage, so Bundler may rewrite the file.
# No --update: only the gems whose requirement changed in Gemfile, and the dependencies they need, are resolved again; other gems keep their versions.
# bin/app-docker lock exports the result through the lock-out stage.
FROM build-tools AS lock
COPY Gemfile Gemfile.lock .ruby-version ./
RUN bundle lock

# Holds only Gemfile.lock, so that `docker buildx build --target lock-out --output type=local,dest=<dir>` writes just that file to <dir>.
FROM scratch AS lock-out
COPY --from=lock /app/Gemfile.lock /Gemfile.lock

FROM base AS app
ENV BUNDLE_FROZEN=1
RUN groupadd --system --gid 1000 rails && \
    useradd rails --uid 1000 --gid 1000 --create-home --shell /bin/bash && \
    chown rails:rails /app
COPY --from=gems /usr/local/bundle /usr/local/bundle
COPY --from=advisory-db /opt/ruby-advisory-db /opt/ruby-advisory-db
COPY --from=advisory-db /opt/ruby-advisory-db.commit /opt/ruby-advisory-db.commit
ENV BUNDLER_AUDIT_DB=/opt/ruby-advisory-db
COPY --chown=rails:rails . .
USER 1000:1000
ENTRYPOINT ["/bin/sh", "/app/bin/app-entrypoint"]
