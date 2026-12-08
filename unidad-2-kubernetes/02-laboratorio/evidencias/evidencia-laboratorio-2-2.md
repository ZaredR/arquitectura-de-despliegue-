# Evidencia — Laboratorio 2.2: Despliegue Multiservicios con Health Checks y Rolling Updates

**Servicios:** `catalog-service` (heredado del Lab 1.3) + `inventory-service` (nuevo)
**Imágenes:** `zaredr/catalog-service:1.0.0`, `zaredr/inventory-service:1.0.0`, `zaredr/inventory-service:1.1.0`
**Manifiestos:** [`catalog-service/k8s/`](../proyecto-base-unidad-02/catalog-service/k8s/), [`inventory-service/k8s/deployment-service.yaml`](../proyecto-base-unidad-02/inventory-service/k8s/deployment-service.yaml)
**Clúster:** Minikube v1.39.0 (driver Docker), nodo `minikube`, Kubernetes v1.37.0, runtime `containerd://2.3.4`
**Herramientas:** kubectl v1.34.1, Java 25, Maven 3.9.14, Docker 29.2.1
**Fecha:** 7 de diciembre de 2026, 21:55–22:03 (hora local, UTC−6). Los timestamps de `load-gen` (busybox) están en UTC: `04:01` = `22:01` local.

---

## Paso 1: Heredar `catalog-service` del Lab 1.3

```bash
cp -r unidad-1-ha-architecture/02-laboratorio/proyecto-base-unidad-01/catalog-service \
unidad-2-kubernetes/02-laboratorio/proyecto-base-unidad-02/
```

```text
$ ls -la catalog-service
.dockerignore  .gitignore  .mvn/  Dockerfile  README.md  analyze-resilience.ps1
availability-baseline.txt  k8s/  mvnw  mvnw.cmd  pom.xml  resilience-sample.txt
src/  target/  test-availability.ps1

$ grep image: catalog-service/k8s/01-deployment.yaml
          image: zaredr/catalog-service:1.0.0
```

El código, el `Dockerfile` y los manifiestos son los del Lab 1.3, con la imagen ya publicada en Docker Hub.

---

## Paso 2: Crear `inventory-service` con Maven

```bash
mvn io.quarkus.platform:quarkus-maven-plugin:3.38.0:create \
    -DprojectGroupId=com.ecom \
    -DprojectArtifactId=inventory-service \
    -DclassName="com.ecom.inventory.InventoryResource" \
    -Dpath="/v1/inventory" \
    -Dextensions="rest-jackson,smallrye-health,smallrye-fault-tolerance"
```

Estructura generada:

```text
inventory-service/
├── .dockerignore  .gitignore  .mvn/  mvnw  mvnw.cmd  pom.xml  README.md
└── src/
    ├── main/docker/Dockerfile.{jvm,legacy-jar,native,native-micro}
    ├── main/java/com/ecom/inventory/InventoryResource.java
    ├── main/java/com/ecom/inventory/MyLivenessCheck.java
    ├── main/resources/application.properties
    └── test/java/com/ecom/inventory/InventoryResource{Test,IT}.java
```

El arquetipo también genera `MyLivenessCheck.java` (un `@Liveness` que responde `alive: UP`). Se dejó tal cual, como indica la práctica ("archivos que ignorarás"). Por eso `/health/live` muestra el check `alive` en el paso 6.

---

## Paso 3: Endpoint REST y configuración

[`InventoryResource.java`](../proyecto-base-unidad-02/inventory-service/src/main/java/com/ecom/inventory/InventoryResource.java) (versión 1.0.0):

```java
@Path("/v1/inventory")
public class InventoryResource {

    @GET
    @Produces(MediaType.APPLICATION_JSON)
    public InventoryStatus getStatus() {
        return new InventoryStatus("inventory-service", "UP", System.currentTimeMillis());
    }

    public record InventoryStatus(String service, String status, long timestamp) {}
}
```

[`application.properties`](../proyecto-base-unidad-02/inventory-service/src/main/resources/application.properties):

```properties
quarkus.http.port=8080
quarkus.http.host=0.0.0.0
quarkus.application.name=inventory-service
quarkus.application.version=1.0.0
quarkus.smallrye-health.root-path=/health
```

