# Evidencia — Laboratorio 1.2: Resiliencia en `catalog-service`

**Servicio:** `catalog-service` (`proyecto-base-unidad-01`) con `@Timeout`, `@Retry`, `@CircuitBreaker` y `@Fallback`
**Archivo de resultados:** [`resilience-sample.txt`](../proyecto-base-unidad-01/catalog-service/resilience-sample.txt)
**Línea base de comparación:** [`availability-baseline.txt`](../proyecto-base-unidad-01/catalog-service/availability-baseline.txt) (ver [evidencia Lab 1.1](./evidencia-laboratorio-1-1.md))
**Script de análisis:** [`analyze-resilience.ps1`](../proyecto-base-unidad-01/catalog-service/analyze-resilience.ps1)
**Fecha de la medición:** 1 de diciembre de 2026, Windows 11, `mvnw.cmd quarkus:dev`

---

## 1. Implementación

Archivo: `src/main/java/com/ecom/catalog/CatalogResource.java`

| Paso | Cambio | Estado |
|---|---|---|
| 1 | Dependencia `quarkus-smallrye-fault-tolerance` en `pom.xml` | ✅ |
| 2.1 | Campos `ThreadLocal` `ATTEMPT_COUNT` y `SHOULD_FAIL_FIRST_ATTEMPTS` | ✅ |
| 2.2 | `@Timeout(800)` + `@Retry(maxRetries = 2, delay = 150)` | ✅ |
| 2.3 | `@Fallback(fallbackMethod = "getCatalogFallback")` + método `getCatalogFallback()` | ✅ |
| 2.4 | `@CircuitBreaker(requestVolumeThreshold = 10, failureRatio = 0.7, delay = 5000)` | ✅ |

No se agregó `@Bulkhead`, como indica la guía.

### Diff de `CatalogResource.java` (proyecto base → con patrones)

El "antes" es el `CatalogResource.java` original del proyecto base del curso; el "después" es el archivo actual del repositorio.

```diff
@@ -8,4 +8,8 @@ import jakarta.ws.rs.core.Response;
 import java.util.Random;
 import java.util.logging.Logger;
+import org.eclipse.microprofile.faulttolerance.Timeout;
+import org.eclipse.microprofile.faulttolerance.Retry;
+import org.eclipse.microprofile.faulttolerance.Fallback;
+import org.eclipse.microprofile.faulttolerance.CircuitBreaker;
 
 /**
@@ -20,4 +24,6 @@ public class CatalogResource {
     private static final Logger LOG = Logger.getLogger(CatalogResource.class.getName());
     private final Random random = new Random();
+    private static final ThreadLocal<Integer> ATTEMPT_COUNT = ThreadLocal.withInitial(() -> 0);
+    private static final ThreadLocal<Boolean> SHOULD_FAIL_FIRST_ATTEMPTS = ThreadLocal.withInitial(() -> false);
 
     /**
@@ -35,22 +41,51 @@ public class CatalogResource {
     @GET
     @Produces(MediaType.APPLICATION_JSON)
+    @Timeout(800)
+    @Retry(maxRetries = 2, delay = 150)
+    @CircuitBreaker(requestVolumeThreshold = 10, failureRatio = 0.7, delay = 5000)
+    @Fallback(fallbackMethod = "getCatalogFallback")
     public Response getProducts() throws InterruptedException {
-        int chance = random.nextInt(10);
+        try {
+            ATTEMPT_COUNT.set(ATTEMPT_COUNT.get() + 1);
+            int currentAttempt = ATTEMPT_COUNT.get();
 
-        // Simular latencia degradada en la base de datos (20% de probabilidad)
-        if (chance < 2) {
-            LOG.warning("Simulando latencia alta en consulta de catálogo...");
-            Thread.sleep(3000);
-        }
+            if (currentAttempt == 1) {
+                LOG.info("════════════════════════════════════════════════════════════");
+            }
+            LOG.info("[Intento " + currentAttempt + "/3] Consultando catálogo de productos...");
 
-        // Simular falla de conexión a la base de datos (30% de probabilidad)
-        if (chance >= 2 && chance < 5) {
-            LOG.severe("Falla de conexión a la base de datos primaria.");
-            throw new RuntimeException("Database connection timeout");
-        }
+            if (currentAttempt == 1) {
+                SHOULD_FAIL_FIRST_ATTEMPTS.set(random.nextInt(10) < 6);
+            }
+            boolean shouldFail = SHOULD_FAIL_FIRST_ATTEMPTS.get();
+
+            if (shouldFail && currentAttempt <= 3) {
+                if (currentAttempt == 1) {
+                    LOG.severe("[Intento " + currentAttempt + "/3] Falla de conexión a la base de datos primaria.");
+                    throw new RuntimeException("Database connection timeout");
+                } else if (currentAttempt == 2) {
+                    LOG.warning("[Intento " + currentAttempt + "/3] Simulando latencia alta en consulta de catálogo...");
+                    Thread.sleep(3000);  
+                } else if (currentAttempt == 3) {
+                    LOG.severe("[Intento " + currentAttempt + "/3] Falla de conexión después de reintentos.");
+                    throw new RuntimeException("Database connection timeout after retries");
+                }
+            }
 
-        // Respuesta exitosa (50% de probabilidad)
-        LOG.info("Catálogo retornado exitosamente desde la base de datos primaria.");
-        return Response.ok("{\"status\":\"SUCCESS\",\"data\":[\"Product A\",\"Product B\",\"Product C\"]}").build();
+            LOG.info("[Intento " + currentAttempt + "/3] Catálogo retornado exitosamente desde la base de datos primaria.");
+            ATTEMPT_COUNT.set(0);  
+            SHOULD_FAIL_FIRST_ATTEMPTS.set(false);
+            return Response.ok("{\"status\":\"SUCCESS\",\"data\":[\"Product A\",\"Product B\",\"Product C\"]}").build();
+            
+        } finally {
+            // Se mantiene vacío intencionalmente por el Fallback
+        }
+    }
+    public Response getCatalogFallback() {
+        int failedAttempts = ATTEMPT_COUNT.get();
+        LOG.info("Fallback activado: Se agotaron todos los " + failedAttempts + " intentos. Sirviendo datos desde caché.");
+        ATTEMPT_COUNT.set(0);  
+        SHOULD_FAIL_FIRST_ATTEMPTS.set(false);  
+        return Response.ok("{\"status\":\"DEGRADED_CACHE\",\"data\":[\"Cached Product A\",\"Cached Product B\"]}").build();
     }
```

