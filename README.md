# Software Observatory – Data Pipeline Server

Everything needed to run the Software Observatory data pipeline on a server, and to rebuild it on a new one. The APIs behind the website are deployed separately, from `observatory-vm`.

| File | Purpose |
|---|---|
| `docker-compose.yml` | The pipeline's jobs: seven importers and the ETL |
| `run_pipeline.sh` | Runs the jobs in order |
| `.env.example` | Template for `.env`, which holds the credentials |
| `state/` | Curation decisions the ETL reuses between runs |

`run_pipeline.sh` does the following:

1. Runs all the importers except GitHub.
2. Transforms what they imported.
3. Imports from GitHub, then transforms that.
4. Runs the rest of the ETL, from grouping to publishing the tools collection.

## What is not in this repository

- **`.env`**: keep a copy. Without it, every credential has to be issued again.
- **The database**: MongoDB runs on another server and needs its own backups.
- **`data/`**: outputs of past runs. A new server starts without them.

## Deploy on a new server

You need a Linux server with git, curl, [Docker](https://docs.docker.com/engine/install/) and the Docker Compose plugin. Your user must be able to run `docker` without `sudo`, and MongoDB must accept connections from the server.

1. Clone this repository:

   ```sh
   git clone https://github.com/inab/observatory-pipeline-vm.git ~/observatory-pipeline-vm
   cd ~/observatory-pipeline-vm
   ```

2. Restore `.env` from your copy, or create it and fill it in:

   ```sh
   cp .env.example .env
   chmod 600 .env
   ```

   | Variable | Where it comes from |
   |---|---|
   | `MONGO_*` | The MongoDB administrator |
   | `GITHUB_TOKEN` | GitHub. Needs write access to issues and contents in `inab/research-software-etl`, where conflicts are sent to curators |
   | `GITLAB_TOKEN` | GitLab |
   | `GEPETO_API_KEY` | Gepeto, the BSC language model service |
   | `OBSERVATORY_ADMIN_TOKEN` | The admin token configured in the Observatory API |
   | `HUGGINGFACE_API_KEY` | Hugging Face. Optional; avoids download limits |

3. Pull the images:

   ```sh
   docker compose pull
   ```

4. Check the credentials and connections:

   ```sh
   docker compose run --rm rsetl check-env
   ```

5. Schedule the pipeline. Run `crontab -e` and add:

   ```
   # Full pipeline, Mondays and Thursdays. flock skips a run if the last one is still going.
   0 2 * * 1,4 flock -n /tmp/observatory-pipeline.lock $HOME/observatory-pipeline-vm/run_pipeline.sh >> $HOME/observatory-pipeline-vm/pipeline.log 2>&1
   # Web availability of the tools, daily
   0 6 * * * cd $HOME/observatory-pipeline-vm && docker compose run --rm -T rsetl run-webavailability >> webavailability.log 2>&1
   ```

To start a full run straight away, without waiting for cron:

```sh
nohup flock -n /tmp/observatory-pipeline.lock ./run_pipeline.sh >> pipeline.log 2>&1 &
```

A full run can take more than a day, mostly because of the GitHub import.

## Day to day

```sh
tail -f pipeline.log                                       # follow a run
docker compose run --rm sourceforge-importer               # run one importer
docker compose run --rm rsetl run --from-stage grouping    # run only the last step
```

**If a run fails**, fix the cause and run the remaining commands from `run_pipeline.sh` by hand. To continue the last step from a given stage, use `docker compose run --rm rsetl run --resume-run latest --from-stage <stage>`.

**To update an image**, change its tag in `docker-compose.yml`, commit, and on the server run `git pull && docker compose pull`.

**Back up the curation decisions** now and then. The ETL adds to `state/pair_decisions.jsonl` on the server, and anything not pushed is lost with it:

```sh
git add state && git commit -m "Update curation decisions" && git push
```

## License

[MIT](LICENSE)
