# Перевірка GitOps на kind

18 грудня 2026 року на чистому кластері `np-flux-gke` Flux автоматично оновив
kbot із 0.1.0 до 0.1.1. Тестовий вузол почав роботу з порожнім кешем kbot.
Обидва образи kubelet завантажив безпосередньо з GHCR.

## Від коду до Pod

| UTC | Подія | Результат |
| --- | --- | --- |
| 22:00:03 | Початковий [chart](https://github.com/vladtara/nProject/tree/5b62c7aee09c22105a3638c884ab5b631e10c568/labs/kbot-cicd/helm) | Helm revision 1, kbot 0.1.0 |
| 22:00:33 | Flux побачив [зміну коду](https://github.com/vladtara/nProject/commit/e4a1b9ca6666301ac94f421ce63b42d3b0fc4605) | Helm revision 2, образ ще 0.1.0 |
| 22:01:35 | [GitHub Actions](https://github.com/vladtara/nProject/actions/runs/50397259468) опублікував образ і зробив [коміт chart](https://github.com/vladtara/nProject/commit/92d351f4aa52ddcd84fc3423807109995e8352f6) | Оновлено appVersion, tag та image ID |
| 22:02:06 | Helm Controller розпочав автоматичне оновлення | Helm revision 3, chart `0.1.0+92d351f4aa52` |
| 22:02:10 | Kubernetes завантажив образ з GHCR | Новий Pod пройшов readiness і тест `/version` |

`reconcileStrategy: Revision` дозволяє спостерігати обидва коміти у
`develop`. Лише друга зміна оновила образ. Ручного reconcile, імпорту
образу чи застосування Deployment під час цього тесту не було.

## Звірка результату

- [Terraform CI](https://github.com/vladtara/gke-infrastructure/actions/runs/50396873800)
  перевірив план GKE та конфігурацію Flux. OpenTofu створив вузол kind
  з Kubernetes v1.37.0. Terraform 1.17.3 через `fluxcd/flux` 1.10.2
  установив Flux v2.10.2 і записав [конфігурацію синхронізації](clusters/kind/flux-system/gotk-sync.yaml).
  Повторний план Flux показав `No changes`.
- Обидва GitRepository, три Kustomization, HelmChart і HelmRelease отримали
  `Ready=True`. Secret `flux-system` порожній.
- Image ID у containerd збігся з [values.yaml](https://github.com/vladtara/nProject/blob/92d351f4aa52ddcd84fc3423807109995e8352f6/labs/kbot-cicd/helm/values.yaml).
  Digest маніфесту, отриманого анонімно з GHCR, збігся з imageID нового Pod.

```text
ghcr.io/vladtara/kbot:v0.1.1-e4a1b9c-linux-amd64
ghcr.io/vladtara/kbot@sha256:5aeb7c8dfaacd1839530159de97cc088740fa6677a05ba0994a961b5d0e05bf0
kbot-7466885656-2ws8f   Demo reply verified: kbot 0.1.0
kbot-d4c6d54c7-nrw6v    Demo reply verified: kbot 0.1.1
```

`rune verify` також перевірив відхилення зайвого аргументу та права
`kbot-installer`. ServiceAccount може створювати Deployment у `np-kbot`,
а у `kube-system` доступ заборонений.

## Межі тесту

Перевірка бота використовує loopback Telegram API без зовнішнього токена.
GKE пройшов Terraform preview без створення платних ресурсів. Окремий job
`deploy` тестує попередню лабораторну з Argo CD на GitHub runner.
У кластері цієї роботи застосунком керує Flux.

```bash
export KUBECONFIG="$PWD/.state/kubeconfig"
rune status
rune verify
kubectl -n np-kbot get helmrelease kbot -o json |
  jq '.status.history[] | {version, appVersion, chartVersion, status, lastDeployed}'
```
