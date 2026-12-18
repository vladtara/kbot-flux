#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
umask 077
mkdir -p .state
export KUBECONFIG="$PWD/.state/kubeconfig" PATH="$PWD/.tools:$PATH"
tf() { tofu -chdir=bootstrap "$@"; }
check_context() {
  [[ $(kubectl config current-context) == kind-np-flux-gke ]] ||
    { echo "Wrong kind context" >&2; exit 1; }
}
case "$1" in
  offline)
    for script in scripts/*.sh; do bash -n "$script"; done
    for path in releases/{apps,crds} clusters/{kind,gke}; do
      if [[ $path == clusters/* && ! -d $path/flux-system ]]; then
        tmp=$(mktemp -d)
        cp "$path/stages.yaml" "$tmp/"
        printf "resources:\n  - stages.yaml\n" >"$tmp/kustomization.yaml"
        kubectl kustomize "$tmp" >/dev/null
        unlink "$tmp/kustomization.yaml"; unlink "$tmp/stages.yaml"; rmdir "$tmp"
      else
        kubectl kustomize "$path" >/dev/null
      fi
    done
    ;;
  check)
    bash scripts/tofu.sh
    tf fmt -check
    tf init -input=false -lockfile=readonly
    tf validate
    ;;
  plan)
    tf plan -input=false -out=../.state/kind.tfplan
    tf show -json ../.state/kind.tfplan | jq -e '
      [.resource_changes[] | select(.type == "kind_cluster")] as $r |
      ($r | length) == 1 and all(.resource_changes[];
        .address == "kind_cluster.lab" and .change.after.name == "np-flux-gke" and
        (.change.actions == ["create"] or .change.actions == ["no-op"]))
    ' >/dev/null
    ;;
  cluster)
    tf apply -input=false ../.state/kind.tfplan
    check_context
    kubectl wait --for=condition=Ready nodes --all --timeout=120s
    ;;
  bootstrap)
    check_context
    if [[ -f .state/local/mirror.cid ]]; then
      mirror=$(<.state/local/mirror.cid)
      [[ $mirror =~ ^[0-9a-f]{64}$ && $(docker inspect --format '{{.Name}}' "$mirror") == /np-flux-gke-mirror ]]
      docker start "$mirror" >/dev/null
      echo "Using the existing local Git mirror and its Terraform bootstrap"
      kubectl -n flux-system get gitrepository flux-system
      exit 0
    fi
    if [[ ! -d .state/infra/.git ]]; then
      git clone https://github.com/vladtara/gke-infrastructure.git .state/infra
      git -C .state/infra checkout --detach 2df17bf8fd1696fa46d96abb63b7ec062f2e7037
    fi
    cd .state/infra
    [[ $(git rev-parse HEAD) == 2df17bf8fd1696fa46d96abb63b7ec062f2e7037 && -z $(git status --porcelain) ]] ||
      { echo "Check the pinned infrastructure checkout" >&2; exit 1; }
    export FLUX_TARGET=kind KIND_KUBECONFIG="$KUBECONFIG"
    rune flux-plan
    rune flux-apply
    ;;
  verify) check_context; bash scripts/test.sh ;;
  status)
    check_context
    flux get all -A
    kubectl -n np-kbot get deploy,pod
    ;;
  sync)
    check_context
    flux reconcile kustomization flux-system --with-source
    flux reconcile helmrelease kbot -n np-kbot --with-source
    ;;
  destroy)
    bash scripts/tofu.sh
    tf init -input=false -lockfile=readonly
    [[ $(tf output -raw context) == kind-np-flux-gke ]]
    tf destroy -auto-approve -input=false
    if [[ -f .state/local/mirror.cid ]]; then
      mirror=$(<.state/local/mirror.cid)
      if [[ $mirror =~ ^[0-9a-f]{64}$ && $(docker inspect --format '{{.Name}}' "$mirror") == /np-flux-gke-mirror ]]; then
        docker rm -f "$mirror"
      fi
      mv .state/local ".state/retired-$(date +%s)"
    fi
    if [[ -d .state/infra/.state/flux/kind ]]; then
      mv .state/infra/.state/flux/kind ".state/flux-retired-$(date +%s)"
    fi
    ;;
  *) exit 2 ;;
esac
