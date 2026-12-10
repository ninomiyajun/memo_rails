# Run using bin/ci

CI.run do
  # Each step runs the same command as the matching action of bin/memo-docker (the steps are also listed in the ci row of AGENTS.md).
  # Change both together. Checks whose result changes with time or network (freshness) do not belong here.
  step "Style: Ruby", "bin/rubocop"

  step "Security: Brakeman code analysis", "bundle exec brakeman --quiet --no-pager --exit-on-warn --exit-on-error"

  # Reads the advisory database pinned in the Dockerfile (ADVISORY_DB_COMMIT). No network at run time.
  step "Security: Gem audit", "bin/bundler-audit check"

  # Needs the test database.
  step "Database: Active Record Doctor", "bin/rails active_record_doctor"

  step "Tests: Rails", "bin/rails test"

  # Keep this step last: it empties (db:purge) and rebuilds the test database, stops unless it runs in the test environment on memo_test, and its migrate:redo rewrites db/schema.rb inside the container.
  # db/schema.rb is moved aside before db:migrate because db:migrate loads that file, instead of running the migrations, when the database has no migration records.
  # The script is the same text as in the schemacheck action of bin/memo-docker (see the note at the top of this block).
  step "Database: Schema consistency", "bash", "-c", <<~'SH'
    set -eu
    test "${RAILS_ENV:-}:${MEMO_DATABASE:-}" = "test:memo_test" || { echo "schemacheck runs only in the test environment on memo_test"; exit 1; }
    echo "== schemacheck 0: save the committed db/schema.rb"
    test -f db/schema.rb || { echo "db/schema.rb does not exist"; exit 1; }
    cp db/schema.rb /tmp/schema.orig.rb
    echo "== schemacheck 1: db:purge (drop and recreate the test database)"
    bin/rails db:purge
    echo "== schemacheck 2: check that the test database is empty"
    bin/rails runner "abort(\"the test database is not empty\") unless ActiveRecord::Base.lease_connection.tables.empty?"
    echo "== schemacheck 3: move db/schema.rb aside, then db:migrate (all migrations)"
    mv db/schema.rb /tmp/schema.moved.rb
    bin/rails db:migrate
    echo "== schemacheck 4: db/schema.rb written by migrate vs the committed one"
    diff -u /tmp/schema.orig.rb db/schema.rb
    echo "== schemacheck 5: db:migrate:redo"
    bin/rails db:migrate:redo
    echo "== schemacheck 6: db/schema.rb written by redo vs the committed one"
    diff -u /tmp/schema.orig.rb db/schema.rb
    echo "== schemacheck: OK"
  SH
end
