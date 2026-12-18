# Перевірка на kind, 18 грудня 2026 року

Кластер `np-flux-gke` працює на Kubernetes v1.37.0. OpenTofu створив один
вузол. Повторний план показав `No changes`. Terraform 1.17.3 установив
Flux v2.10.2 через `fluxcd/flux` 1.10.2. У Secret `flux-system` немає
даних. Контролери читають Git без GitHub token.

## Перевірка переходу

| UTC | Helm revision | appVersion | Chart | Pod |
| --- | --- | --- | --- | --- |
| 21:46:23 | 1 | 0.1.0 | 0.1.0+5b62c7aee09c | kbot-7466885656-hmnd8 |
| 21:47:51 | 2 | 0.1.1 | 0.1.0+c5b5d6e46fa5 | kbot-d4c6d54c7-rgc27 |

1. Flux завантажив початковий chart з GitHub `nProject/develop` і образ
   `v0.1.0-8bfdeee-linux-amd64` з GHCR. Перевірка бота повернула `kbot 0.1.0`.
2. Після переходу на локальне Git-дзеркало звірено ту саму ревізію
   `5b62c7a` і той самий Pod. У дзеркало надійшов коміт коду `e4a1b9c`.
   Задачі `rune build` та `rune promote` виконано локально. Образ
   `v0.1.1-e4a1b9c-linux-amd64` імпортовано в containerd вузла.
3. `rune promote` пройшов Helm lint і package та записав appVersion, tag
   й image ID у коміт `c5b5d6e`. Flux виявив коміт і оновив Deployment.
   Ручного reconcile або застосування Deployment не було.
4. `rune verify` підтвердив Ready для обох GitRepository, трьох
   Kustomization, HelmChart і HelmRelease. Image ID у containerd збігся
   з values. Команда `/kbot demo --once` повернула
   `Demo reply verified: kbot 0.1.1`. Зайвий аргумент відхилено.
   ServiceAccount може створювати Deployment у np-kbot. Спроба перевірки
   цього права в kube-system повернула `no`.

## Межі перевірки

Нову збірку перевірено з локальним Git і тестовим Telegram API. Запуск
GitHub Actions, публікацію нового образу у GHCR і розгортання на GKE
потрібно перевірити окремо. Для GKE виконано ізольований Terraform plan
та перевірки конфігурації без створення ресурсів Google Cloud.

Для огляду історії на стенді виконайте з кореня GitOps-репозиторію

```bash
export KUBECONFIG="$PWD/.state/kubeconfig"
rune status
rune verify
kubectl -n np-kbot get helmrelease kbot -o json |
  jq '.status.history[] | {version, appVersion, chartVersion, status, lastDeployed}'
```