```text
$ mvn clean package -DskipTests
[INFO] Building inventory-service 1.0.0-SNAPSHOT
[INFO] BUILD SUCCESS
[INFO] Total time:  01:21 min
```

---

## Paso 4: Dockerfile, build y push a Docker Hub

[`Dockerfile`](../proyecto-base-unidad-02/inventory-service/Dockerfile): idéntico al de la práctica (`ubi9/openjdk-25-runtime:1.24`, cuatro capas de `target/quarkus-app/`, puerto 8080, usuario 185).

```text
$ docker build -t zaredr/inventory-service:1.0.0 .
#9 [5/5] COPY --chown=185 target/quarkus-app/quarkus/ /deployments/quarkus/
#10 exporting manifest list sha256:edf0d03d57f7add5aa3f279ff292616550e9256d659777c3fd3a1cf98c31e66b
#10 naming to docker.io/zaredr/inventory-service:1.0.0 done
```

```text
$ docker push zaredr/inventory-service:1.0.0
The push refers to repository [docker.io/zaredr/inventory-service]
c927fc8c5c4e: Pushed
cc7f82743fea: Pushed
f1daf84cf603: Pushed
b4804b9d87de: Pushed
b903b5ed5c6f: Pushed
c1e3bdded7bc: Pushed
a9e42c04c2a0: Pushed
1.0.0: digest: sha256:edf0d03d57f7add5aa3f279ff292616550e9256d659777c3fd3a1cf98c31e66b size: 856
```

El digest publicado es el mismo `Image ID` que Kubernetes reporta para el contenedor (paso 6).

---

## Paso 5: Manifiestos y despliegue de ambos servicios

[`k8s/deployment-service.yaml`](../proyecto-base-unidad-02/inventory-service/k8s/deployment-service.yaml): el de la práctica, con la imagen `zaredr/inventory-service:1.0.0`.

| Campo | Valor |
|---|---|
| `replicas` | 2 |
| `strategy` | `RollingUpdate`, `maxSurge: 1`, `maxUnavailable: 0` |
| `imagePullPolicy` | `Always` |
| `resources` | requests `100m`/`256Mi`, limits `500m`/`512Mi` |
| Probes | startup `/health/started`, readiness `/health/ready`, liveness `/health/live` |
| Service | `ClusterIP`, puerto `80` → `8080` |

```text
$ kubectl apply -f 01-deployment.yaml -f 02-service.yaml        # catalog-service/k8s
deployment.apps/catalog-service created
service/catalog-service created
$ kubectl apply -f deployment-service.yaml                      # inventory-service/k8s
deployment.apps/inventory-service created
service/inventory-service created
```

```text
$ kubectl get pods
NAME                                 READY   STATUS    RESTARTS   AGE
catalog-service-69d56c8c4c-2vp9q     1/1     Running   0          50s
inventory-service-588fd6c6c8-qx4rd   1/1     Running   0          50s
inventory-service-588fd6c6c8-s2fzt   1/1     Running   0          50s

$ kubectl get svc
NAME                TYPE        CLUSTER-IP       EXTERNAL-IP   PORT(S)    AGE
catalog-service     ClusterIP   10.109.230.201   <none>        8080/TCP   51s
inventory-service   ClusterIP   10.110.196.23    <none>        80/TCP     51s
kubernetes          ClusterIP   10.96.0.1        <none>        443/TCP    13h
```

- `catalog-service`: 1 Pod `1/1 Running` (heredado de U1).
- `inventory-service`: 2 Pods `1/1 Running`, sin reinicios.
- Cada Service tiene su propia `CLUSTER-IP`.

---

## Paso 6: Health Checks

```text
$ kubectl describe pod inventory-service-588fd6c6c8-qx4rd
Name:             inventory-service-588fd6c6c8-qx4rd
Node:             minikube/192.168.49.2
Status:           Running
IP:               10.244.0.5
Controlled By:    ReplicaSet/inventory-service-588fd6c6c8
    Image:          zaredr/inventory-service:1.0.0
    Image ID:       docker.io/zaredr/inventory-service@sha256:edf0d03d57f7add5aa3f279ff292616550e9256d659777c3fd3a1cf98c31e66b
    Ready:          True
    Limits:
      cpu:     500m
      memory:  512Mi
    Requests:
      cpu:        100m
      memory:     256Mi
    Liveness:     http-get http://:8080/health/live delay=10s timeout=2s period=10s #success=1 #failure=3
    Readiness:    http-get http://:8080/health/ready delay=5s timeout=2s period=5s #success=1 #failure=2
    Startup:      http-get http://:8080/health/started delay=5s timeout=2s period=3s #success=1 #failure=20
Conditions:
  PodReadyToStartContainers   True
  Ready                       True
  ContainersReady             True
```