Resumen: 1 archivo, 49 líneas agregadas y 14 eliminadas.

### Compilación (Paso 1)

```text
> .\mvnw.cmd test
[INFO] Building catalog-service 1.0.0
[INFO] Recompiling the module because of added or removed source files.
[INFO] Compiling 2 source files with javac [debug release 25] to target\classes
[INFO] --- surefire:3.2.5:test (default-test) @ catalog-service ---
[INFO] No tests to run.
[INFO] BUILD SUCCESS
[INFO] Total time:  9.529 s
[INFO] Finished at: 2026-12-01T23:50:32-06:00
```

El proyecto compila sin errores. El proyecto base no incluye pruebas unitarias, por eso surefire reporta `No tests to run`. Maven también muestra un aviso, sin efecto en la compilación: `quarkus-junit5` fue renombrado a `quarkus-junit`.

---

## 2. Resultados de `resilience-sample.txt`

```powershell
.\test-availability.ps1 -OutputFile "resilience-sample.txt"
```

| Métrica | Valor |
|---|---|
| Solicitudes totales | **200** |
| `SUCCESS` (HTTP 200) | **15** (7.5 %) |
| `DEGRADED_CACHE` (HTTP 200) | **185** (92.5 %) |
| HTTP 500 | **0** |
| **Disponibilidad** | **1.0000** |

### Distribución (S = SUCCESS, D = DEGRADED_CACHE)

```text
001-050  DDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDSDSDDDDDDDDDDDDDDDD
051-100  DDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDSSDSDSDDDDDD
101-150  DDDDDDDSSDSDDDDDDDDDDDDDDSDSDDDDDDDDDDDDDDDDDDDDDD
151-200  DDDDDDDDSDDSDDDDDDDDDDDDDDDDDSSDDDDDDDDDDDDDDDDDDD
```

Las rachas largas de `D` sin ninguna `S` son los periodos en que el **circuito está abierto (OPEN)**: el CircuitBreaker rechaza la solicitud sin ejecutar `getProducts()` y la manda directo al fallback. Los grupos de `S` (por ejemplo 089–094 o 180–181) muestran el circuito cerrado otra vez (CLOSED) tras una prueba HALF_OPEN exitosa.

---

## 3. Comparación (salida de `analyze-resilience.ps1`)

```text
╔════════════════════════════════════════════════════════════════╗
║         ANÁLISIS DE RESILIENCIA: Lab 1.1 vs Lab 1.2            ║
╚════════════════════════════════════════════════════════════════╝

📊 LÍNEA BASE (Lab 1.1 - SIN patrones)
─────────────────────────────────────────
Total solicitudes:        200
SUCCESS (HTTP 200):       133 (~66%)
Errores/No disponibles:   67 (~34%)
Disponibilidad:           0.665 (66%)

📊 CON PATRONES (Lab 1.2 - Completo: Timeout + Retry + Fallback + CircuitBreaker)
─────────────────────────────────────────────────────────────────────────────────
Total solicitudes:        200
SUCCESS (HTTP 200):       15 (~8%)
DEGRADED_CACHE (HTTP 200):185 (~92%)
Errores HTTP 500:         0
Disponibilidad:           1 (100%)

📈 COMPARACIÓN - MEJORA OBTENIDA
─────────────────────────────────────────
Disponibilidad mejorada:  0.335 (33.50%)
Errores eliminados:       ~100% (de ~34% a 0%)
HTTP 500 desaparecieron:  ✅ Completamente
Respuestas degradadas:    185 solicitudes salvadas por @Fallback

✅ CONCLUSIÓN
─────────────────────────────────────────
La implementación de patrones de resiliencia fue EXITOSA.
Disponibilidad alcanzada: ~100% (aceptable para mayoría de aplicaciones)
```

