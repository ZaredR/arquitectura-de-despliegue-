# Evidencia — Laboratorio 1.1: Línea base de disponibilidad

**Servicio:** `catalog-service` (`proyecto-base-unidad-01`), sin patrones de resiliencia
**Archivo de resultados:** [`availability-baseline.txt`](../proyecto-base-unidad-01/catalog-service/availability-baseline.txt)
**Script de medición:** [`test-availability.ps1`](../proyecto-base-unidad-01/catalog-service/test-availability.ps1) (Windows / PowerShell)
**Fecha de la medición:** 1 de diciembre de 2026, Windows 11, `mvnw.cmd quarkus:dev`

---

## 1. Resultados de `availability-baseline.txt`

Medición de 200 solicitudes consecutivas a `GET /v1/products`.

```powershell
.\test-availability.ps1 -OutputFile "availability-baseline.txt"
```

```text
Respuestas SUCCESS: 133
Respuestas HTTP 200: 133
Respuestas HTTP distintas de 200: 67
Solicitudes totales: 200
Disponibilidad observada: 0.665
```

| Métrica | Valor |
|---|---|
| Solicitudes totales | **200** |
| Respuestas `SUCCESS` (HTTP 200) | **133** (66.5 %) |
| Respuestas de error (HTTP 500) | **67** (33.5 %) |
| Respuestas `DEGRADED_CACHE` | 0 (todavía no existe `@Fallback`) |
| **Disponibilidad observada** | **0.6650** |

El valor queda dentro del rango esperado por la guía (0.60–0.75). Las proporciones se acercan a la simulación del código: 30 % de fallas de BD (se observó 33.5 %) y 20 % de latencia alta (se observó 19 %).

### Formato del archivo

Cada línea tiene número de solicitud, código HTTP, `time_total` en segundos y cuerpo de la respuesta:

```text
001 200 3.027034 {"status":"SUCCESS","data":["Product A","Product B","Product C"]}
002 200 0.007706 {"status":"SUCCESS","data":["Product A","Product B","Product C"]}
...
006 500 0.016552  500 - Internal Server Error ---------------------------  Details: 	Error id ..., java.lang.RuntimeException: Database connection timeout ...
```

### Tipo de error

Los 67 errores son la misma excepción simulada:

```text
500 - Internal Server Error
java.lang.RuntimeException: Database connection timeout
    at com.ecom.catalog.CatalogResource.getProducts(CatalogResource.java:49)
```

Todas las fallas corresponden a la simulación de **caída de la conexión a la base de datos primaria**: rama `chance >= 2 && chance < 5`, 30 % de probabilidad.

### Distribución de las respuestas (S = SUCCESS, E = error 500)

```text
001-050  SSSSSEESSSSESESESSESSESESESESESEESSSEESESSSSSSSSSS
051-100  SEESESSSSSSSSESSEESSESSSESSEESESSEEEESSSSSSSSSSSSE
101-150  EESSSSESEESSSSESEESSEESSSESSESSSSSSEESEESESSEEESSS
151-200  SSEESSSSESSSSSSSESESEESESSEEESSSSSSSESESSSSEESSSSS
```

Los errores aparecen dispersos y en ráfagas cortas: 4 seguidos en 084–087 y 3 seguidos en 100–102, 145–147 y 177–179. Sin reintentos ni fallback, **cada falla llega directamente al cliente**.

> **Nota sobre el script.** La primera versión de `test-availability.ps1` pasaba a curl el formato `"%%{http_code} %%{time_total}"`. PowerShell no usa `%%` como escape, así que curl recibía el texto literal y el archivo guardaba `%{http_code} %{time_total}` en lugar del código y el tiempo. Se corrigió a `'%{http_code} %{time_total}'` y la medición de este documento ya se hizo con el script corregido.
>
> Para medir la línea base se usó el `CatalogResource.java` original del proyecto base, tomado del repositorio del curso, en una copia temporal del proyecto. El código del repositorio ya tiene los patrones del Lab 1.2 y no se modificó.

