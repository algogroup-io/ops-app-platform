#!/usr/bin/env bash
# One-time Google Cloud setup for Ops apps. Safe to run again: each step checks before it creates.
#
#   CLOUDSDK_CORE_ACCOUNT=bizops@algogroup.io infra/bootstrap-gcp.sh
#
# Needs Owner (or IAM, Cloud Run and Artifact Registry admin) on rosetta-ims-prod. It creates,
# all in rosetta-ims-prod / asia-east2, and touches nothing of Rosetta's (VM, network, firewall):
#   - the APIs Ops apps use
#   - image store ops-apps (Artifact Registry), keeping the 10 newest images of each app
#   - ops-apps-deployer, the account GitHub Actions deploys as
#   - ops-apps-runtime, the account every Ops app runs as (no access to anything by default)
#   - identity pool github-actions + provider github: GitHub proves who it is with a short-lived
#     token, so no key is stored anywhere. Only jobs in ops-app-platform's own workflows, run
#     for a repository in algogroup-io (Ops) or algo-tech-projects (Tech), are accepted.
set -euo pipefail

PROJECT=rosetta-ims-prod
REGION=asia-east2
GITHUB_ORG=algogroup-io
GITHUB_ORG_ID=341840301  # gh api orgs/algogroup-io --jq .id
PLATFORM_REPO="$GITHUB_ORG/ops-app-platform"
# Tech builds its own systems in algo-tech-projects; Google trusts its deploys too.
TECH_ORG=algo-tech-projects
TECH_ORG_ID=326896398    # gh api orgs/algo-tech-projects --jq .id
REPOSITORY=ops-apps
POOL=github-actions
PROVIDER=github
DEPLOYER=ops-apps-deployer
RUNTIME=ops-apps-runtime

g() { gcloud --project "$PROJECT" --quiet "$@"; }
step() { printf '\n→ %s\n' "$1"; }

echo "Account: ${CLOUDSDK_CORE_ACCOUNT:-$(gcloud config get-value account 2>/dev/null)}   Project: $PROJECT"
number="$(g projects describe "$PROJECT" --format='value(projectNumber)')"
deployer="$DEPLOYER@$PROJECT.iam.gserviceaccount.com"
runtime="$RUNTIME@$PROJECT.iam.gserviceaccount.com"

step "APIs"
# IAM, Resource Manager, IAM Credentials and Security Token Service are what Workload Identity
# Federation needs; a project that has never used IAM has them all switched off.
g services enable iam.googleapis.com cloudresourcemanager.googleapis.com iamcredentials.googleapis.com \
  sts.googleapis.com run.googleapis.com artifactregistry.googleapis.com secretmanager.googleapis.com \
  logging.googleapis.com

step "Image store: $REPOSITORY"
if ! g artifacts repositories describe "$REPOSITORY" --location "$REGION" >/dev/null 2>&1; then
  g artifacts repositories create "$REPOSITORY" --repository-format docker --location "$REGION" \
    --description "Images of Ops apps, pushed by ops-app-platform's deploy workflow"
fi
policy="$(mktemp)"
cat >"$policy" <<'JSON'
[
  {"name": "keep-newest-10", "action": {"type": "Keep"}, "mostRecentVersions": {"keepCount": 10}},
  {"name": "delete-after-30-days", "action": {"type": "Delete"}, "condition": {"tagState": "any", "olderThan": "2592000s"}}
]
JSON
g artifacts repositories set-cleanup-policies "$REPOSITORY" --location "$REGION" --policy "$policy" >/dev/null
rm -f "$policy"
# Without --dry-run the policies delete for real; say so if the store is still only rehearsing them.
if [ "$(g artifacts repositories describe "$REPOSITORY" --location "$REGION" --format='value(cleanupPolicyDryRun)')" = "True" ]; then
  echo "  ! cleanup policies are in dry-run mode, so old images are not being deleted" >&2
fi

step "Accounts"
g iam service-accounts describe "$deployer" >/dev/null 2>&1 \
  || g iam service-accounts create "$DEPLOYER" --display-name "Deploys Ops apps (GitHub Actions, ops-app-platform)"
g iam service-accounts describe "$runtime" >/dev/null 2>&1 \
  || g iam service-accounts create "$RUNTIME" --display-name "Runs Ops apps on Cloud Run"

step "What the deployer may do"
# Create and update Cloud Run services, including switching off Cloud Run's own sign-in check:
# an Ops app's gate is the Rosetta sign-in inside the app.
g projects add-iam-policy-binding "$PROJECT" --member "serviceAccount:$deployer" \
  --role roles/run.admin --condition None >/dev/null
# Read app logs, for the Status and logs workflow.
g projects add-iam-policy-binding "$PROJECT" --member "serviceAccount:$deployer" \
  --role roles/logging.viewer --condition None >/dev/null
# Push images, to the Ops image store only.
g artifacts repositories add-iam-policy-binding "$REPOSITORY" --location "$REGION" \
  --member "serviceAccount:$deployer" --role roles/artifactregistry.writer >/dev/null
# Start apps as the runtime account, and as no other account.
g iam service-accounts add-iam-policy-binding "$runtime" --member "serviceAccount:$deployer" \
  --role roles/iam.serviceAccountUser >/dev/null

step "GitHub's identity pool"
condition="assertion.repository_owner_id in ['$GITHUB_ORG_ID', '$TECH_ORG_ID'] && (assertion.job_workflow_ref.startsWith('$PLATFORM_REPO/.github/workflows/') || assertion.job_workflow_ref.startsWith('$TECH_ORG/ops-app-platform/.github/workflows/'))"
mapping="google.subject=assertion.sub,attribute.repository=assertion.repository,attribute.repository_owner_id=assertion.repository_owner_id,attribute.job_workflow_ref=assertion.job_workflow_ref,attribute.ref=assertion.ref"
g iam workload-identity-pools describe "$POOL" --location global >/dev/null 2>&1 \
  || g iam workload-identity-pools create "$POOL" --location global --display-name "GitHub Actions"
if g iam workload-identity-pools providers describe "$PROVIDER" --location global --workload-identity-pool "$POOL" >/dev/null 2>&1; then
  g iam workload-identity-pools providers update-oidc "$PROVIDER" --location global --workload-identity-pool "$POOL" \
    --attribute-mapping "$mapping" --attribute-condition "$condition" >/dev/null
else
  g iam workload-identity-pools providers create-oidc "$PROVIDER" --location global --workload-identity-pool "$POOL" \
    --display-name "GitHub (ops-app-platform)" --issuer-uri "https://token.actions.githubusercontent.com" \
    --attribute-mapping "$mapping" --attribute-condition "$condition"
fi
for org_id in "$GITHUB_ORG_ID" "$TECH_ORG_ID"; do
  g iam service-accounts add-iam-policy-binding "$deployer" --role roles/iam.workloadIdentityUser \
    --member "principalSet://iam.googleapis.com/projects/$number/locations/global/workloadIdentityPools/$POOL/attribute.repository_owner_id/$org_id" >/dev/null
done

step "Done. The workflows in .github/workflows/ expect exactly these values:"
echo "  WORKLOAD_IDENTITY_PROVIDER: projects/$number/locations/global/workloadIdentityPools/$POOL/providers/$PROVIDER"
echo "  DEPLOYER: $deployer"
echo "  RUNTIME:  $runtime"
echo "  REGISTRY: $REGION-docker.pkg.dev/$PROJECT/$REPOSITORY"