### Tabla comparativa

| Métrica | Lab 1.1 (línea base) | Lab 1.2 (con patrones) | Resultado |
|---|---|---|---|
| HTTP 200 `SUCCESS` | 133 (66.5 %) | 15 (7.5 %) | Baja (esperado: el circuito abierto corta el acceso a la BD) |
| HTTP 200 `DEGRADED_CACHE` | 0 | 185 (92.5 %) | Fallback activo |
| HTTP 500 | 67 (33.5 %) | **0** | Eliminados |
| Disponibilidad | 0.665 | **1.000** | +0.335 |
| Tiempo mediano (p50) | 0.005 s | 0.316 s | Sube |
| Tiempo promedio | 0.576 s | 0.369 s | Baja |
| Tiempo p95 | 3.009 s | 1.071 s | Baja ~3× |
| **Tiempo máximo** | **3.030 s** | **1.424 s** | Baja ~2× |
| Solicitudes > 2.5 s | 38 | **0** | Eliminadas |
| Ejecuciones de `getProducts()` (llamadas a la BD) | 200 | 81 | −60 % gracias al CircuitBreaker |

---

## 4. Comportamiento del CircuitBreaker (log de Quarkus)

Contadores del fallback registrados en el log (`Fallback activado: Se agotaron todos los N intentos`), cruzados con el `time_total` de cada solicitud:

| Contador | Veces | Tiempo promedio | Estado del circuito | Significado |
|---|---|---|---|---|
| — (`SUCCESS`) | 15 | 0.120 s | CLOSED | Respondió la BD primaria |
| 3 | 19 | 1.095 s | CLOSED | Los 3 intentos se ejecutaron y fallaron |
| 2 | 1 | 1.155 s | Transición | Fallaron 2 intentos y el circuito se abrió antes del tercero (solicitud 113) |
| 1 | 7 | 0.510 s | HALF_OPEN / transición | Un solo intento ejecutado, falló |
| 0 | **158** | 0.294 s | **OPEN** | El circuito rechazó la solicitud sin entrar al método |

Total: 15 + 19 + 1 + 7 + 158 = 200 solicitudes.

### Fases OPEN observadas

| Solicitudes | Duración en solicitudes | Hora (log) |
|---|---|---|
| 005–016 | 12 | 23:51:06 → 23:51:10 |
| 018–031 | 14 | 23:51:11 → 23:51:15 |
| 037–049 | 13 | 23:51:20 → 23:51:24 |
| 051–060 | 10 | 23:51:25 → 23:51:29 |
| 062–074 | 13 | 23:51:30 → 23:51:34 |
| 076–088 | 13 | 23:51:36 → 23:51:39 |
| 096–107 | 12 | 23:51:44 → 23:51:47 |
| 114–125 | 12 | 23:51:51 → 23:51:55 |
| 131–142 | 12 | 23:52:00 → 23:52:05 |
| 144–158 | 15 | 23:52:06 → 23:52:10 |
| 164–179 | 16 | 23:52:13 → 23:52:18 |
| 185–200 | 16 | 23:52:23 → 23:52:27 |

Cada fase dura ~4–5 s en el log (resolución de 1 s), coherente con `delay = 5000`. En total fueron 12 fases OPEN durante 83 s de prueba.

Secuencia completa por solicitud (S = éxito, 0–3 = contador del fallback):

```text
3331000000000000100000000000000S3S330000000000000100000000001000000000000010000000000000SS3S3S1000000000000SS3S32000000000000S3S330000000000001000000000000000S33S30000000000000000SS3330000000000000000
```

---

## 5. Respuestas a las preguntas del laboratorio

**¿Disminuyeron las respuestas HTTP 500 respecto a la línea base?**
Sí, desaparecieron por completo: de 67 (33.5 %) a **0**. Todas las fallas que antes llegaban al cliente ahora se convierten en `DEGRADED_CACHE` con HTTP 200.

