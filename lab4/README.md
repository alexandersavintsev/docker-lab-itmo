# ЛР 4. More Kubernetes

Разворачиваем JupyterHub и PostgreSQL из ЛР 2 в Kubernetes. У каждого сервиса свой Deployment. В Pod JupyterHub перед основным контейнером запускается `db-init`. Он подключается к PostgreSQL через внутренний Service `postgres:5432`, создаёт базу `jupyterhub`, если её ещё нет, и проверяет подключение к ней. Только после успешного завершения `db-init` kubelet запускает JupyterHub.

| Требование | Как выполнено |
| --- | --- |
| Два Deployment | [PostgreSQL](k8s/postgres.yaml) и [JupyterHub](k8s/jupyterhub.yaml) |
| Собственный образ | Собираем `lab4-jupyterhub:1.0` из [Dockerfile](image/Dockerfile) и загружаем его в кластер |
| Init-контейнер | `db-init` в Deployment `jupyterhub` проверяет PostgreSQL и создаёт базу |
| Том | PVC `postgres-data` смонтирован в `/var/lib/postgresql/data` |
| ConfigMap и Secret | [ConfigMap](k8s/configmap.yaml) задаёт адрес и имена баз. [Скрипт запуска](deploy.ps1) создаёт Secret с паролями при первом запуске |
| Service | Два `ClusterIP`. PostgreSQL доступен внутри кластера, а JupyterHub открываем через `kubectl port-forward` |
| Пробы | PostgreSQL проверяет готовность через `pg_isready`. JupyterHub проверяет `/hub/health` пробами startup, readiness и liveness |
| Метки | Помимо `app.kubernetes.io/name` для селекторов, у подов есть `app.kubernetes.io/part-of` и `app.kubernetes.io/component` |

## Запуск в PowerShell

Нужны запущенный Docker Desktop с Linux-контейнерами, `k3d` 5.9 и `kubectl`. Команды выполняются из корня репозитория.

```powershell
cd lab4
k3d cluster create lab4 --api-port 127.0.0.1:6448 --no-lb --kubeconfig-update-default=false --kubeconfig-switch-context=false --k3s-arg '--disable=traefik,servicelb,metrics-server@server:0'
$env:KUBECONFIG = (k3d kubeconfig write lab4)

$platform = docker version --format '{{.Server.Os}}/{{.Server.Arch}}'
$archive = Join-Path ([System.IO.Path]::GetTempPath()) "lab4-jupyterhub-$([guid]::NewGuid().ToString('N')).tar"
docker build --platform $platform --provenance=false --tag lab4-jupyterhub:1.0 ./image
docker image save --platform $platform --output $archive lab4-jupyterhub:1.0
k3d image import $archive --cluster lab4 --mode direct
Remove-Item -LiteralPath $archive

.\deploy.ps1
```

Для повторного применения манифестов достаточно снова выполнить `.\deploy.ps1` с тем же `KUBECONFIG`. Созданные Secret сохраняются. Если кластер остановлен, сначала запустите его командой `k3d cluster start lab4`.

Команды также работают на macOS и Linux в PowerShell 7 (`pwsh`). При сборке архив содержит только образ для архитектуры Docker. PostgreSQL кластер скачивает самостоятельно.

Манифесты можно применить в Minikube с настроенным стандартным StorageClass. Загрузите образ через `minikube image load lab4-jupyterhub:1.0` и передайте имя контекста в `pwsh -File ./deploy.ps1 -Context minikube`.

## Проверка

```powershell
kubectl --context k3d-lab4 -n lab4 get 'deployment,pod,service,pvc'
kubectl --context k3d-lab4 -n lab4 logs deployment/jupyterhub -c db-init
kubectl --context k3d-lab4 -n lab4 exec deployment/postgres -- psql -U postgres -d jupyterhub -c '\dt'
```

Ожидаем, что оба Deployment готовы, PVC в состоянии `Bound`, а в логах `db-init` есть строка `Database jupyterhub is ready`. Последняя команда показывает таблицы, созданные самим JupyterHub.

Для проверки входа получите пароль пользователя `student`. Не включайте вывод этой команды в скриншоты.

```powershell
$encodedPassword = kubectl --context k3d-lab4 -n lab4 get secret jupyterhub-auth -o 'jsonpath={.data.password}'
[Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($encodedPassword))
```

Затем оставьте работающим проброс порта и откройте [JupyterHub](http://127.0.0.1:8000/hub/login). После входа у пользователя `student` откроется JupyterLab.

```powershell
kubectl --context k3d-lab4 -n lab4 port-forward service/jupyterhub 8000:8000
```

PVC хранит метаданные JupyterHub в PostgreSQL между пересозданиями Pod базы. Файлы в домашнем каталоге `student` находятся в контейнере JupyterHub и при пересоздании его Pod теряются.

## Результаты

[Проверка в GitHub Actions](https://github.com/alexandersavintsev/docker-lab-itmo/actions/runs/50416749872) прошла в отдельном кластере k3d. Оба Deployment показали `1/1` готовых реплик, оба пода остались в состоянии `Running` без перезапусков контейнеров, а PVC `postgres-data` перешёл в состояние `Bound`.

После пересоздания пода PostgreSQL таблицы JupyterHub сохранились. При повторном запуске JupyterHub init-контейнер подключился к существующей базе и завершился с кодом `0`.

![Вывод kubectl с готовыми подами, сервисами, PVC, логом init-контейнера и таблицами PostgreSQL](screenshots/kubernetes.png)

Пользователь `student` вошёл через JupyterHub и открыл экран запуска JupyterLab.

![Экран запуска JupyterLab после входа](screenshots/jupyterlab.png)
