# The supported pattern for Ops apps (ENV-01)

Decided 4 Nov 2026. One way to build and run an Ops app, so every app is set up, deployed and
looked after the same way.

## The choices

| | |
|---|---|
| Runs on | **Cloud Run**, Google Cloud project `rosetta-ims-prod` (982891568519), region `asia-east2` (Hong Kong) |
| Each app is | its own Cloud Run service, named after its repository (`ops-<name>`) |
| Starts from | [`algo-tech-projects/ops-app-template`](https://github.com/algo-tech-projects/ops-app-template), a GitHub template |
| Language | Python 3.12, FastAPI, pages made on the server (no separate front end to build) |
| Sign-in | the person's **Rosetta login**. Rosetta checks the password; the app keeps only Rosetta's token, in a secure cookie |
| Data | **Rosetta's API, read-only, as the signed-in person**, so Rosetta's own permissions apply |
| Deploys when | a push to `main`. Pull requests run the same checks without deploying |
| Deploys through | GitHub Actions, using the shared workflows in `algo-tech-projects/ops-app-platform` (tag `v1`) |
| Google Cloud access | GitHub proves who it is with a short-lived token (Workload Identity Federation). **No keys are stored** in GitHub or in any repository |
| Settings | `deploy/app.env` in the app (in Git, so never secrets) |
| Secrets | `deploy/secrets.env` names a secret in Google Secret Manager; the value never enters Git |
| Status, logs, rollback | the app's GitHub **Actions** tab: Deploy, Status and logs, Roll back |
| App owner | the Ops colleague who creates it, with engineering support from Desmond |

## Why this shape

- **Off the shared machine.** Rosetta and the Algo dashboard share one virtual machine, and its
  web-server configuration has drifted before. Ops apps never touch it: a broken Ops app can't
  take Rosetta down.
- **The card asks for revisions, rollback and logs.** Cloud Run keeps every deployed version, so
  rollback is a traffic switch that takes seconds, and every version is tied to its commit.
- **Nobody needs new accounts.** Most Ops colleagues have no company Google account, but all have
  a Rosetta login, which is the only sign-in an app needs. GitHub is the only other access.
- **A failed deploy can't break the live app.** The new version starts beside the old one and must
  answer with its own commit before any visitor is moved to it.
- **Rosetta stays in charge of data.** Apps read as the signed-in person, so when Rosetta tightens
  who may read what, every Ops app follows without changing.

## What it deliberately leaves out

- Writing to Rosetta. Ops apps are read-only.
- Other languages or front-end frameworks. One template, one way.
- Databases of their own. A need for one gets sized separately.
- A custom domain. Apps live at their `*.run.app` address until Algo has a domain to use.

## The card's three D1 risks, settled

| Risk on the card | What we found |
|---|---|
| The access token can't push workflow files | Only GitHub's web API is affected. Pushes over SSH work, and an app gets its workflow files from the template, so nobody pushes them by hand |
| Pull requests from forks get no checks | Doesn't apply. Each Ops app is its own repository that its owner pushes to directly, so checks run on every push |
| Write access to sheets | Not needed: apps read Rosetta, not sheets. An app that needs a sheet is a separate scope item |

## Checked against Google Cloud's rules (4 Nov 2026)

Algo's Google Cloud organisation only lets its own accounts be given access to anything. That rules
out the usual way of making a Cloud Run app public, which is granting access to everyone. Google's
documented answer for this case is to switch off Cloud Run's own sign-in check, and that is what
the deploy does: the app's Rosetta sign-in is the only gate. The rule that would force Cloud Run's
check back on is not in force. The same organisation rule still allows the deploy account and
GitHub's sign-in, because both belong to a project inside the organisation.

## Prerequisites per person

| Who | Needs |
|---|---|
| Ops colleague building an app | a GitHub account in `algo-tech-projects`, a Rosetta login, Claude Code, and git, `gh` and `uv` (the doctor checks these) |
| Anyone using an app | a Rosetta login |
| Engineer supporting it | Owner on `rosetta-ims-prod` for the one-time setup and for storing secrets |
