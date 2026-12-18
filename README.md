# GitOps для kbot на kind та GKE

[Результати перевірки](EVIDENCE.md) · [Карта ресурсів](MAP.md) · [kbot](https://github.com/vladtara/nProject/tree/develop/kbot)
· [Інфраструктура GKE](https://github.com/vladtara/gke-infrastructure)
· [Helm chart](https://github.com/vladtara/nProject/tree/develop/labs/kbot-cicd/helm)

Цей репозиторій задає бажаний стан кластера. Terraform використовує
`fluxcd/flux` і `flux_bootstrap_git`. Для кожного середовища провайдер
генерує `clusters/<target>/flux-system/`. Коренева Kustomization завантажує
два етапи з `releases/`. Джерело уроку 7.4 — `week7/4.txt`, рядки 107–110
та 122–131.

## Як оновлюється бот

1. Push коду у `nProject/develop` запускає [GitHub Actions](https://github.com/vladtara/nProject/actions/workflows/kbot-cicd.yml).
2. CI тестує бот, публікує Linux amd64 образ у GHCR, перевіряє його та
   фіксує appVersion, тег і контрольну суму в Helm chart.
3. GitRepository `kbot` відстежує `develop`. Завдяки
   [reconcileStrategy: Revision](https://fluxcd.io/flux/components/source/helmcharts/#reconcile-strategy)
   зміна values запускає нове узгодження навіть при незмінній версії чарту.
4. HelmRelease оновлює Deployment у `np-kbot`. Цей кластер використовує
   лише Flux. Окремий тест Argo CD попередньої роботи має власний кластер.

## Локальний запуск

Потрібні Linux amd64, Docker, Rune, Git, gh, kubectl, jq, curl, tar, unzip
і Flux CLI. Залиште 2 CPU, 3 ГіБ пам’яті та 5 ГіБ диска. Для bootstrap
потрібен доступ на запис до цього репозиторію. Переглянути маніфести
та виконати `rune check` можна без прав на запис.

```bash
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

Для нового стенда потрібні опубліковані `vladtara/kbot-flux` у гілці
`main` і коміт `2df17bf` у `vladtara/gke-infrastructure`. Тестовий стенд
із локальним дзеркалом повторно використовує свій bootstrap до `rune destroy`.
Для чистого запуску з GitHub спочатку завершіть цей локальний тест.

1. Запустіть `rune run` у GitOps-репозиторії, перевірте стартову версію.
   Після bootstrap виконайте `git pull --ff-only` для отримання згенерованих
   файлів Flux. Збережіть вихід `rune verify` для порівняння.
2. У коді kbot змініть `const version` у `kbot/cmd/root.go`, виконайте
   `rune check`, закомітьте зміни й опублікуйте їх у `develop`.
3. Дочекайтеся завершення job `promote` у Kbot CI/CD. Після її коміту
   запустіть `rune verify` у GitOps-репозиторії. Перевірка чекає новий SHA
   до семи хвилин. Порівняйте Git revision, image ID та відповідь бота.
4. Для GKE виконайте кроки з розділу «Flux для kbot» в README
   інфраструктурного репозиторію після перевірки локальної інсталяції.
