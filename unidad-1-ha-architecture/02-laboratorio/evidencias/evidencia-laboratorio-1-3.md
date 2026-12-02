# Evidencia — Laboratorio 1.3: De Docker a Kubernetes local

**Servicio:** `catalog-service` resiliente (código del [Lab 1.2](./evidencia-laboratorio-1-2.md))
**Imagen:** `zaredr/catalog-service:1.0.0`
**Manifiestos:** [`k8s/01-deployment.yaml`](../proyecto-base-unidad-01/catalog-service/k8s/01-deployment.yaml), [`k8s/02-service.yaml`](../proyecto-base-unidad-01/catalog-service/k8s/02-service.yaml)
**Clúster:** Docker Desktop Kubernetes (contexto `docker-desktop`, nodo `docker-desktop`, v1.34.1)
**Fecha del despliegue:** 1 de diciembre de 2026, 23:55 (hora local, UTC−6)

---

## 1. Construcción de la imagen (Paso 2.1)

```bash
cd unidad-1-ha-architecture/02-laboratorio/proyecto-base-unidad-01/catalog-service
./mvnw clean package -DskipTests
docker build -t zaredr/catalog-service:1.0.0 .
```

El `Dockerfile`:
- usa la imagen base `registry.access.redhat.com/ubi9/openjdk-25-runtime:1.24`;
- copia las cuatro capas de `target/quarkus-app/` (`lib/`, `*.jar`, `app/`, `quarkus/`);
- expone el puerto **8080**;
- corre como usuario no root **185**.

