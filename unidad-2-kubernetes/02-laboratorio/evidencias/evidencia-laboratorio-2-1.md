# Evidencia — Laboratorio 2.1: Inspección de Arquitectura y Componentes de Kubernetes

**Manifiesto:** [`demo-deployment.yaml`](../demo-deployment.yaml) (imagen `zaredr/catalog-service:1.0.0`, publicada en el Lab 1.3)
**Clúster:** Minikube v1.39.0 (driver Docker), nodo `minikube`, Kubernetes v1.37.0, runtime `containerd://2.3.4`, CNI `kindnet`
**Cliente:** kubectl v1.34.1
**Fecha:** 7 de diciembre de 2026, 08:50 (hora local, UTC−6)

---

## Punto de partida

```bash
minikube start --cpus=4 --memory=4096
```

```text
* minikube v1.39.0 en Microsoft Windows 11 Home Single Language 26H2
* Controlador docker seleccionado automáticamente. Otras opciones: virtualbox, ssh
* Using Docker Desktop driver with root privileges
* Starting "minikube" primary control-plane node in "minikube" cluster
* Preparando Kubernetes v1.37.0 en containerd 2.3.4...
* Configurando CNI CNI ...
* Verifying Kubernetes components...
* Complementos habilitados: storage-provisioner, default-storageclass
```

```text
$ kubectl cluster-info
Kubernetes control plane is running at https://127.0.0.1:12789
CoreDNS is running at https://127.0.0.1:12789/api/v1/namespaces/kube-system/services/kube-dns:dns/proxy

$ kubectl get nodes
NAME       STATUS   ROLES           AGE   VERSION
minikube   Ready    control-plane   37s   v1.37.0
```

---

## 1. Componentes del Control Plane (Paso 1)

```text
$ kubectl get pods -n kube-system -o wide
NAME                               READY   STATUS    RESTARTS   AGE   IP             NODE
coredns-559f6c778d-qhfv7           1/1     Running   0          28s   10.244.0.2     minikube
etcd-minikube                      1/1     Running   0          35s   192.168.49.2   minikube
kindnet-n77v8                      1/1     Running   0          28s   192.168.49.2   minikube
kube-apiserver-minikube            1/1     Running   0          35s   192.168.49.2   minikube
kube-controller-manager-minikube   1/1     Running   0          35s   192.168.49.2   minikube
kube-proxy-dvj26                   1/1     Running   0          28s   192.168.49.2   minikube
kube-scheduler-minikube            1/1     Running   0          33s   192.168.49.2   minikube
storage-provisioner                1/1     Running   0          32s   192.168.49.2   minikube
```

```text
$ kubectl get componentstatuses
Warning: v1 ComponentStatus is deprecated in v1.19+
NAME                 STATUS    MESSAGE   ERROR
scheduler            Healthy   ok
controller-manager   Healthy   ok
etcd-0               Healthy   ok
```

**Interpretación:**

| Componente | Rol | Estado |
|---|---|---|
| `etcd-minikube` | Base de datos clave-valor; fuente única de la verdad | Running 1/1 |
| `kube-apiserver-minikube` | Punto de entrada de todas las solicitudes (API REST) | Running 1/1 |
| `kube-scheduler-minikube` | Asigna Pods a nodos | Running 1/1 |
| `kube-controller-manager-minikube` | Reconcilia estado deseado vs. actual | Running 1/1 |
| `kube-proxy-dvj26` | Reglas de red de los Services en el nodo | Running 1/1 |
| `coredns-559f6c778d-qhfv7` | DNS interno del clúster | Running 1/1 |
| `kindnet-n77v8` | Plugin CNI que usa Minikube: da la red plana de Pods | Running 1/1 |
| `storage-provisioner` | Aprovisiona volúmenes en Minikube | Running 1/1 |

Los pods estáticos del Control Plane (`etcd`, `apiserver`, `scheduler`, `controller-manager`) usan la IP del nodo (`192.168.49.2`, `hostNetwork`). `coredns` recibe una IP del rango de Pods (`10.244.0.2`). `componentstatuses` está marcado como obsoleto desde v1.19, pero en v1.37 sigue respondiendo y reporta los tres componentes como `Healthy`.

---

## 2. Ciclo de vida de un Deployment (Paso 2)

Cambio en `demo-deployment.yaml`:

