# Ops app platform

The shared part of Algo's Ops apps: the workflows every app deploys, rolls back and reports
through, and the one-time Google Cloud setup behind them. Apps themselves start from
[ops-app-template](https://github.com/algo-tech-projects/ops-app-template).

| | |
|---|---|
| `.github/workflows/deploy.yml` | checks, builds and deploys an app to Cloud Run, keeping the live version until the new one answers |
| `.github/workflows/rollback.yml` | puts an earlier version back, in seconds |
| `.github/workflows/status.yml` | address, live version, earlier versions and recent logs, in the run summary |
| `infra/bootstrap-gcp.sh` | the Google Cloud setup, done once by an engineer, safe to re-run |
| `docs/supported-pattern.md` | what is supported, and why (ENV-01) |
| `docs/support.md` | who to ask, what access people need, how an engineer grants it |
| `docs/troubleshooting.md` | what each failure means and what fixes it |

## How an app uses it

Each app's `.github/workflows/` holds three short files that call these workflows by the `v1`
tag. Nothing about deploying lives in the app, so an improvement here reaches every app at once.

## Changing it

These workflows deploy every Ops app, so a mistake breaks all of them.

1. Change it on a branch, and point the test app's workflows at that branch. The test app is
   [ops-platform-canary](https://github.com/algo-tech-projects/ops-platform-canary); nobody uses it.
2. Deploy that app twice, break a deploy on purpose, and roll back.
3. Merge, then move the tag: `git tag -f v1 && git push -f origin v1`. Apps pick it up on their
   next run. A change that needs apps to change too gets a new tag (`v2`), not a moved `v1`.

Google Cloud only gives credentials to jobs from this repository's workflows (see the identity
pool condition in `infra/bootstrap-gcp.sh`), so the deploy identity can't be used from anywhere else.
