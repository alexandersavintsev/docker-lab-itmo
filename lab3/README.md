# ЛР 3. Kubernetes

Запустили Nextcloud и PostgreSQL в Minikube. Для веб-интерфейса создали Service типа `NodePort`. База доступна только внутри кластера по адресу `postgres:5432` через `ClusterIP`.

## Что изменили в манифестах

- PostgreSQL берёт имя базы из [postgres-config](postgres/configmap.yaml), логин и пароль — из [postgres-auth](postgres/secret.example.yaml).
- В [Deployment Nextcloud](nextcloud/deployment.yaml) через `envFrom` подключены только [nextcloud-config](nextcloud/configmap.yaml) и [nextcloud-admin](nextcloud/secret.example.yaml). В ConfigMap продублировали имя базы, в Secret — логин и пароль PostgreSQL. Пароль администратора Nextcloud хранится в том же Secret.
- Добавили три проверки для Nextcloud.

| Проба | Что проверяет | Что происходит при сбое |
| --- | --- | --- |
| `startupProbe` | Открылся ли порт 80 | Даёт приложению до 5 минут на установку. Затем kubelet перезапускает контейнер. |
| `livenessProbe` | Принимает ли Apache TCP-соединения на порту 80 | После трёх ошибок подряд kubelet перезапускает контейнер. |
| `readinessProbe` | По JSON из `/status.php` проверяет, что Nextcloud установлен, обслуживание выключено и обновление БД не требуется | Service перестаёт направлять новые запросы на этот под до восстановления готовности. |

## Запуск

На macOS с запущенным Docker Desktop и установленными Minikube и kubectl выполняем из корня репозитория

```sh
cd lab3
minikube start --driver=docker
kubectl --context=minikube create namespace lab3
labctl() { kubectl --context=minikube -n lab3 "$@"; }
```

Генерируем пароли при первом запуске. Копируем логин и пароль базы в Secret Nextcloud, сохраняя существующий пароль администратора. Файлы `secret.local.yaml` исключены из Git.

```sh
(
  set -e
  umask 077
  pg=postgres/secret.local.yaml
  nc=nextcloud/secret.local.yaml
  test -f "$pg" || sed "s/CHANGE_ME/$(openssl rand -hex 16)/" postgres/secret.example.yaml > "$pg"
  source_file="$nc"
  test -f "$nc" || source_file=nextcloud/secret.example.yaml
  tmp=$(mktemp -t lab3-secret)
  sed -e '/^  POSTGRES_/d' -e "s/CHANGE_ME/$(openssl rand -hex 16)/" "$source_file" > "$tmp"
  grep -E '^  POSTGRES_(USER|PASSWORD):' "$pg" >> "$tmp"
  mv "$tmp" "$nc"
)
```

Сначала поднимаем базу. Когда `pg_isready` подтвердит, что она принимает подключения, запускаем Nextcloud.

```sh
labctl apply -f postgres/configmap.yaml -f postgres/secret.local.yaml -f postgres/service.yaml -f postgres/deployment.yaml
labctl rollout status deployment/postgres
labctl apply -f nextcloud/configmap.yaml -f nextcloud/secret.local.yaml -f nextcloud/service.yaml -f nextcloud/deployment.yaml
labctl rollout status deployment/nextcloud
labctl get pods,svc
```

Оба пода вышли в `1/1 Running` без перезапусков. В метриках kubelet все три пробы Nextcloud прошли успешно.

![Узел Minikube готов, Nextcloud и PostgreSQL работают без перезапусков](screenshots/terminal.png)

Для доступа из браузера оставляем команду запущенной

```sh
labctl port-forward service/nextcloud 8080:80
```

Открываем [Nextcloud](http://127.0.0.1:8080), входим под пользователем `fedor`. Пароль берём из `nextcloud/secret.local.yaml`.

![Панель Nextcloud после входа под пользователем fedor](screenshots/nextcloud-dashboard.png)

<details>
<summary>Страница входа в Nextcloud</summary>

![Форма входа в Nextcloud](screenshots/nextcloud.png)

</details>

## Ответы на вопросы

**Важен ли порядок применения манифестов?**

Kubernetes примет Deployment до создания ConfigMap и Secret, но контейнер не запустится, пока не появятся обязательные настройки. Service можно создать заранее. Он начнёт направлять трафик, когда появятся готовые поды с подходящими метками. Nextcloud при установке сразу подключается к PostgreSQL, поэтому сначала дожидаемся готовности базы.

**Что произойдёт, если уменьшить число реплик PostgreSQL до нуля и вернуть одну?**

Под PostgreSQL удалился вместе с данными. Новый под поднялся с пустой базой. В схеме `public` было **139 таблиц, осталось 0**. Страница `/login` вернула HTTP 500. В логах PostgreSQL появилась причина ошибки — `Role "oc_admin" does not exist`. Nextcloud пытался подключиться под ролью, которую создал при первой установке.

Проверяли на свежей установке без пользовательских данных. **Повтор эксперимента удалит содержимое базы.**

```sh
tables() {
  labctl exec deployment/postgres -- sh -c 'psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" -Atc "SELECT count(*) FROM pg_tables WHERE schemaname = current_schema()"'
}
tables
labctl scale deployment/postgres --replicas=0
labctl wait --for=delete pod -l app=postgres --timeout=90s
labctl scale deployment/postgres --replicas=1
labctl rollout status deployment/postgres --timeout=120s
tables
labctl exec deployment/nextcloud -- curl -s -o /dev/null -w '%{http_code}\n' http://127.0.0.1/login
```

Чтобы сохранить базу при пересоздании пода, нужно подключить постоянный том через PersistentVolumeClaim к `/var/lib/postgresql/data`. В этой работе том специально не подключали.

После эксперимента заново инициализировали Nextcloud на пустой базе. Это чистая установка, старые данные она не восстанавливает.

```sh
labctl rollout restart deployment/nextcloud
labctl rollout status deployment/nextcloud
```

После переустановки `/login` снова вернул HTTP 200. Проверили авторизацию через API Nextcloud 35.0.4 — запрос к `/ocs/v2.php/cloud/user?format=json` вернул пользователя `fedor`.