Las tres probes tienen exactamente los valores del manifiesto (`delay`, `timeout=2s`, `period`, `#failure`). El ejemplo de la práctica muestra `delay=0s timeout=1s` porque es genérico; aquí se ven los valores reales configurados.

```text
$ kubectl exec inventory-service-588fd6c6c8-qx4rd -- curl localhost:8080/health/started
{ "status": "UP", "checks": [ ] }

$ kubectl exec inventory-service-588fd6c6c8-qx4rd -- curl localhost:8080/health/ready
{ "status": "UP", "checks": [ ] }

$ kubectl exec inventory-service-588fd6c6c8-qx4rd -- curl localhost:8080/health/live
{ "status": "UP", "checks": [ { "name": "alive", "status": "UP" } ] }
```

| Probe | Endpoint | Resultado | Acción si falla |
|---|---|---|---|
| StartupProbe | `/health/started` | `UP` | Reintentar (máx. 20 × 3 s = 60 s) |
| ReadinessProbe | `/health/ready` | `UP` | Sacar el Pod del Service |
| LivenessProbe | `/health/live` | `UP` (+ `alive`) | Reiniciar el contenedor |

---

## Paso 7: Autorreparación (Self-Healing)

Terminal 2, con el monitor ya corriendo: `kubectl get pods -l app=inventory-service --watch`

Terminal 1:

```text
$ kubectl get pods -l app=inventory-service
NAME                                 READY   STATUS    RESTARTS   AGE
inventory-service-588fd6c6c8-qx4rd   1/1     Running   0          68s
inventory-service-588fd6c6c8-s2fzt   1/1     Running   0          68s

$ kubectl delete pod inventory-service-588fd6c6c8-qx4rd
pod "inventory-service-588fd6c6c8-qx4rd" deleted from default namespace
```

Salida del `--watch` (Terminal 2):

```text
NAME                                 READY   STATUS              RESTARTS   AGE
inventory-service-588fd6c6c8-qx4rd   1/1     Running             0          64s
inventory-service-588fd6c6c8-s2fzt   1/1     Running             0          64s
inventory-service-588fd6c6c8-qx4rd   1/1     Terminating         0          68s    ← Pod eliminado
inventory-service-588fd6c6c8-lpfff   0/1     Pending             0          0s     ← ReplicaSet crea el reemplazo
inventory-service-588fd6c6c8-lpfff   0/1     ContainerCreating   0          0s
inventory-service-588fd6c6c8-qx4rd   0/1     Error               0          69s    ← la JVM termina (SIGTERM)
inventory-service-588fd6c6c8-lpfff   0/1     Running             0          2s     ← arrancando, startup/readiness pendientes
inventory-service-588fd6c6c8-lpfff   1/1     Running             0          10s    ← pasa readiness
```

Eventos (`kubectl get events --sort-by='.metadata.creationTimestamp'`, filtrado a la eliminación):

```text
LAST SEEN   TYPE     REASON             OBJECT                                    MESSAGE
83s         Normal   Killing            pod/inventory-service-588fd6c6c8-qx4rd    Stopping container inventory-service
83s         Normal   SuccessfulCreate   replicaset/inventory-service-588fd6c6c8   Created pod: inventory-service-588fd6c6c8-lpfff
82s         Normal   Scheduled          pod/inventory-service-588fd6c6c8-lpfff    Successfully assigned default/inventory-service-588fd6c6c8-lpfff to minikube
82s         Normal   Pulling            pod/inventory-service-588fd6c6c8-lpfff    Pulling image "zaredr/inventory-service:1.0.0"
81s         Normal   Pulled             pod/inventory-service-588fd6c6c8-lpfff    Successfully pulled image "zaredr/inventory-service:1.0.0" in 878ms (878ms including waiting). Image size: 170409167 bytes.
81s         Normal   Created            pod/inventory-service-588fd6c6c8-lpfff    Container created
81s         Normal   Started            pod/inventory-service-588fd6c6c8-lpfff    Container started
```

