# Reconciliation on pull requests with GitHub Actions

These example workflows run a reconciliation suite on each pull request. Use
them to compare the data that a pull request builds (for example a pre-production
schema) with production before you merge.

| File | What it does |
|---|---|
| `reconciliation-gate.yaml` | Runs the suite and fails the check if the data differs. |
| `reconciliation-pr-comment.yaml` | Runs the suite, posts the result as a pull request comment, and fails the check if the data differs. |
| `recon-comment.sh` | Formats the result of `synq-recon run-check -o json` as the Markdown of that comment. |

The comment has one row for each reconciliation: its status, the row counts
of both sides, or for an `aggregate` reconciliation the groups that match. If
the run is reported to Coalesce Quality, the comment links to it. A new push to
the pull request updates the same comment, so the pull request has one
reconciliation comment. The same text goes to the job summary.

## Set up

1. Put your suite in the repository, for example at `reconciliation/suite.yaml`.
   Check it locally with `synq-recon check-config reconciliation/suite.yaml --db`.
2. Copy one workflow to `.github/workflows/` in your repository. For the comment
   workflow, also copy `recon-comment.sh` to `.github/scripts/`.
3. In the workflow, set each value marked `CHANGE`:
   - `RECON_SUITE`: the path of your suite.
   - `SYNQ_RECON_VERSION`: the CLI release to install, from the
     [releases page](https://github.com/getsynq/synq-recon/releases).
   - The `env:` of the "Run the reconciliation" step: one entry for each
     environment variable that the connections of your suite read, for example
     `password: ${WAREHOUSE_PASSWORD}`.
4. Add the warehouse credentials as repository secrets (**Settings → Secrets and
   variables → Actions**).
5. Optional: to report each run to Coalesce Quality and link the comment to
   it, add `QUALITY_CLIENT_ID` and `QUALITY_CLIENT_SECRET` as secrets. Use a
   workspace API client with `SCOPE_RECON_EDIT`. Without them, the run stays
   local.
6. Open a pull request.

## Compare the data of the pull request

The suite decides what the two sides are. To compare the data that a pull
request built with production, make the target side depend on the pull request:

- Pass `--var name=value` to `synq-recon run-check`, and use `{{name}}` in a
  `query:` or a `where:` of the suite. The workflows have a commented example
  with the pull request number.
- Or read an environment variable in a connection (`${TARGET_SCHEMA}`), and set
  it in the `env:` of the step.

Only the data that the pull request changes needs a comparison. Use `--include`
to run some reconciliations of the suite, and `window:` or `cutoff:` in the suite
to limit the rows that each run reads.

## Exit codes

The last step of each workflow exits with the exit code of `synq-recon
run-check`, so the check fails on anything but a match:

| Code | Meaning | Comment |
|---|---|---|
| `0` | Every reconciliation matched. | ✅ passed |
| `1` | The data differs. | ❌ found differences |
| `2` | At least one reconciliation could not run (a connection, a query or a timeout). | ⚠️ could not run, with the error in its row |
| `3` | The command failed before it had a result (a bad config or credential). | ⚠️ command failed. Read the job log. |

To post the comment but not fail the check on a difference, delete the last step
("Fail if the data differs") or change it to fail only on `2` and `3`.

## Limits

- A pull request from a fork gets no comment and no secrets. GitHub does not
  give either to a workflow that a fork starts.
- The workflows install the `linux_amd64` build. On an `arm64` runner, change
  the archive name to `linux_arm64`.
- The workflows run `run-check` only: one aggregate query per side for each
  reconciliation. To find which rows differ, run `synq-recon run suite.yaml
  --auto-drill` locally, or open the run in Coalesce Quality.

## Change the comment

`recon-comment.sh` needs `bash` and `jq`, which GitHub-hosted runners have. To
try it locally:

```bash
synq-recon run-check examples/ecommerce.yaml --no-report -o json > recon.json
bash examples/github-actions/recon-comment.sh recon.json $?
```

The format of `run-check -o json` is in [the operating guide](https://github.com/getsynq/synq-recon/blob/main/AGENTS.md#5-reading-the-output). For a
richer comment, write `--audit-log audit.json` in the run step and format that
file. It holds every query, count and checksum of the run.