El código compila correctamente: ver la compilación en la [evidencia del Lab 1.2](./evidencia-laboratorio-1-2.md#compilación-paso-1).

---

## 2. Publicación en Docker Hub (Pasos 2.2 y 2.3)

```bash
docker login
docker push zaredr/catalog-service:1.0.0
docker image rm zaredr/catalog-service:1.0.0
docker pull zaredr/catalog-service:1.0.0
```

Datos del repositorio público `https://hub.docker.com/r/zaredr/catalog-service`, consultados en la API de Docker Hub el 1 de diciembre de 2026:

| Campo | Valor |
|---|---|
| Repositorio | `zaredr/catalog-service` |
| Tag | **`1.0.0`** |
| Digest del tag | `sha256:e5d04b987a246b0663a3dafa3a364b2f70b86eb5d547257ce20176ca2ffe580e` |
| Plataforma | `linux/amd64` |
| Digest de la imagen | `sha256:378b7f69b7fda08855f31310bc0281802de40ee1304f8ca270c91a7394f42a00` |
| Tamaño comprimido | 169,335,358 bytes (~161.5 MiB) |
| Último push | 2026-11-23 05:46:30 UTC |

El digest del tag es el mismo `Image ID` que reporta Kubernetes para el contenedor (sección 4): el pod corre exactamente la imagen publicada.

---

## 3. Manifiestos de Kubernetes (Paso 3)

### 3.2 Cambio en `k8s/01-deployment.yaml`

```diff
       containers:
         - name: catalog-service
-          image: <tu-usuario-dockerhub>/catalog-service:1.0.0
+          image: zaredr/catalog-service:1.0.0
           imagePullPolicy: IfNotPresent
```

```text
PS> Select-String -Path k8s/01-deployment.yaml -Pattern "image:"
k8s\01-deployment.yaml:21:          image: zaredr/catalog-service:1.0.0
```

### Resumen del Deployment

| Campo | Valor |
|---|---|
| `replicas` | 1 |
| Labels / selector | `app: catalog-service`, `version: v1.0.0` |
| `imagePullPolicy` | `IfNotPresent` (descarga de Docker Hub si no está en el nodo) |
| Puerto del contenedor | 8080 (`http`) |

### Health checks (Paso 3.4)

| Probe | Endpoint | `initialDelaySeconds` | `periodSeconds` | `timeoutSeconds` | `failureThreshold` | Acción si falla |
|---|---|---|---|---|---|---|
| `readinessProbe` | `GET /ready:8080` | 5 | 5 | 2 | 2 | Saca el pod del Service (deja de recibir tráfico) |
| `livenessProbe` | `GET /live:8080` | 10 | 10 | 2 | 3 | Reinicia el contenedor |

Son los mismos endpoints que se validaron a mano en el Lab 1.1. `/ready` simula 95 % de disponibilidad, así que es normal que Kubernetes registre de vez en cuando un `Readiness probe failed`. Con `failureThreshold: 2` hacen falta dos fallas seguidas para retirar el pod.

### Service (`k8s/02-service.yaml`, sin cambios)

| Campo | Valor |
|---|---|
| Tipo | `ClusterIP` |
| Selector | `app: catalog-service` |
| Puerto | 8080 → `targetPort` 8080 (TCP, `http`) |

---

## 4. Despliegue y validación (Pasos 3.5, 3.6 y 4)

Para que Kubernetes tuviera que descargar la imagen desde Docker Hub, primero se eliminó la copia local. Con `imagePullPolicy: IfNotPresent` y la imagen ya en el nodo, Kubernetes la reutilizaría ("Container image already present on machine") y no se vería la descarga.

```text
PS> docker image rm zaredr/catalog-service:1.0.0
Untagged: zaredr/catalog-service:1.0.0
Deleted: sha256:e5d04b987a246b0663a3dafa3a364b2f70b86eb5d547257ce20176ca2ffe580e

PS> kubectl apply -f k8s/01-deployment.yaml
deployment.apps/catalog-service created

PS> kubectl apply -f k8s/02-service.yaml
service/catalog-service unchanged
```

> El Service aparece como `unchanged` porque ya existía de una ejecución anterior del laboratorio: la limpieza previa había borrado el Deployment, pero no el Service.

### `kubectl get deployment / pods / service`

```text
PS> kubectl get deployment catalog-service
NAME              READY   UP-TO-DATE   AVAILABLE   AGE
catalog-service   1/1     1            1           17s

PS> kubectl get pods -l app=catalog-service
NAME                               READY   STATUS    RESTARTS   AGE
catalog-service-58fd869b79-wzjgj   1/1     Running   0          17s

PS> kubectl get service catalog-service
NAME              TYPE        CLUSTER-IP       EXTERNAL-IP   PORT(S)    AGE
catalog-service   ClusterIP   10.107.108.103   <none>        8080/TCP   9d
```

### `kubectl describe pod catalog-service-58fd869b79-wzjgj`

```text
Name:             catalog-service-58fd869b79-wzjgj
Namespace:        default
Node:             docker-desktop/192.168.65.3
Start Time:       Tue, 01 Dec 2026 23:55:07 -0600
Labels:           app=catalog-service
                  pod-template-hash=58fd869b79
                  version=v1.0.0
Status:           Running
IP:               10.1.0.21
Controlled By:  ReplicaSet/catalog-service-58fd869b79
Containers:
  catalog-service:
    Image:          zaredr/catalog-service:1.0.0
    Image ID:       docker-pullable://zaredr/catalog-service@sha256:e5d04b987a246b0663a3dafa3a364b2f70b86eb5d547257ce20176ca2ffe580e
    Port:           8080/TCP (http)
    State:          Running
      Started:      Tue, 01 Dec 2026 23:55:11 -0600
    Ready:          True
    Restart Count:  0
    Liveness:       http-get http://:8080/live delay=10s timeout=2s period=10s #success=1 #failure=3
    Readiness:      http-get http://:8080/ready delay=5s timeout=2s period=5s #success=1 #failure=2
Conditions:
  Type                        Status
  PodReadyToStartContainers   True
  Initialized                 True
  Ready                       True
  ContainersReady             True
  PodScheduled                True
Events:
  Type    Reason     Age   From               Message
  ----    ------     ----  ----               -------
  Normal  Scheduled  17s   default-scheduler  Successfully assigned default/catalog-service-58fd869b79-wzjgj to docker-desktop
  Normal  Pulling    16s   kubelet            Pulling image "zaredr/catalog-service:1.0.0"
  Normal  Pulled     13s   kubelet            Successfully pulled image "zaredr/catalog-service:1.0.0" in 1.749s (1.749s including waiting). Image size: 169358047 bytes.
  Normal  Created    13s   kubelet            Created container: catalog-service
  Normal  Started    12s   kubelet            Started container catalog-service
```

(Salida recortada: se omitieron volúmenes, tolerations y QoS, que no aportan a la evidencia.)

### Health checks automáticos

La guía pide buscar líneas `Readiness probe succeeded` y `Liveness probe succeeded`. **Kubernetes no genera eventos cuando una probe tiene éxito**, solo cuando falla (`Unhealthy`), así que esas líneas no aparecen en ningún clúster. La validación automática se demuestra con esto:

1. **Probes configuradas.** `describe` muestra `Liveness: http-get http://:8080/live ...` y `Readiness: http-get http://:8080/ready ...` con los parámetros del YAML.
2. **Readiness exitosa.** La condición `Ready=True` se activó a las 05:55:19 UTC, 8 s después de arrancar el contenedor: el pod solo pasa a `READY 1/1` cuando `/ready` responde 200.

   ```text
   PS> kubectl get pod catalog-service-58fd869b79-wzjgj -o jsonpath='{range .status.conditions[*]}{.type}={.status} {.lastTransitionTime}{"\n"}{end}'
   PodReadyToStartContainers=True 2026-12-02T05:55:12Z
   Initialized=True 2026-12-02T05:55:07Z
   Ready=True 2026-12-02T05:55:19Z
   ContainersReady=True 2026-12-02T05:55:19Z
   PodScheduled=True 2026-12-02T05:55:07Z
   ```

3. **Liveness exitosa.** `Restart Count: 0` y `RESTARTS 0` tras más de 2.5 minutos: `/live` nunca falló 3 veces seguidas.
4. **Kubernetes sí consulta `/ready` periódicamente.** A los ~2.5 minutos registró un fallo real de la simulación del 5 %:

   ```text
   PS> kubectl get events --field-selector involvedObject.name=catalog-service-58fd869b79-wzjgj
   LAST SEEN   TYPE      REASON      OBJECT                                 MESSAGE
   2m33s       Normal    Scheduled   pod/catalog-service-58fd869b79-wzjgj   Successfully assigned default/catalog-service-58fd869b79-wzjgj to docker-desktop
   2m32s       Normal    Pulling     pod/catalog-service-58fd869b79-wzjgj   Pulling image "zaredr/catalog-service:1.0.0"
   2m29s       Normal    Pulled      pod/catalog-service-58fd869b79-wzjgj   Successfully pulled image "zaredr/catalog-service:1.0.0" in 1.749s (1.749s including waiting). Image size: 169358047 bytes.
   2m29s       Normal    Created     pod/catalog-service-58fd869b79-wzjgj   Created container: catalog-service
   2m28s       Normal    Started     pod/catalog-service-58fd869b79-wzjgj   Started container catalog-service
   1s          Warning   Unhealthy   pod/catalog-service-58fd869b79-wzjgj   Readiness probe failed: HTTP probe failed with statuscode: 503

   PS> kubectl get pods -l app=catalog-service
   NAME                               READY   STATUS    RESTARTS   AGE
   catalog-service-58fd869b79-wzjgj   1/1     Running   0          2m33s
   ```

   Como fue una sola falla y `failureThreshold` es 2, el pod siguió `READY 1/1` y no se retiró del Service.

### Respuestas vía `port-forward`

```text
PS> kubectl port-forward svc/catalog-service 8080:8080
Forwarding from 127.0.0.1:8080 -> 8080
Forwarding from [::1]:8080 -> 8080
```

En otra terminal (`curl.exe -s -w ' [HTTP %{http_code}]' ...`):

```text
PS> curl.exe -s http://localhost:8080/v1/products
{"status":"DEGRADED_CACHE","data":["Cached Product A","Cached Product B"]} [HTTP 200]

PS> curl.exe -s http://localhost:8080/v1/products
{"status":"SUCCESS","data":["Product A","Product B","Product C"]} [HTTP 200]

PS> curl.exe -s http://localhost:8080/health
{
    "status": "UP",
    "checks": [
        {
            "name": "catalog-database-check",
            "status": "UP"
        }
    ]
} [HTTP 200]

PS> curl.exe -s http://localhost:8080/ready
{
    "status": "UP",
    "checks": [
        {
            "name": "catalog-database-check",
            "status": "UP"
        }
    ]
} [HTTP 200]

PS> curl.exe -s http://localhost:8080/live
{
    "status": "UP",
    "checks": [
    ]
} [HTTP 200]
```

- `/v1/products` respondió `DEGRADED_CACHE` en las primeras tres consultas y `SUCCESS` unos segundos después, cuando el circuito se cerró: es el mismo comportamiento del Lab 1.2, ahora dentro del pod.
- En una de las consultas, `/ready` respondió `DOWN` con HTTP 503: la misma simulación del 5 % que provocó el evento `Unhealthy`.

### Logs del pod (`kubectl logs`)

```text
05:55:37 SEVERE  [co.ec.ca.CatalogResource] (executor-thread-1) [Intento 1/3] Falla de conexión a la base de datos primaria.
05:55:37 INFO    [co.ec.ca.CatalogResource] (executor-thread-1) [Intento 2/3] Consultando catálogo de productos...
05:55:37 WARNING [co.ec.ca.CatalogResource] (executor-thread-1) [Intento 2/3] Simulando latencia alta en consulta de catálogo...
05:55:38 INFO    [co.ec.ca.CatalogResource] (executor-thread-1) [Intento 3/3] Consultando catálogo de productos...
05:55:38 SEVERE  [co.ec.ca.CatalogResource] (executor-thread-1) [Intento 3/3] Falla de conexión después de reintentos.
05:55:38 INFO    [co.ec.ca.CatalogResource] (executor-thread-1) Fallback activado: Se agotaron todos los 3 intentos. Sirviendo datos desde caché.
...
05:55:39 INFO    [io.sm.health] (vert.x-eventloop-thread-5) SRHCK01001: Reporting health down status: {"status":"DOWN","checks":[{"name":"catalog-database-check","status":"DOWN"}]}
```

Se ven los mismos `[Intento n/3]` y `Fallback activado` del Lab 1.2, ahora dentro del contenedor. También aparece el `Reporting health down status` del readiness check.

---

## 5. Limpieza (Paso 5)

```bash
kubectl delete deployment catalog-service
kubectl delete service catalog-service
```

Ejecuta los dos comandos al terminar. Así no queda un Service sin pods, como pasó en la ejecución anterior.

---

## 6. Docker vs. Kubernetes

| Docker | Kubernetes | Observación |
|---|---|---|
| `docker run zaredr/catalog-service:1.0.0` | `kubectl apply -f k8s/01-deployment.yaml` | Imperativo vs. declarativo: Kubernetes mantiene el estado deseado (1 réplica) |
| `docker ps` | `kubectl get pods` | Ver contenedores activos |
| `docker logs <container>` | `kubectl logs <pod>` | Ver logs: los mismos `[Intento n/3]` y `Fallback activado` del Lab 1.2 |
| `-p 8080:8080` | `Service` + `kubectl port-forward` | Abstracción de red estable con selector por labels |
| Sin health checks automáticos | `readinessProbe` / `livenessProbe` | Kubernetes hace solo lo que en el Lab 1.1 se hacía a mano |

---

## 7. Explicación técnica integrada

1. **Build local:** compilé con Maven (`mvnw clean package`) y construí la imagen `zaredr/catalog-service:1.0.0` con Docker.
2. **Push a Docker Hub:** subí la imagen a mi repositorio público, de donde cualquier clúster puede descargarla (digest `sha256:e5d04b98…`).
3. **Declaración en Kubernetes:** `k8s/01-deployment.yaml` declara qué imagen usar y qué health checks ejecutar (`/ready` cada 5 s, `/live` cada 10 s).
4. **Descarga automática:** con la imagen local eliminada, `kubectl apply` hizo que el kubelet la descargara de Docker Hub (`Pulling` → `Pulled`, 169 MB en 1.7 s).
5. **Health checks automáticos:**
   - El pod pasó a `Ready` cuando `/ready` respondió 200.
   - Kubernetes siguió consultándolo y registró un `Readiness probe failed` (503) de la simulación.
   - Con `failureThreshold: 2` no retiró el pod por una sola falla.
   - `/live` nunca falló: 0 reinicios.

Lo que en el Lab 1.1 se validaba a mano con `curl`, ahora lo hace Kubernetes de forma continua.

---

## 8. Conclusión

El `catalog-service` resiliente quedó empaquetado como imagen OCI y publicado en Docker Hub (`zaredr/catalog-service:1.0.0`, linux/amd64, ~161 MiB). Está declarado en Kubernetes con un Deployment de 1 réplica y un Service ClusterIP. La aplicación es la misma del Lab 1.2; lo que cambia es la orquestación:

- Kubernetes descarga la imagen del registro.
- Vigila `/ready` y `/live` automáticamente.
- Retira o reinicia el pod cuando falla.

Esa autocuración a nivel de infraestructura complementa la resiliencia a nivel de código (`@Timeout`, `@Retry`, `@CircuitBreaker`, `@Fallback`) y es la base para las réplicas, el HPA y los ConfigMaps de la Unidad 2.