```text
$ kubectl get pods -l app=inventory-service
NAME                                 READY   STATUS    RESTARTS   AGE
inventory-service-588fd6c6c8-lpfff   1/1     Running   0          83s
inventory-service-588fd6c6c8-s2fzt   1/1     Running   0          2m31s
```

- **Eliminación manual:** evento `Killing` sobre `qx4rd`.
- **Reemplazo automático:** `SuccessfulCreate` de `lpfff` en el mismo segundo, `Ready` en ~10 s. Se vuelve a 2 réplicas sin intervención.
- **Por qué `Error` y no solo `Terminating`:** la JVM sale con código 143 (128 + SIGTERM). Kubernetes lo muestra como `Error` durante el último instante de la terminación. No afecta al reemplazo.
- `imagePullPolicy: Always` volvió a consultar Docker Hub (878 ms; las capas ya estaban en el nodo).

---

## Paso 8: Rolling Update sin downtime (v1.0.0 → v1.1.0)

### 8.1 Cambio en el código

```diff
-        return new InventoryStatus("inventory-service", "UP", System.currentTimeMillis());
+        return new InventoryStatus("inventory-service", "UP", System.currentTimeMillis(), "v1.1.0");
     }

-    public record InventoryStatus(String service, String status, long timestamp) {}
+    // CAMBIO: Agregamos campo 'version' al record
+    public record InventoryStatus(String service, String status, long timestamp, String version) {}
```

### 8.2 a 8.4: build y push de 1.1.0

```text
$ mvn clean package -DskipTests
[INFO] Building inventory-service 1.0.0-SNAPSHOT
[INFO] BUILD SUCCESS

$ docker build -t zaredr/inventory-service:1.1.0 .
#10 exporting manifest list sha256:603e41df9abea72a8677906ccf197eeda0d8636443983c176c1304ab4ce284d4
#10 naming to docker.io/zaredr/inventory-service:1.1.0 done

$ docker push zaredr/inventory-service:1.1.0
b4804b9d87de: Layer already exists
f1daf84cf603: Layer already exists
314b0e462713: Pushed
2728ba5939a6: Pushed
9052f6112809: Pushed
9171dd41d425: Pushed
c1e3bdded7bc: Layer already exists
1.1.0: digest: sha256:603e41df9abea72a8677906ccf197eeda0d8636443983c176c1304ab4ce284d4 size: 856
```

Las capas de la imagen base y de `lib/` ya existían en Docker Hub (`Layer already exists`). Solo se subieron las capas de la aplicación que cambiaron. Maven sigue en `1.0.0-SNAPSHOT`: el versionamiento de Maven, el del código y el tag de Docker son independientes (ver [anexo de versionamiento](../../01-clase/anexo-versionamiento.md)).

### 8.5 Tráfico continuo (Terminal 1)

```text
$ kubectl delete pod load-gen --ignore-not-found=true --grace-period=0 --force
$ kubectl run load-gen --image=busybox \
  -- sh -c "while true; do TS=\$(date +%H:%M:%S); RESULT=\$(wget -q -O- http://inventory-service/v1/inventory 2>&1 || echo 'error'); echo \"[\$TS] \$RESULT\"; sleep 1; done"
pod/load-gen created
$ kubectl logs -f load-gen
```

### 8.6 y 8.7: monitoreo (Terminal 2) y actualización (Terminal 3)

```text
$ kubectl set image deployment/inventory-service inventory-service=zaredr/inventory-service:1.1.0
deployment.apps/inventory-service image updated
$ kubectl rollout status deployment/inventory-service
Waiting for deployment "inventory-service" rollout to finish: 1 out of 2 new replicas have been updated...
Waiting for deployment "inventory-service" rollout to finish: 1 out of 2 new replicas have been updated...
Waiting for deployment "inventory-service" rollout to finish: 1 out of 2 new replicas have been updated...
Waiting for deployment "inventory-service" rollout to finish: 1 old replicas are pending termination...
Waiting for deployment "inventory-service" rollout to finish: 1 old replicas are pending termination...
Waiting for deployment "inventory-service" rollout to finish: 1 old replicas are pending termination...
deployment "inventory-service" successfully rolled out
```

