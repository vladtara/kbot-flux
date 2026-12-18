#!/usr/bin/env bash
set -euo pipefail
bot() { kubectl --request-timeout=15s -n np-kbot "$@"; }
fluxns() { kubectl --request-timeout=15s -n flux-system "$@"; }
git_revision() {
  timeout 30 git ls-remote --exit-code "https://github.com/vladtara/$1.git" "refs/heads/$2" | cut -f1
}
raw_chart() {
  curl --retry 3 --max-time 30 -fsSL "https://raw.githubusercontent.com/vladtara/nProject/$rev/labs/kbot-cicd/helm/$1"
}
rev=$(git_revision nProject develop)
root=$(git_revision kbot-flux main)
values=$(raw_chart values.yaml)
version=$(raw_chart Chart.yaml | awk '/^appVersion:/ {gsub(/"/,"",$2); print $2}')
tag=$(awk '/^  tag:/ {gsub(/"/,"",$2); print $2}' <<<"$values")
id=$(awk '/^  id:/ {gsub(/"/,"",$2); print $2}' <<<"$values")
[[ $tag == "v$version-"* && $id =~ ^sha256:[a-f0-9]{64}$ ]]
image="ghcr.io/vladtara/kbot:$tag-linux-amd64"
echo "Waiting for $root and $rev ($image)"
ready() {
  jq -e --arg key "$1" --arg rev "$2" '
    .status[$key] == $rev and .status.observedGeneration == .metadata.generation and
    any(.status.conditions[]?; .type=="Ready" and .status=="True")
  ' >/dev/null
}
converged() {
  local k
  fluxns get gitrepository flux-system -o json | jq -e --arg rev "main@sha1:$root" '
    .spec.url == "https://github.com/vladtara/kbot-flux.git" and
    .status.artifact.revision == $rev and any(.status.conditions[]?; .type=="Ready" and .status=="True")
  ' >/dev/null || return 1
  for k in flux-system releases-crds releases-apps; do
    fluxns get kustomization "$k" -o json | ready lastAppliedRevision "main@sha1:$root" || return 1
  done
  bot get gitrepository kbot -o json | jq -e --arg rev "develop@sha1:$rev" '
    .spec.url == "https://github.com/vladtara/nProject.git" and
    .status.artifact.revision == $rev and any(.status.conditions[]?; .type=="Ready" and .status=="True")
  ' >/dev/null || return 1
  bot get helmchart np-kbot-kbot -o json |
    ready observedSourceArtifactRevision "develop@sha1:$rev" || return 1
  bot get helmrelease kbot -o json | jq -e --arg version "$version" --arg sha "${rev:0:12}" '
    .status.observedGeneration == .metadata.generation and
    .status.history[0].appVersion == $version and
    (.status.history[0].chartVersion | endswith($sha)) and
    any(.status.conditions[]?; .type=="Ready" and .status=="True")
  ' >/dev/null || return 1
  [[ $(bot get deploy kbot -o jsonpath='{.spec.template.spec.containers[0].image}') == "$image" ]]
}
deadline=$((SECONDS+420))
until converged 2>.state/wait.log; do
  if (( SECONDS >= deadline )); then
    cat .state/wait.log >&2
    flux get all -A
    exit 1
  fi
  sleep 5
done
kubectl -n np-kbot rollout status deployment/kbot --timeout=2m
actual=$(docker exec np-flux-gke-control-plane crictl inspecti "$image" | jq -er .status.id)
[[ $actual == "$id" ]]
echo "Verified $image ($actual)"
fluxns get secret flux-system -o json | jq -e '(.data // {} | length) == 0' >/dev/null
bot get pods -l app.kubernetes.io/instance=kbot -o custom-columns=NAME:.metadata.name,UID:.metadata.uid
bot exec deployment/kbot -- /kbot demo --once | grep -Fx "Demo reply verified: kbot $version"
if bot exec deployment/kbot -- /kbot demo --once unexpected >.state/negative.log 2>&1; then exit 1; fi
grep -Ei 'unknown command|accepts 0 arg' .state/negative.log
kubectl auth can-i --as=system:serviceaccount:np-kbot:kbot-installer create deployments -n np-kbot | grep -Fx yes
[[ $(kubectl auth can-i --as=system:serviceaccount:np-kbot:kbot-installer create deployments -n kube-system) == no ]]