```diff
-          image: <tu-usuario-dockerhub>/catalog-service:1.0.0
+          image: zaredr/catalog-service:1.0.0
```

```text
$ kubectl apply -f demo-deployment.yaml
deployment.apps/core-demo-quarkus created
```

```text
$ kubectl get events --sort-by='.metadata.creationTimestamp' -n default
LAST SEEN   TYPE     REASON              OBJECT                                    MESSAGE
48s         Normal   Scheduled           pod/core-demo-quarkus-7c875fd6d7-r7w4l    Successfully assigned default/core-demo-quarkus-7c875fd6d7-r7w4l to minikube
48s         Normal   SuccessfulCreate    replicaset/core-demo-quarkus-7c875fd6d7   Created pod: core-demo-quarkus-7c875fd6d7-49j4m
48s         Normal   SuccessfulCreate    replicaset/core-demo-quarkus-7c875fd6d7   Created pod: core-demo-quarkus-7c875fd6d7-r7w4l
48s         Normal   ScalingReplicaSet   deployment/core-demo-quarkus              Scaled up replica set core-demo-quarkus-7c875fd6d7 from 0 to 2
48s         Normal   Scheduled           pod/core-demo-quarkus-7c875fd6d7-49j4m    Successfully assigned default/core-demo-quarkus-7c875fd6d7-49j4m to minikube
47s         Normal   Pulling             pod/core-demo-quarkus-7c875fd6d7-r7w4l    Pulling image "zaredr/catalog-service:1.0.0"
47s         Normal   Pulling             pod/core-demo-quarkus-7c875fd6d7-49j4m    Pulling image "zaredr/catalog-service:1.0.0"
4s          Normal   Started             pod/core-demo-quarkus-7c875fd6d7-r7w4l    Container started
4s          Normal   Created             pod/core-demo-quarkus-7c875fd6d7-r7w4l    Container created
4s          Normal   Pulled              pod/core-demo-quarkus-7c875fd6d7-r7w4l    Successfully pulled image "zaredr/catalog-service:1.0.0" in 43.639s (43.64s including waiting). Image size: 169358047 bytes.
0s          Normal   Started             pod/core-demo-quarkus-7c875fd6d7-49j4m    Container started
0s          Normal   Created             pod/core-demo-quarkus-7c875fd6d7-49j4m    Container created
0s          Normal   Pulled              pod/core-demo-quarkus-7c875fd6d7-49j4m    Successfully pulled image "zaredr/catalog-service:1.0.0" in 3.724s (47.358s including waiting). Image size: 169358047 bytes.
```

(Se omiten los eventos de arranque del nodo `node/minikube`: `Starting`, `NodeReady`, etc.)

**Secuencia observada:**

1. **API Server** recibe el manifiesto, lo valida y lo guarda en etcd.
2. **Deployment controller** crea el ReplicaSet `core-demo-quarkus-7c875fd6d7` y lo escala de 0 a 2 (`ScalingReplicaSet`).
3. **ReplicaSet controller** crea los 2 Pods (`SuccessfulCreate` × 2).
4. **Scheduler** asigna cada Pod al nodo `minikube` (`Scheduled` × 2).
5. **Kubelet** descarga la imagen (`Pulling` × 2). El primer Pod tardó 43.6 s; el segundo solo 3.7 s de descarga propia, porque esperó a la misma descarga (47.4 s "including waiting") y reutilizó las capas.
6. **Kubelet** crea e inicia el contenedor (`Created`, `Started`).

Es el modelo declarativo: se declararon 2 réplicas y los controladores reconciliaron hasta alcanzarlas.

---

## 3. IPs de los Pods y red plana (Paso 3)

```text
$ kubectl get pods -l app=core-demo -o custom-columns=NAME:.metadata.name,IP:.status.podIP,NODE:.spec.nodeName,STATUS:.status.phase
NAME                                 IP           NODE       STATUS
core-demo-quarkus-7c875fd6d7-49j4m   10.244.0.3   minikube   Running
core-demo-quarkus-7c875fd6d7-r7w4l   10.244.0.4   minikube   Running

Pod 1: core-demo-quarkus-7c875fd6d7-49j4m con IP 10.244.0.3
Pod 2: core-demo-quarkus-7c875fd6d7-r7w4l con IP 10.244.0.4
```

Cada Pod recibe una IP única del rango `10.244.0.0/16` asignada por la CNI.