**¿Qué porcentaje fue `SUCCESS` vs `DEGRADED_CACHE`?**
7.5 % `SUCCESS` (15) y 92.5 % `DEGRADED_CACHE` (185). Es algo menos que el 10–30 % de `SUCCESS` que menciona la guía, dentro de la variación aleatoria de la simulación. La proporción de éxitos es baja por dos razones:
- En el Lab 1.2, el 60 % de las solicitudes falla en todos sus intentos.
- Esas fallas superan muy seguido el umbral de 70 % del CircuitBreaker, y mientras el circuito está abierto ni siquiera se consulta la base de datos: solo 81 de las 200 solicitudes llegaron a ejecutar `getProducts()`.

El sistema privilegia **disponibilidad sobre frescura de los datos**.

**¿Mejoró la latencia respecto al Lab 1.1?**
Sí, en el peor caso:
- El máximo bajó de **3.030 s a 1.424 s** y el p95 de 3.009 s a 1.071 s.
- Ya no hay solicitudes de más de 2.5 s; antes eran 38 de 200.
- `@Timeout(800)` corta la espera de 3000 ms del intento 2.

La guía espera un máximo de 0.8–1.2 s. El peor caso observado (1.42 s) lo supera un poco porque una solicitud que agota los 3 intentos suma:
- los 800 ms del timeout,
- dos esperas de 150 ms (`delay`),
- el *jitter* por defecto de SmallRye (hasta 200 ms por reintento).

A cambio, la mediana subió de 5 ms a ~0.3 s: casi todas las respuestas pasan ahora por reintentos y fallback en lugar de responder de inmediato.

**¿Qué costo tiene el `Retry` en latencia y llamadas extra a la base de datos?**
- **Más llamadas a la BD.** Una solicitud que falla con el circuito cerrado ejecuta **3 llamadas** a la BD en lugar de 1. En esta muestra, las 19 solicitudes con contador 3 hicieron 57 llamadas, el triple de carga sobre una base de datos que ya está fallando.
- **Más latencia.** Esas solicitudes tardaron en promedio **1.1 s** antes de recibir el fallback, frente a 0.12 s de un `SUCCESS`.
- **Reintentos con el circuito abierto.** En SmallRye `@Retry` envuelve al `@CircuitBreaker` (orden: Fallback → Retry → CircuitBreaker → Timeout). Por eso, incluso con el circuito **abierto**, se reintenta 2 veces la llamada rechazada (sin tocar la BD) antes de ir al fallback. Las respuestas con contador 0 tardan en promedio **0.29 s** y no milisegundos.
- **Recomendación para producción:** usar *exponential backoff* con *jitter* y limitar los reintentos para no amplificar la carga durante una caída.

**¿En qué momento se abrió el circuito y cuánto duró la fase OPEN?**
Se abrió en la **solicitud 4**, apenas 1 segundo después de empezar. Como el CircuitBreaker está dentro del Retry, cuenta cada intento y no cada solicitud HTTP:
- Las solicitudes 1–3 fallaron sus 3 intentos (9 ejecuciones fallidas).
- El primer intento de la solicitud 4 completó la ventana de 10 con 100 % de fallas.
- Sus reintentos ya fueron rechazados, por eso esa solicitud registra contador 1.

Desde la 5 aparecen rachas de `Se agotaron todos los 0 intentos` sin ninguna línea `[Intento ...]` antes: el circuito está OPEN. Cada fase OPEN duró **~5 s** (10–16 solicitudes), según la tabla de la sección 4. Después hay una prueba HALF_OPEN. Si falla, el contador es 1 (solicitudes 17, 50, 61, 75, 95, 143) y el circuito vuelve a abrirse otros 5 s.

**¿Volvieron a funcionar los reintentos completos tras la recuperación (HALF_OPEN → CLOSED)?**
Sí:
- La solicitud 32 fue la primera prueba HALF_OPEN exitosa (`SUCCESS`) y cerró el circuito.
- Las solicitudes 33, 35 y 36 ya ejecutaron otra vez el bloque completo `[Intento 1/3] ... [Intento 2/3] ... [Intento 3/3]` (contador 3).
- Lo mismo se repite tras cada cierre, por ejemplo en las solicitudes 89–94, 108–112 y 159–163.

Como el 60 % de las solicitudes sigue fallando, el circuito se vuelve a abrir tras pocas solicitudes en estado CLOSED.

---

## 6. Conclusión

La combinación `Timeout + Retry + CircuitBreaker + Fallback` llevó la disponibilidad de **0.665 a 1.000** y eliminó los HTTP 500. También eliminó los bloqueos de 3 s: la latencia máxima bajó a ~1.4 s.

El precio:
- La mayoría de las respuestas son datos degradados de caché.
- El `Retry` agrega carga y algo de latencia media.

El CircuitBreaker limita ese costo: mientras la BD está fallando deja de enviarle solicitudes (81 ejecuciones en lugar de 200) y protege al sistema de fallas en cascada.
