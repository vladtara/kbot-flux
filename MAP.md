# Карта ресурсів

```mermaid
flowchart TD
  T[OpenTofu / kind] --> K[np-flux-gke]
  G[Terraform / GKE] --> C[np-gke-lab]
  K --> F[Terraform fluxcd/flux]
  C --> F
  F -->|Bootstrap commit| R[kbot-flux / main]
  F --> X[Flux controllers / flux-system]
  X -->|public HTTPS| R
  R --> N[releases-crds / Namespace and RBAC]
  N --> A[releases-apps / GitRepository and HelmRelease]
  P[nProject / develop] --> W[Actions / test and build]
  W --> I[GHCR / linux amd64]
  W -->|Commit tag and image ID| P
  A -->|Watch develop| P
  A --> H[HelmChart / Revision]
  H --> D[kbot Deployment / np-kbot]
  I -->|Image pull| D
```

Кластер kind і GKE — окремі цілі одного Terraform root. Кожна використовує
свій kubeconfig, state та шлях `clusters/<target>`. Провайдер встановлює
контролери і кореневу синхронізацію. Flux Kustomization узгоджує namespace
та застосунок. Helm Controller розгортає kbot через окремий ServiceAccount.

GitHub Actions має права публікувати образи та змінювати Helm values у
`nProject`. Контролери читають обидва публічні Git-репозиторії через HTTPS.
Бот працює без зовнішніх портів і дисків, перевіряє /version через loopback.
Flux використовує мережеві політики. Kubeconfig, плани й state залишаються
у локальних каталогах, які Git ігнорує.