Como `rollout status` se lanzó justo después de `set image`, se alcanzan a ver los pasos intermedios.

**Terminal 2:** `kubectl get pods -l app=inventory-service --watch`

```text
NAME                                 READY   STATUS              RESTARTS   AGE
inventory-service-588fd6c6c8-lpfff   1/1     Running             0          3m59s   ← v1.0.0
inventory-service-588fd6c6c8-s2fzt   1/1     Running             0          5m7s    ← v1.0.0
inventory-service-b55b4d75f-vbf6b    0/1     Pending             0          0s      ← Momento 1: Pod nuevo v1.1.0 (maxSurge=1 → 3 Pods)
inventory-service-b55b4d75f-vbf6b    0/1     ContainerCreating   0          0s
inventory-service-b55b4d75f-vbf6b    0/1     Running             0          4s
inventory-service-b55b4d75f-vbf6b    1/1     Running             0          11s     ← Momento 2: pasa readiness
inventory-service-588fd6c6c8-lpfff   1/1     Terminating         0          4m13s   ← Momento 3: hasta ahora sale un viejo
inventory-service-b55b4d75f-hsvcb    0/1     Pending             0          0s      ← Momento 4: segundo Pod nuevo
inventory-service-b55b4d75f-hsvcb    0/1     ContainerCreating   0          0s
inventory-service-588fd6c6c8-lpfff   0/1     Error               0          4m14s
inventory-service-b55b4d75f-hsvcb    0/1     Running             0          1s
inventory-service-b55b4d75f-hsvcb    1/1     Running             0          7s      ← Momento 5: pasa readiness
inventory-service-588fd6c6c8-s2fzt   1/1     Terminating         0          5m28s   ← Momento 6: sale el segundo viejo
inventory-service-588fd6c6c8-s2fzt   0/1     Error               0          5m29s
```

**Terminal 3 (opción B):** `kubectl get rs -l app=inventory-service --watch`

```text
NAME                           DESIRED   CURRENT   READY   AGE
inventory-service-588fd6c6c8   2         2         2       5m7s    ← v1.0.0
inventory-service-b55b4d75f    1         0         0       0s      ← v1.1.0 creado
inventory-service-b55b4d75f    1         1         1       11s
inventory-service-588fd6c6c8   1         2         2       5m21s   ← viejo baja a 1 solo cuando el nuevo está READY
inventory-service-b55b4d75f    2         1         1       11s
inventory-service-588fd6c6c8   1         1         1       5m22s
inventory-service-b55b4d75f    2         2         2       18s
inventory-service-588fd6c6c8   0         1         1       5m28s
inventory-service-588fd6c6c8   0         0         0       5m29s   ← v1.0.0 escalado a 0
```

En todo momento hubo al menos 2 Pods `READY` (`maxUnavailable: 0`) y como máximo 3 Pods (`maxSurge: 1`). Cada Pod viejo empezó a terminar solo después de que su reemplazo pasó readiness. Todo el rolling update tomó ~29 s.

**Terminal 1:** `kubectl logs -f load-gen`, extracto durante la actualización:

```text
[04:01:17] {"service":"inventory-service","status":"UP","timestamp":1796702477842}
[04:01:18] {"service":"inventory-service","status":"UP","timestamp":1796702478854}
[04:01:19] {"service":"inventory-service","status":"UP","timestamp":1796702479866}
[04:01:20] {"service":"inventory-service","status":"UP","timestamp":1796702480890,"version":"v1.1.0"}   ← primer Pod nuevo recibe tráfico
[04:01:22] {"service":"inventory-service","status":"UP","timestamp":1796702482509,"version":"v1.1.0"}
[04:01:23] {"service":"inventory-service","status":"UP","timestamp":1796702483521}                      ← balanceo entre v1.0.0 y v1.1.0
[04:01:24] {"service":"inventory-service","status":"UP","timestamp":1796702484535}
[04:01:25] {"service":"inventory-service","status":"UP","timestamp":1796702485546}
[04:01:26] wget: can't connect to remote host (10.110.196.23): Connection refused
error
[04:01:27] {"service":"inventory-service","status":"UP","timestamp":1796702487583,"version":"v1.1.0"}
[04:01:29] {"service":"inventory-service","status":"UP","timestamp":1796702489202,"version":"v1.1.0"}
[04:01:30] {"service":"inventory-service","status":"UP","timestamp":1796702490226,"version":"v1.1.0"}
...
[04:01:45] {"service":"inventory-service","status":"UP","timestamp":1796702505416,"version":"v1.1.0"}
```