---

## 4. Conectividad directa entre Pods (Paso 4)

```text
$ kubectl exec core-demo-quarkus-7c875fd6d7-r7w4l -- curl -s http://10.244.0.3:8080/health
{
    "status": "UP",
    "checks": [
        {
            "name": "catalog-database-check",
            "status": "UP"
        }
    ]
}
HTTP 200
```

El Pod 2 (`10.244.0.4`) llegó al Pod 1 (`10.244.0.3`) por su IP privada, sin Service, sin NAT y sin puertos publicados. `checks` incluye `catalog-database-check` porque la imagen es el `catalog-service` del Lab 1.3, que trae su propio `ReadinessHealthCheck`.

---

## 5. ReplicaSets y jerarquía de objetos (Paso 5)

```text
$ kubectl get replicasets -l app=core-demo
NAME                           DESIRED   CURRENT   READY   AGE
core-demo-quarkus-7c875fd6d7   2         2         2       59s
```

```text
$ kubectl describe replicaset core-demo-quarkus-7c875fd6d7
Name:           core-demo-quarkus-7c875fd6d7
Selector:       app=core-demo,pod-template-hash=7c875fd6d7
Annotations:    deployment.kubernetes.io/desired-replicas: 2
                deployment.kubernetes.io/max-replicas: 3
                deployment.kubernetes.io/revision: 1
Controlled By:  Deployment/core-demo-quarkus
Replicas:       2 current / 2 desired
Pods Status:    2 Running / 0 Waiting / 0 Succeeded / 0 Failed
  Containers:
   quarkus-app:
    Image:      zaredr/catalog-service:1.0.0
    Limits:     cpu: 250m, memory: 256Mi
    Requests:   cpu: 100m, memory: 128Mi
Events:
  Normal  SuccessfulCreate  59s   replicaset-controller  Created pod: core-demo-quarkus-7c875fd6d7-49j4m
  Normal  SuccessfulCreate  59s   replicaset-controller  Created pod: core-demo-quarkus-7c875fd6d7-r7w4l
```

```text
$ kubectl get deployment,replicaset,pods -l app=core-demo -o wide
NAME                                READY   UP-TO-DATE   AVAILABLE   AGE   CONTAINERS    IMAGES
deployment.apps/core-demo-quarkus   2/2     2            2           60s   quarkus-app   zaredr/catalog-service:1.0.0

NAME                                           DESIRED   CURRENT   READY   AGE
replicaset.apps/core-demo-quarkus-7c875fd6d7   2         2         2       60s

NAME                                     READY   STATUS    RESTARTS   AGE   IP           NODE
pod/core-demo-quarkus-7c875fd6d7-49j4m   1/1     Running   0          60s   10.244.0.3   minikube
pod/core-demo-quarkus-7c875fd6d7-r7w4l   1/1     Running   0          60s   10.244.0.4   minikube
```

**Jerarquía:**

```text
Deployment (core-demo-quarkus)
  └─ ReplicaSet (core-demo-quarkus-7c875fd6d7)      ← Controlled By: Deployment/core-demo-quarkus
     ├─ Pod (core-demo-quarkus-7c875fd6d7-49j4m)    10.244.0.3
     └─ Pod (core-demo-quarkus-7c875fd6d7-r7w4l)    10.244.0.4
```

El sufijo `7c875fd6d7` es el `pod-template-hash`. Liga los Pods con la plantilla del ReplicaSet que los creó.

---

## Checklist de evidencias

| # | Evidencia solicitada | Resultado |
|---|---|---|
| 1 | `kubectl get pods -n kube-system`: todos `Running` | ✅ 8/8 pods `Running`, `1/1` |
| 1 | `kubectl get componentstatuses`: todos sanos | ✅ scheduler, controller-manager, etcd-0 `Healthy` |
| 2 | Secuencia de eventos del Deployment | ✅ ScalingReplicaSet → SuccessfulCreate → Scheduled → Pulling → Pulled → Created → Started |
| 3 | IPs asignadas a los Pods | ✅ `10.244.0.3` y `10.244.0.4` |
| 3 | `curl` Pod 2 → Pod 1 por IP | ✅ `{"status":"UP",...}` HTTP 200 |
| 4 | Jerarquía Deployment → ReplicaSet → Pods | ✅ 1 Deployment, 1 ReplicaSet, 2 Pods |
