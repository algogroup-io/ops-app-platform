# When something goes wrong with an Ops app

First, two things that are always true:

- **A failed deploy never changes the live app.** The version that was live keeps serving.
- **Every failure is in the app's GitHub Actions tab**, on the step with the red cross, with a
  note in plain English. Open the run and read that step to the end.

On your own computer, `scripts/doctor.sh` checks everything a deploy needs and prints the fix
for each problem.

## The deploy failed

| Step with the red cross | What it means | What to do |
|---|---|---|
| Work out the app's name | The repository name can't be a web address | Make apps with `scripts/new-app.sh`, which names them correctly |
| Install the app's libraries | `pyproject.toml` and `uv.lock` disagree | Run `uv lock`, commit `uv.lock`, push |
| Run the app's checks | A test or code check failed | Run `scripts/check.sh` on your computer: it fails the same way. Fix it there and push |
| Read the app's settings | A line in `deploy/app.env` or `deploy/secrets.env` breaks a rule | The note names the file, the line and the rule |
| Build the image | A library won't install, or the Dockerfile changed | Undo any Dockerfile change. Check the library's name and version in `pyproject.toml` |
| Start the image and check it answers | The app crashes when it starts | The app's own output is printed below the note. The last lines usually name the error |
| Confirm the Google Cloud project and access | A platform problem, not the app | Send the run's link to support |
| Check the new version answers with this commit | The new version started on Cloud Run but isn't healthy | Run **Status and logs** and read the warnings and errors. The live app is unchanged |
| Check the live address | The switch was made but the address didn't answer | The deploy already put the previous version back. Run **Status and logs** |

## The app is live but wrong

Run **Roll back** (Actions → Roll back → Run workflow). The previous version is live again within
seconds, and nothing is rebuilt. Fix the problem, then push: the next deploy replaces the rolled-back version.

## The app shows an error page

| Page says | Means |
|---|---|
| "Rosetta didn't accept that username and password" | The Rosetta login is wrong or disabled. Try it in Rosetta itself |
| "Rosetta isn't answering" | Rosetta is down or slow. Nothing to fix in the app |
| "Rosetta has no product with SKU …" | Exactly that: check the SKU in Rosetta |
| Google's "Error 404 (Not Found)!!1", with a robot | The address ends in `z`. Cloud Run answers some of those itself, so they never reach the app. Rename the page; the template's tests catch this |

## Where to look

| To find | Go to |
|---|---|
| The app's address | The last Deploy run's summary, or Status and logs |
| Which version is live | The footer of every page, or Status and logs |
| What the app printed | Status and logs, last 24 hours by default |
| Earlier versions to go back to | Status and logs → Versions |

Still stuck: send the run's link to support (see `docs/support.md`).
