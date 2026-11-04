# Support for Ops apps

**Support owner: Desmond (engineering).** Send him the link to the failed GitHub run, or the
output of `scripts/doctor.sh`. Both show exactly where things stopped.

## Who needs what

| Person | Access | How an engineer grants it |
|---|---|---|
| Ops colleague who builds apps | Member of the `algo-tech-projects` GitHub organisation | GitHub → algo-tech-projects → People → Invite member. They accept the email, then run `scripts/doctor.sh --local` |
| | Read access to `ops-app-template` and `ops-app-platform` | The repositories' Settings → Collaborators, role **Read** (not needed if the organisation's base permission is Read) |
| | A Rosetta login | Rosetta → Users, as for anyone else |
| | Claude Code, git, the GitHub CLI and uv on their computer | `scripts/doctor.sh --local` names anything missing, with the install line |
| Someone who works on an app they didn't create | Write access to that app's repository | The app repository's Settings → Collaborators, role **Write** |
| Someone who only uses an app | A Rosetta login | Nothing else |

Nobody needs a Google Cloud account to build, deploy, roll back or read the logs of an Ops app.

## Things only an engineer can do

**The one-time Google Cloud setup**, or repairing it: run `infra/bootstrap-gcp.sh` (it explains
itself and is safe to re-run).

**Store a secret for an app.** The app names it in `deploy/secrets.env` as `NAME=ops-<app>-<what>`.
Then, with Owner on `rosetta-ims-prod`:

    printf '%s' "$VALUE" | gcloud secrets create ops-<app>-<what> --project rosetta-ims-prod --data-file=-
    gcloud secrets add-iam-policy-binding ops-<app>-<what> --project rosetta-ims-prod \
      --member serviceAccount:ops-apps-runtime@rosetta-ims-prod.iam.gserviceaccount.com \
      --role roles/secretmanager.secretAccessor

Pass the value on standard input as above, never as a command-line argument. Then push the app
again, or re-run its last Deploy. Every Ops app runs as `ops-apps-runtime`, so any Ops app can read
a secret granted this way. Give an app its own runtime account first if a secret must be kept from
the others.

**Delete an app.** Delete its Cloud Run service
(`gcloud run services delete ops-<name> --region asia-east2 --project rosetta-ims-prod`), then
archive its repository on GitHub.

## What the deploy identity can do

`ops-apps-deployer` can create and change Cloud Run services and read their logs in
`rosetta-ims-prod`, push to the `ops-apps` image store, and start apps as `ops-apps-runtime`. It
can't reach the Rosetta virtual machine, its disks or its network. Only jobs from
`ops-app-platform`'s workflows can use it.