| Métrica | Valor |
|---|---|
| Peticiones registradas | 48 |
| Respuestas `error` | **1** (no consecutiva) |
| Respuestas `v1.1.0` | 21 (todas las posteriores a la actualización) |

**Interpretación:** hubo un único `error`, dentro del rango que la práctica considera normal (máx. 1–2 no consecutivos). Ocurrió cuando un Pod viejo ya cerraba su puerto pero `kube-proxy` aún no lo quitaba de los endpoints del Service; es una ventana de menos de 1 s. La petición siguiente ya respondió. Se eliminaría por completo con un `preStop` hook (p. ej. `sleep 5`), que no forma parte de esta práctica.

### 8.8 Verificar la nueva versión en todos los Pods

```text
$ kubectl get pods -l app=inventory-service
NAME                                READY   STATUS    RESTARTS   AGE
inventory-service-b55b4d75f-hsvcb   1/1     Running   0          33s
inventory-service-b55b4d75f-vbf6b   1/1     Running   0          44s

$ kubectl exec inventory-service-b55b4d75f-hsvcb -- curl -s localhost:8080/v1/inventory
{"service":"inventory-service","status":"UP","timestamp":1796702512908,"version":"v1.1.0"}

$ kubectl exec inventory-service-b55b4d75f-vbf6b -- curl -s localhost:8080/v1/inventory
{"service":"inventory-service","status":"UP","timestamp":1796702513102,"version":"v1.1.0"}
```

Ambos Pods responden `"version": "v1.1.0"` (4 campos en lugar de 3).

### 8.9 Historial de despliegues

```text
$ kubectl rollout history deployment/inventory-service
deployment.apps/inventory-service
REVISION  CHANGE-CAUSE
1         <none>        ← v1.0.0
2         <none>        ← v1.1.0

$ kubectl get rs -l app=inventory-service -o wide
NAME                           DESIRED   CURRENT   READY   AGE     IMAGES
inventory-service-588fd6c6c8   0         0         0       5m55s   zaredr/inventory-service:1.0.0   ← escalado a 0, se conserva para rollback
inventory-service-b55b4d75f    2         2         2       45s     zaredr/inventory-service:1.1.0   ← activo
```

### 8.10 Limpiar el generador de carga

```text
$ kubectl delete pod load-gen --ignore-not-found=true --grace-period=0 --force
Warning: Immediate deletion does not wait for confirmation that the running resource has been terminated. The resource may continue to run on the cluster indefinitely.
pod "load-gen" force deleted from default namespace
```

---

## Paso 9: Rollback a la versión anterior

```text
$ kubectl rollout undo deployment/inventory-service
deployment.apps/inventory-service rolled back
Waiting for deployment "inventory-service" rollout to finish: 1 out of 2 new replicas have been updated...
Waiting for deployment "inventory-service" rollout to finish: 1 old replicas are pending termination...
deployment "inventory-service" successfully rolled out

$ kubectl rollout history deployment/inventory-service
deployment.apps/inventory-service
REVISION  CHANGE-CAUSE
2         <none>        ← v1.1.0 (la que se deshizo)
3         <none>        ← v1.0.0 restaurada (antes revisión 1)
```

**Nota sobre el historial:** la práctica muestra `1, 2, 3`, pero Kubernetes no duplica revisiones. `rollout undo` reutiliza la plantilla de la revisión 1 y la renumera como 3, así que la revisión 1 desaparece de la lista. El resultado es el esperado: la revisión activa (3) es la v1.0.0.