---

## 2. Estado de los health checks

Endpoints expuestos por Quarkus SmallRye Health (`application.properties`), consultados con `curl.exe -i`:

| Endpoint | Propósito | Respuesta observada | HTTP |
|---|---|---|---|
| `/health` | Estado general | `{"status":"UP","checks":[{"name":"catalog-database-check","status":"UP"}]}` | 200 |
| `/ready` | Readiness: ¿puede recibir tráfico? | `{"status":"UP","checks":[{"name":"catalog-database-check","status":"UP"}]}` | 200 |
| `/ready` *(caso DOWN)* | Readiness falla de forma simulada | `{"status":"DOWN","checks":[{"name":"catalog-database-check","status":"DOWN"}]}` | **503** |
| `/live` | Liveness: ¿el proceso está vivo? | `{"status":"UP","checks":[]}` | 200 |

```text
HTTP/1.1 503 Service Unavailable
content-type: application/json; charset=UTF-8

{
    "status": "DOWN",
    "checks": [
        {
            "name": "catalog-database-check",
            "status": "DOWN"
        }
    ]
}
```

- `/ready` usa `ReadinessHealthCheck`, que simula 95 % de disponibilidad del clúster de base de datos. En una muestra de 60 consultas respondió 54 veces `UP` (200) y 6 veces `DOWN` (503). Es un 10 %; con tan pocas consultas es una variación normal de la simulación.
- `/live` no tiene checks personalizados: solo confirma que el proceso responde.
- En el Laboratorio 1.3, Kubernetes consulta estos mismos endpoints con `readinessProbe` y `livenessProbe`.

---

## 3. Latencia (columna `time_total`)

| Métrica | Valor |
|---|---|
| Tiempo mínimo | 0.002 s |
| Tiempo mediano (p50) | 0.005 s |
| Tiempo promedio | 0.576 s |
| Tiempo p95 | 3.009 s |
| **Tiempo máximo** | **3.030 s** |
| Solicitudes > 2.5 s | **38 (19 %)** |
| Promedio de las respuestas HTTP 500 | 0.006 s |

La distribución es bimodal: la mayoría de las respuestas tarda milisegundos, pero 38 de 200 quedaron **bloqueadas ~3 segundos** por la latencia simulada. Esas solicitudes lentas pesan tanto que el promedio (0.58 s) es más de 100 veces la mediana.

Las 38 solicitudes lentas terminaron en HTTP 200 `SUCCESS`: en el código base la latencia de 3000 ms no produce error, el cliente simplemente espera. Los HTTP 500, en cambio, son rápidos (~6 ms).

---

## 4. Interpretación

**Errores.** Sin patrones de resiliencia, la disponibilidad observada fue **66.5 %**: una de cada tres solicitudes terminó en HTTP 500. Todas las fallas son la misma excepción de conexión a BD, que se propaga sin control hasta el cliente: no hay reintento, no hay respuesta alternativa y el cliente recibe el stack trace completo.

**Latencia.** El 19 % de las solicitudes tarda ~3 s porque el servicio espera indefinidamente a una base de datos congestionada. No hay límite de tiempo, así que el hilo y el cliente quedan bloqueados. En un evento de ventas masivas esto agota los hilos del servidor y provoca fallas en cascada.

**Confiabilidad vs. disponibilidad.** El servicio está *accesible* (siempre responde algo), pero no es *confiable*: más de la mitad de las respuestas son un error (33.5 %) o llegan demasiado tarde (19 %).

**Conclusión.** Esta línea base (0.665 de disponibilidad, picos de 3 s) es la referencia contra la que se compara el Laboratorio 1.2. Allí `@Timeout`, `@Retry`, `@Fallback` y `@CircuitBreaker` deben eliminar los HTTP 500 y recortar la latencia máxima.
