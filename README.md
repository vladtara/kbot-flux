# GitOps для kbot на kind та GKE

[Результати перевірки](EVIDENCE.md) · [Карта ресурсів](MAP.md) · [kbot](https://github.com/vladtara/nProject/tree/develop/kbot)
· [Інфраструктура GKE](https://github.com/vladtara/gke-infrastructure)
· [Helm chart](https://github.com/vladtara/nProject/tree/develop/labs/kbot-cicd/helm)

Цей репозиторій задає бажаний стан kbot. [GitRepository та HelmRelease](releases/apps/kbot.yaml)
доставляють перевірений образ у Kubernetes. [Terraform](https://github.com/vladtara/gke-infrastructure/tree/main/flux)
встановлює Flux після створення кластера.

## Bootstrap

Terraform використовує
`fluxcd/flux` і `flux_bootstrap_git`. Для кожного середовища провайдер
генерує `clusters/<target>/flux-system/`. Коренева Kustomization завантажує
два етапи з `releases/`. Джерело уроку 7.4 — `week7/4.txt`, рядки 107–110
та 122–131.

## Як оновлюється бот

1. Push коду у `nProject/develop` запускає [GitHub Actions](https://github.com/vladtara/nProject/actions/workflows/kbot-cicd.yml).
2. CI тестує бота, публікує образ для Linux amd64 у GHCR, перевіряє його та
   фіксує appVersion, тег і контрольну суму в Helm chart.
3. GitRepository `kbot` відстежує `develop`. Завдяки
   [reconcileStrategy: Revision](https://fluxcd.io/flux/components/source/helmcharts/#reconcile-strategy)
   Flux перевіряє кожен коміт. Перший коміт змінює код. Другий оновлює
   Helm values, тож Pod отримує новий образ після публікації в GHCR.
4. HelmRelease оновлює Deployment у `np-kbot`. Цей кластер використовує
   лише Flux. Окремий тест Argo CD попередньої роботи має власний кластер.

## Локальний запуск

Потрібні Linux amd64, Docker, Rune, Git, gh, kubectl, jq, curl, tar, unzip
і Flux CLI. Залиште 2 CPU, 3 ГіБ пам’яті та 5 ГіБ диска. Для bootstrap
потрібен доступ на запис до цього репозиторію. Переглянути маніфести
та виконати `rune check` можна без прав на запис.

```bash
git clone https://github.com/vladtara/kbot-flux.git
cd kbot-flux
rune analyze
rune check
rune plan
rune run
rune status
rune verify
```

Локальний план передбачає один kind-кластер. Для доступу виконайте
`export KUBECONFIG="$PWD/.state/kubeconfig"`. Перевірка очікує Ready
для обох етапів, GitRepository та HelmRelease, звіряє Git SHA, образ і
відповідь `/version` через тестовий Telegram API. Webhook та реальний
Telegram token не потрібні.

## Діагностика й очищення

Перевірте `rune status` і `kubectl -n np-kbot describe helmrelease kbot`.
Для відкату застосунку поверніть зміни вихідного коду через git revert у
develop. CI випустить новий образ. Для ручної повторної синхронізації
після зміни маніфестів виконайте `rune sync`, потім `rune verify`.
`rune destroy` очищає тільки тестовий kind, залишаючи Git-історію.

## Повторення тесту через GitHub

Rune завантажує [конфігурацію з фіксованого коміту](https://github.com/vladtara/gke-infrastructure/commit/2df17bf8fd1696fa46d96abb63b7ec062f2e7037)
у `.state/infra`. Провайдер бере токен з `gh auth token` для запису bootstrap
у `vladtara/kbot-flux`. Обидва GitRepository читаються через публічний HTTPS.

1. Запустіть `rune run` у GitOps-репозиторії, перевірте стартову версію.
   Після bootstrap виконайте `git pull --ff-only` для отримання згенерованих
   файлів Flux. Збережіть вихід `rune verify` для порівняння.
2. У коді kbot змініть `const version` у `kbot/cmd/root.go`, виконайте
   `rune check`, закомітьте зміни й опублікуйте їх у `develop`.
3. Дочекайтеся завершення job `promote` у Kbot CI/CD. Після її коміту
   запустіть `rune verify` у GitOps-репозиторії. Перевірка чекає новий SHA
   до семи хвилин. Порівняйте Git revision, image ID та відповідь бота.
4. Для GKE після локального тесту виконайте [інструкцію для GKE](https://github.com/vladtara/gke-infrastructure#flux-для-kbot).
   Після тестування видаліть інсталяцію Flux і кластер, щоб зупинити витрати на GKE.
