#!/usr/bin/env bash
# Runs the whole data pipeline, in order. Stops at the first failure, except in
# the importers of step 1.
set -euo pipefail
cd "$(dirname "$0")"

run()       { docker compose run --rm -T "$@"; }
transform() { run --entrypoint python rsetl \
                -m src.adapters.cli.transformation.transformation --sources "$@"; }

# 1. Importers, in parallel. One failing does not stop the rest.
docker compose up bioconda-importer bioconductor-importer opeb-metrics-importer \
  opeb-tools-importer sourceforge-importer toolshed-importer || echo "WARNING: an importer failed"

# 2. Transform everything except GitHub
transform bioconda bioconda_recipes biotools bioconductor galaxy_metadata \
  toolshed galaxy sourceforge opeb_metrics

# 3. GitHub: import, then transform
run github-importer --refresh-listing-cache
transform github

# 4. The rest of the pipeline, with the latest conflict resolutions by curators
curl -fsSL --retry 5 -o state/human_conflicts_log.jsonl \
  https://raw.githubusercontent.com/inab/research-software-etl/main/human_annotations/human_conflicts_log.jsonl
run rsetl run --from-stage grouping

# 5. Semantic search: queries for new or changed tools, then the Qdrant indexes
run rsetl synthetic-queries generate
run rsetl search-index
run rsetl search-index --names