```text
$ kubectl get rs -l app=inventory-service -o wide
NAME                           DESIRED   CURRENT   READY   AGE     IMAGES
inventory-service-588fd6c6c8   2         2         2       6m20s   zaredr/inventory-service:1.0.0   ← el mismo ReplicaSet original vuelve a 2
inventory-service-b55b4d75f    0         0         0       70s     zaredr/inventory-service:1.1.0   ← escalado a 0
```

`--watch` durante el rollback (Terminal 2):

```text
inventory-service-b55b4d75f-hsvcb    1/1     Running             0          40s     ← v1.1.0
inventory-service-b55b4d75f-vbf6b    1/1     Running             0          51s     ← v1.1.0
inventory-service-588fd6c6c8-dw5jh   0/1     Pending             0          0s      ← v1.0.0 nuevo
inventory-service-588fd6c6c8-dw5jh   0/1     ContainerCreating   0          1s
inventory-service-588fd6c6c8-dw5jh   1/1     Running             0          8s
inventory-service-b55b4d75f-hsvcb    1/1     Terminating         0          51s
inventory-service-588fd6c6c8-w2d44   0/1     Pending             0          0s
inventory-service-588fd6c6c8-w2d44   0/1     ContainerCreating   0          0s
inventory-service-b55b4d75f-hsvcb    0/1     Error               0          52s
inventory-service-588fd6c6c8-w2d44   1/1     Running             0          7s
inventory-service-b55b4d75f-vbf6b    1/1     Terminating         0          69s
inventory-service-b55b4d75f-vbf6b    0/1     Error               0          70s
```

El rollback usa la misma estrategia `RollingUpdate` (`maxSurge: 1`, `maxUnavailable: 0`).

Verificación de la versión restaurada (sin el campo `version`, es decir, v1.0.0):

```text
$ kubectl exec inventory-service-588fd6c6c8-dw5jh -- curl -s localhost:8080/v1/inventory
{"service":"inventory-service","status":"UP","timestamp":1796702538438}

$ kubectl exec inventory-service-588fd6c6c8-w2d44 -- curl -s localhost:8080/v1/inventory
{"service":"inventory-service","status":"UP","timestamp":1796702539360}
```

Estado final del clúster:

```text
$ kubectl get pods
NAME                                 READY   STATUS    RESTARTS   AGE
catalog-service-69d56c8c4c-2vp9q     1/1     Running   0          7m6s
inventory-service-588fd6c6c8-dw5jh   1/1     Running   0          62s
inventory-service-588fd6c6c8-w2d44   1/1     Running   0          54s

$ kubectl get svc
NAME                TYPE        CLUSTER-IP       EXTERNAL-IP   PORT(S)    AGE
catalog-service     ClusterIP   10.109.230.201   <none>        8080/TCP   7m7s
inventory-service   ClusterIP   10.110.196.23    <none>        80/TCP     7m7s
kubernetes          ClusterIP   10.96.0.1        <none>        443/TCP    13h
```

---

## Observación: readiness de `catalog-service`

En los eventos aparece una vez `Readiness probe failed: HTTP probe failed with statuscode: 503` para `catalog-service-69d56c8c4c-2vp9q`. Es su `ReadinessHealthCheck` del Lab 1.3, que simula fallos de base de datos. La probe hizo su trabajo: sacó el Pod del Service mientras reportaba `DOWN`, sin reiniciarlo (`RESTARTS 0`). El Pod quedó `1/1 Running`.

---

## Checklist del entregable

| # | Evidencia solicitada | Resultado |
|---|---|---|
| 1 | `kubectl get pods` / `kubectl get svc`: ambos servicios | ✅ catalog 1/1, inventory 2× 1/1, ambos `ClusterIP` |
| 2 | `kubectl describe pod`: Startup, Readiness, Liveness | ✅ los 3 probes con los valores del manifiesto |
| 3 | Eventos de autocuración | ✅ `Killing` de `qx4rd` → `SuccessfulCreate` de `lpfff`, Ready en ~10 s |
| 4 | `kubectl rollout status`: `successfully rolled out` | ✅ v1.0.0 → v1.1.0 en ~29 s, 1 error en 48 peticiones |
| — | Verificación de versión en todos los Pods | ✅ ambos `"version":"v1.1.0"` |
| — | Rollback | ✅ `rollout undo` → v1.0.0 restaurada (revisión 3) |
