# Guía de defensa individual — Grupo 2 (DoorDash)

Uso interno del equipo (no se entrega). El enunciado del D4 advierte que **cada integrante será interrogado individualmente sobre cualquier parte del proyecto**. Esta guía reúne las preguntas más probables, una respuesta corta y defendible, y dónde está la evidencia. Las respuestas están en español para estudiarlas; en la sustentación conviene usar los términos técnicos en inglés tal como aparecen en los documentos.

**Cómo usarla:** cada integrante estudia todo, y en el ensayo 2 responde las preguntas de una sección que *no* presentó. Si una respuesta no se puede justificar con un número o un archivo del repositorio, todavía no está lista.

---

## A. Requisitos y modelo de carga (D1)

**1. ¿Por qué DoorDash es un problema difícil de sistemas distribuidos?**
Cada orden es una máquina de estados de unos 40 minutos que mueven cuatro partes (consumidor, procesador de pagos, comercio y Dasher). Además, la demanda es muy pico (la cena trae 2.9× el promedio), la telemetría domina las escrituras (73 % de las peticiones) y hay sistemas externos con límites, como el POS a ≈ 300 req/min. → Informe final §2.1.

**2. ¿De dónde salen las 75 000 órdenes/hora?**
De la Ley de Little, L = λW. Con 50 000 órdenes concurrentes (dato del enunciado) y W = 40 min: λ = 50 000 / (40/60 h) = 75 000 órdenes/h. → D1 §5.

**3. ¿Y los 51.6 M req/h en pico?**
Salen de multiplicar las órdenes por la "huella" de peticiones de cada orden (navegación, checkout, tracking, acciones del comercio y del Dasher) y sumar los reportes GPS: 50 000 Dashers × 1 reporte cada 5 s = 36 M/h. La parte transaccional son 15.6 M. → D1 §5.2.

**4. ¿Qué significa 99.9 % en minutos?**
0.1 % de un mes de 730 h, es decir 43.8 min/mes de caída permitida en la ruta de pedido. → NFR-11.

**5. ¿Qué es RPO = 0 y para qué datos aplica?**
Que no se pierde ningún dato ya confirmado al actor. Aplica a órdenes y pagos (NFR-12). Para cachés y posiciones GPS se acepta pérdida, porque se reconstruyen.

**6. ¿Qué es consistente fuerte y qué es eventual?**
Son fuertes los pagos, la creación de la orden y la asignación de Dasher (sin doble cobro y sin una orden asignada a dos Dashers). Es eventual el estado de la orden en las vistas, que debe converger en ≤ 5 s. → NFR-13.

**7. ¿Por qué cuatro regiones?**
Por latencia (< 80 ms, NFR-18), por cubrir el este y el oeste de Norteamérica más Latinoamérica, y por residencia de datos: Canadá y la Ley 1581/2012 en Colombia (NFR-19).

## B. Arquitectura de software (D2 + revisiones D4)

**8. ¿Por qué microservicios y no un monolito?**
Por las distintas necesidades de escalado (Location hace 10 000 escrituras/s y Payment 83 req/s), por el aislamiento de fallas (Notification puede caerse sin parar las órdenes) y por la consistencia diferente para dinero y para telemetría. → ADR-01.

**9. ¿Qué servicio es el "dueño" de la orden?**
S-06 Order es el único escritor de la máquina de estados. Los demás emiten *hechos* (eventos) y S-06 decide la transición.

**10. ¿Cuáles son las llamadas síncronas del checkout y por qué solo esas?**
Son C3 ValidateCart (50 ms), C4 QuoteWindow (100 ms) y C5 Authorize (1 s, con timeout de 2 s). El consumidor necesita la respuesta en el momento; todo lo demás (comercio, dispatch, notificaciones) va por eventos para no sumar latencia ni acoplar la disponibilidad. → ADR-02.

**11. ¿Qué es una saga y por qué orquestada?**
Es una secuencia de transacciones locales con compensaciones, en lugar de 2PC. La orquesta S-06: crear → autorizar → transmitir → confirmar → despachar. Si el comercio rechaza, S-06 anula el pago (void), cancela y notifica. Se eligió orquestada porque el flujo del dinero queda explícito en un solo lugar. → ADR-03.

**12. ¿Qué problema resuelve el outbox?**
El "dual write": escribir en la base de datos y publicar en el broker no es atómico. Con el outbox, el evento se guarda en la misma transacción que la orden y luego se publica. → ADR-05.

**13. ¿Qué cambió del outbox en el D4?**
El test *crash after commit* mostró que, si la función muere entre el commit y la publicación, el evento queda varado. Ahora la función publica inmediatamente y, además, un relay programado cada minuto (con `FOR UPDATE SKIP LOCKED`) publica lo pendiente, y hay una alarma sobre el backlog. → ADR-13, hallazgo F1.

**14. ¿Qué es la clave de idempotencia y cómo se usa?**
Es una cabecera `Idempotency-Key` obligatoria en checkout, cancelación y reembolso. El id de la orden es `uuid5(key)` y el *payment intent* también se deriva de la clave. Si se repite la misma clave con el mismo body, se devuelve la misma orden (`idempotent-replay: true`); con otro body, se responde 409. → ADR-12.

**15. ¿Por qué los ids deterministas son "el mecanismo de resiliencia más barato"?**
Porque vuelven inofensivos todos los reintentos, reentregas, reenvíos del relay y redrives de la DLQ: lo repetido produce el mismo id y se descarta. → F6.

**16. ¿Qué significa que un consumidor sea "state-machine safe"?**
Que solo aplica una transición desde un estado permitido, ignora eventos viejos y acepta estados intermedios implícitos (por ejemplo, un `Accepted` que llega antes que `Transmitted`). Los tests entregan eventos duplicados e invertidos a propósito. → F3.

**17. ¿Qué es CQRS aquí?**
Search (OpenSearch) y Tracking (vista en DynamoDB) son modelos de lectura alimentados por eventos, de modo que el 90 % de lecturas no toca las bases de escritura. → ADR-06.

**18. ¿Cómo se evita asignar una orden a dos Dashers?**
Con una escritura condicional (compare-and-set) sobre la versión de la asignación en S-11 y con `ReserveDasher`, que solo funciona si el Dasher sigue IDLE en la versión esperada (S-09).

**19. ¿Qué es el "orphan-authorization sweeper"?**
Es un proceso de S-07 que anula autorizaciones sin orden confirmada después de 15 minutos. Cubre la ventana en que se autoriza el pago y luego falla el commit. → F2.

## C. Arquitectura cloud (D3 + revisiones D4)

**20. ¿Qué hay en una celda regional?**
Tres AZ con: API Gateway → ALB/NLB → ECS Fargate (15 servicios); RDS PostgreSQL Multi-AZ con RDS Proxy; DynamoDB; ElastiCache; OpenSearch con 3 nodos; MSK; SQS/SNS; EventBridge. Subredes públicas, privadas de aplicación y privadas de datos. → Informe §5.2.

**21. ¿Por qué ECS Fargate en producción y Lambda en el prototipo?**
Producción tiene utilización alta y estable y conexiones largas (WebSocket, dispatch), así que conviene Fargate. El Learner Lab no permite crear roles, tiene sesiones cortas y poco presupuesto, así que el slice usa Lambda. El código del dominio es independiente del runtime. → ADR-11.

**22. ¿Cómo se dimensionó el cómputo?**
D3: `N = max(piso, ⌈carga ÷ (capacidad × 0.7)⌉)` por región. Final: `k` tareas en *cada* AZ, con `k = max(1, ⌈carga regional ÷ (2 × capacidad × 0.9)⌉)`. Así, al perder una AZ, las dos que quedan trabajan a ≤ 90 %. → ADR-15, `final_model.py`.

**23. ¿Qué es estabilidad estática y por qué importa?**
Es tener ya desplegada la capacidad necesaria para absorber una falla sin depender del autoescalado, que es justo lo que falla durante un evento de AZ. Con el diseño del D3, 7 servicios core quedaban con ρ entre 1.00 y 1.20 (saturados) tras perder una AZ en pico; con el diseño final el peor es 0.90 (S-10) y en la ruta de checkout 0.806.

**24. Cuántas tareas Fargate hay al final?**
164 en promedio y 210 en pico; a 20×, 960 y 2 342. En el D3 eran 118/164 y 818/2 060.

**25. ¿Qué no escala solo agregando tareas a 20×?**
El escritor único de RDS (se resuelve con sharding por `order_id`/`intent_id`, de 24 a 96 clusters), los límites de conexiones (RDS Proxy), las claves calientes en DynamoDB (*salting*) y las cuotas de broker y red.

**26. ¿Cómo es la red?**
VPC `10.10.0.0/16` en us-east-1 (10.20, 10.30 y 10.40 en las otras regiones), con tres capas de subred en 3 AZ. Un NAT por AZ (12 en total), endpoints de VPC para servicios AWS, security groups encadenados edge → app → datos y NACL como guarda gruesa.

**27. ¿Por qué el health check pasó de 10 s × 2 a 5 s × 2 sobre `/live`?**
Para detectar en 10 s en lugar de 20 s. Es barato porque `/live` no consulta dependencias. → ADR-16.

**28. ¿Cómo se protege la seguridad?**
Cognito → JWT de plataforma → Lambda authorizer en API Gateway; un rol IAM por servicio (mínimo privilegio); Secrets Manager con rotación; KMS en reposo y TLS 1.2+ en tránsito; WAF; GuardDuty; CloudTrail y Config. Los datos de tarjeta nunca entran (los tokeniza el procesador).

**29. Modelo de responsabilidad compartida: ¿qué nos toca a nosotros?**
AWS se encarga de la seguridad *de* la nube (hardware, hipervisor, servicios gestionados). A nosotros nos toca la seguridad *en* la nube: IAM, security groups, cifrado, configuración de los servicios, código, datos y parches de nuestras imágenes.

## D. Prototipo

**30. ¿Por qué se eligió el flujo de "place order"?**
Porque mueve dinero (FR-07), tiene las reglas de consistencia más estrictas (NFR-13), exige RPO 0 (NFR-12) y el objetivo de latencia de checkout (NFR-07), y arranca la saga de la que dependen todos los demás dominios.

**31. Recorre una orden por el slice.**
POST `/v1/orders` con `Idempotency-Key` → API Gateway → Lambda `order-api` → una transacción en PostgreSQL (clave, orden, ítems, historial y outbox) → publicación en SQS `merchant-orders` → Lambda `merchant-worker` → put condicional en DynamoDB → mensaje a SQS `order-inbox` → Lambda `order-events` → `CONFIRMED` (o `CANCELLED` con VOID) → GET `/v1/orders/{id}`.

**32. ¿Por qué Terraform y no CloudFormation o CDK?**
CDK necesita crear roles en el *bootstrap* y el Learner Lab solo deja usar `LabRole`. Terraform reutiliza `LabRole` y corre en CloudShell. El enunciado acepta Terraform o CloudFormation.

**33. ¿Por qué la Lambda `merchant-worker` está fuera de la VPC?**
Porque no necesita llegar a RDS. Así no consume ENI ni endpoints. Solo las funciones que hablan con RDS van dentro de la VPC.

**34. ¿Por qué no hay NAT en el prototipo?**
Por costo. SQS se alcanza por un *interface endpoint* y DynamoDB lo usa el worker, que está fuera de la VPC.

**35. ¿Qué devuelve la API si la base de datos está caída?**
`503` con `retry-after: 5` y el mensaje de que no se creó ninguna orden y se puede reintentar con la misma clave. Nunca se encola ni se descarta en silencio. → ADR-14.

**36. ¿Por qué se verifica la base de datos antes de autorizar el pago?**
Para no dejar retenciones en la tarjeta del cliente por órdenes que no se van a poder guardar. → F2.

**37. ¿Qué prueban los 10 tests?**
Creación y publicación; replay idempotente y conflicto 409; validación y rechazo del pago (sin orden); crash después del commit (sin intents duplicados); flujo asíncrono con eventos duplicados e invertidos; compensación por rechazo del comercio; fallo parcial de batch; BD caída (503, liveness sigue en 200); health; verificación admin. Corren con PostgreSQL 16 real y moto. → `prototype/tests`.

**38. ¿Cuánto cuesta y cómo se limpia?**
Unos $0.04–0.05/h (RDS `db.t3.micro` más los endpoints). `teardown.sh` destruye todo y `run_all.sh` lo llama al final.

**39. ¿Qué es "partial batch failure"?**
Que la Lambda devuelve a SQS solo los mensajes que fallaron del lote, no todo el lote. Tras 5 recepciones el mensaje va a la DLQ, se corrige el problema y se hace redrive con `start-message-move-task`. → ADR-18.

**40. ¿Qué limitaciones tiene el slice?**
Usa Lambda y no Fargate; la base de datos es Single-AZ; no se puede apagar una AZ; los colaboradores C3, C4 y C5 son stubs; no cubre la logística (dispatch y tracking); y la campaña de evidencia corrió en el emulador Floci, no en AWS. → Informe §13.1.

**40a. ¿Dónde corrieron el prototipo? ¿Qué es Floci?**
En **Floci 2.6.0**, un emulador de AWS de código abierto (licencia MIT) que escucha en `localhost:4566`. Ejecuta **cada Lambda como un contenedor Docker real** y la instancia RDS como **un contenedor PostgreSQL 16 real** con almacenamiento persistente, y emula API Gateway v2, SQS (mappings, visibilidad, DLQ, redrive), DynamoDB, EventBridge y CloudWatch. Se usó **el mismo Terraform** cambiando solo el endpoint del provider (variable `aws_endpoint`) y los mismos scripts (`floci/run_floci.sh`). La evidencia está en `delivery_4/evidence/floci/`. La campaña se corrió **dos veces** el 3 de diciembre: primero en un sandbox Linux (imágenes construidas localmente, TLS activo; de ahí sale F9, archivada en `run1_linux/`) y luego en un **portátil con Windows 11 y Docker Desktop**, con las imágenes estándar y Terraform 1.17. Los reportes usan la segunda corrida. En Windows aparecieron dos defectos de portabilidad en los scripts de evidencia (Git Bash reescribía la ruta `/aws/lambda/…` y el payload de verificación pasaba el límite de 32 KB de la línea de comandos); ambos se corrigieron y por eso B y C se ejecutaron dos veces.

**40b. ¿Entonces los números del emulador valen como números de AWS?**
No, y hay que decirlo así. Floci valida **comportamiento**: códigos de estado, timeouts, reentregas, DLQ y redrive, y la integridad de los datos (0 órdenes perdidas, 0 cobros dobles). **No** reproduce la latencia de AWS, las AZ físicas, el failover Multi-AZ ni RDS Proxy. Por eso los ≈ 40 s de failover, los 60–120 s sin Proxy y las p95 de 1.20–1.54 s siguen siendo **estimaciones del modelo**. Los mismos scripts corren sin cambios en el Learner Lab con `run_all.sh`.

**40c. ¿Qué resultados dio la corrida en Floci?**
Demo completo: 201, replay, 409, 402 sin orden, `CONFIRMED` en 7.2 s y `CANCELLED` + VOID en 3.7 s. Carga: 300 checkouts con 8 clientes, **0 errores**, p50 178 ms / p95 248 ms; la p99 de 4.57 s son *cold starts* (entornos nuevos al subir la concurrencia; sin ellos p95 = 221 ms). Escenario A: 25 fallos (22 × 500 y 3 timeouts), **25/25 recuperados**; DLQ con 5 recepciones y redrive en ≤ 20 s; backlog drenado en 55 s. Escenario B: 4 × 503 en 2 s, 4/4 recuperados. Escenario C (reboot + partición de 180 s): **347 × 503 durante 178.2 s, 347/347 recuperados** con la misma clave. En total **4 310 órdenes, 0 perdidas, 0 intents duplicados**.

**40d. ¿Cómo simularon la partición de red y la caída de AZ si Floci no tiene AZ?**
Floci no aplica los security groups, así que la partición del Escenario C se reprodujo con `docker pause` del contenedor de la base de datos: las conexiones TCP quedan colgadas igual que en una ruta bloqueada. En el Escenario B, mover las Lambdas a una subred es solo de plano de control en el emulador; lo que sí se mide es el reboot de la base de datos (Floci recrea el contenedor sobre el mismo almacenamiento).

**40e. ¿Qué cambió en el código por la simulación?**
Tres hallazgos nuevos: **F9** — la mitad de los mensajes de la cola del comercio eran eventos que el worker ignora (`OrderConfirmed`/`OrderCancelled`); ahora el outbox enruta por tipo: `OrderCreated` a `merchant-orders` y los eventos terminales a una nueva cola `order-events` (sustituto del tópico `order.events` del D3). **F10** — después de un pico, el tiempo de convergencia es backlog ÷ throughput del consumidor; hay que dimensionar la concurrencia del consumidor para el pico y cada timeout debe ser menor que el de quien llama por más que un cold start. **F11** — en la primera corrida solo dispararon las alarmas basadas en SQS; se añadió en Terraform un *log metric filter* sobre `database_unavailable` con su alarma, y en la segunda corrida pasó a `ALARM` en todos los drills de base de datos (4 transiciones), mientras la alarma basada en métricas EMF siguió en `OK`.

## E. Resiliencia

**41. Escenario A: ¿cómo se detecta y cuánto tarda?**
El ALB llama a `/live` cada 5 s y con 2 fallos marca el target (≤ 10 s). ECS reemplaza la tarea en ≈ 1.5–2 min. Durante la ventana fallan ≈ 31 checkouts (9.4/s ÷ 3 tareas × 10 s), que se reintentan sin pérdida.

**42. ¿Por qué se pierden 0 datos en A?**
Lo no confirmado se revierte; lo confirmado se recupera con el reintento idempotente y el relay publica su evento; los mensajes que tenía un worker muerto reaparecen tras el *visibility timeout*.

**43. Escenario B: ¿qué falla automáticamente y qué requiere acción manual?**
Son automáticos el ALB, la promoción del standby de RDS, Redis, MSK y el relanzamiento de tareas en ECS. Lo único manual es decidir un *zonal shift* (ARC) si la falla es "gris", es decir, si la AZ funciona a medias.

**44. ¿Hay riesgo de split-brain al volver la AZ?**
No en los datos críticos: RDS tiene un solo endpoint escritor (el Proxy lo sigue), MSK tiene deshabilitada la elección de líder no limpia, la asignación en Dispatch usa versión condicional y el Redis que vuelve lo hace como réplica (es solo caché).

**45. RPO por almacén en B.**
RDS Multi-AZ 0 (replicación síncrona); DynamoDB, S3, SQS y Timestream 0 (son regionales); MSK 0 con `acks=all`; ElastiCache ≈ 1 s (caché, se reconstruye).

**46. Escenario C: ¿por qué no se usa el health check para detectar la caída de la BD?**
Porque marcaría todas las tareas como no sanas al mismo tiempo y convertiría una caída de escrituras en una caída total (las lecturas también fallarían). Se usan *circuit breakers* por dependencia. → ADR-16, F4.

**47. ¿Cuánto tarda el failover de RDS y qué hace RDS Proxy?**
Multi-AZ tarda típicamente 60–120 s. El Proxy mantiene las conexiones de la aplicación y enruta al nuevo primario sin depender del caché DNS; AWS indica hasta un 66 % menos de tiempo, ≈ 40 s.

**48. ¿Qué sigue funcionando durante C?**
Navegación y búsqueda, tracking y estado (vista S-13), flujos de Dasher y dispatch (DynamoDB), notificaciones encoladas e historial desde la réplica de lectura. Lo que falla es crear y cancelar órdenes.

**49. ¿Por qué no encolar los checkouts cuando la BD está caída?**
Porque se "aceptarían" órdenes sin que el pago ni el estado de la saga sean durables, y el usuario recibiría fallas tarde. Rechazar con 503 y reintentar con la misma clave es explícito, acotado y sin pérdida. → ADR-14.

**50. ¿Cómo se simula B en el lab si no se puede apagar una AZ?**
Se mueven todas las funciones de la VPC a la subred de la AZ sobreviviente mientras corre el probe, se saca la BD de la AZ (failover forzado si es Multi-AZ, reboot si no) y luego se rebalancea. → `chaos/scenario_b.sh`.

**51. ¿Por qué el drill C revoca la regla del security group además de reiniciar?**
Los security groups son *stateful*: revocar la regla no corta las conexiones ya establecidas. El reboot las corta y la regla revocada mantiene la partición durante 2–5 min.

**52. Explica el presupuesto de error.**
Cada modo se mide en minutos equivalentes de caída total por mes, ponderando los eventos regionales por la participación de tráfico (0.25 en promedio):
- A: 10 s × 1/3 × 0.30 × 10 ≈ 0.2 min.
- B: 2 min × 0.25 ÷ 3 ≈ 0.17 min.
- C: 24 failovers × 40 s × 0.25 ≈ 4 min.

Total ≈ 4.4 de 43.8 (10 %). El diseño del D3 daba ≈ 17.8 (41 %). Las frecuencias son supuestos del equipo.

**53. ¿Por qué Multi-AZ es "obligatorio" y no opcional?**
Porque con Single-AZ una falla de host o de AZ obliga a reemplazar la instancia o a restaurar con PITR (decenas de minutos y RPO de hasta 5 min). Eso viola el RPO 0 y agota el presupuesto con uno o dos eventos al mes.

**54. ¿Por qué no Aurora?**
Fallaría más rápido, pero cuesta ≈ 20 % más por instancia y exige migrar 24–96 clusters, para ganar 2–3 min/mes que el SLA no necesita hoy. Se reevalúa con el sharding a 20×. → ADR-17.

## F. Análisis cuantitativo y costos

**55. ¿Cómo se estimó la p95 del checkout?**
p95 = 1 000 ms de Authorize (externo, no depende de la carga) + 200 ms × (1 − 0.475)/(1 − ρ), donde ρ es la utilización máxima en la ruta de checkout. Sumar p95 por salto es conservador, así que son cotas superiores.

**56. Resultados de la tabla final.**
Normal 1.20 s, pico 1.23 s, 20× promedio 1.26 s y 20× pico 1.26 s. En la falla A, 1.48 s; en la falla B, 1.54 s (la única por encima del objetivo, unos ≈ 5 min en una región). En la falla C no aplica: se responde 503 y el reintento tiene éxito en ≈ 40–50 s.

**57. Costo final y desglose.**
$67 437/mes inicial y $1 121 644/mes a 20×. Bases de datos ≈ 47 %, monitoreo ≈ 18 %, mensajería ≈ 13 %. Precios on-demand de us-east-1 con 730 h/mes, citados con fecha.

**58. ¿Cuánto cuesta la resiliencia?**
Lo agregado en el D4 suma +$2 636 (+4.1 %) inicial y +$15 810 (+1.4 %) a 20×:
- estabilidad estática: 1 523;
- RDS Proxy: 526;
- tercer nodo de OpenSearch: 374;
- canary y alarmas: 214.

Aparte, Multi-AZ (que viene del D3) cuesta $3 084 / $49 336.

**59. ¿Cuál es la mejora con mejor relación costo/beneficio?**
RDS Proxy: cuesta $526/mes y ahorra ≈ 8 min/mes de presupuesto (C pasa de 12 a 4 min).

**60. ¿Qué error se corrigió en los costos del D4?**
La fila de cómputo final decía $6 341 / $54 988, pero el modelo da $6 395 / $56 554 (4 872 + 1 523; 49 740 + 6 814). Los totales sí estaban bien. Se detectó al regenerar todo con `final_model.py` (F8).

**61. ¿Cómo optimizarías el costo sin tocar la resiliencia?**
Con Savings Plans para la base estable de Fargate y RDS, muestreando los puntos GPS antes de persistirlos, moviendo las trazas frías a Glacier antes y usando S3 Intelligent-Tiering para analytics.

## G. Proceso, lecciones y preguntas "trampa"

**62. ¿Qué aprendieron que no se veía en los documentos?**
Los hallazgos F1–F8 del prototipo y F9–F11 de correrlo en el emulador. Los más importantes son el outbox sin relay, las autorizaciones huérfanas, los eventos invertidos, los health checks en cascada y que dos tareas por región no son alta disponibilidad en 3 AZ.

**63. ¿Qué harían distinto?**
Definir el contrato de reintentos e idempotencia en el D2, dimensionar por AZ desde el D3, especificar el comportamiento ante fallas por endpoint y construir el prototipo antes.

**64. ¿El prototipo demuestra que el sistema completo soporta 51.6 M req/h?**
No. El slice valida la *lógica* y los *contratos* (transacción, outbox, idempotencia, manejo de fallas) desplegados con su Terraform en el emulador Floci. La capacidad a escala es un *análisis* del modelo, con supuestos de capacidad por tarea que hay que medir en Fargate. Hay que decirlo con honestidad: es una limitación documentada.

**65. Si el profesor pregunta "¿y si se cae toda la región?"**
Route 53 deja de enrutar a esa región por health checks y las otras tres siguen activas (activo-activo). El objetivo es RTO ≤ 15 min (NFR-12). El D3 fija para la conmutación regional un RTO ≤ 15 min con un RPO de replicación de eventos de unos pocos segundos (la replicación entre regiones es asíncrona: archivo de eventos en S3 con CRR y copias de AWS Backup). Es el único caso en que el RPO no es 0, y es un evento mucho más raro que A, B o C. Ojo: esta parte es diseño, no se probó en el lab.

**66. ¿Qué es IaaS / PaaS / SaaS en su solución?**
- IaaS: VPC, subredes, NAT.
- PaaS / servicios gestionados: Fargate, Lambda, RDS, DynamoDB, SQS, MSK, OpenSearch.
- SaaS: lo que consumimos de terceros (procesador de pagos, mapas, gateways de push).

Elegimos servicios gestionados para delegar la operación y la alta disponibilidad (responsabilidad compartida).

**67. ¿Dónde están los tres pilares de observabilidad?**
Las métricas en CloudWatch (incluidas EMF custom como `DbUnavailable` y `OutboxPending`), los logs JSON estructurados con ids de correlación y las trazas en X-Ray (5 % de muestreo, `trace_id` propagado en headers y eventos).

**68. SLI, SLO y SLA en su proyecto.**
- SLI: la p95 del checkout medida en el edge, el porcentaje de minutos con la ruta disponible.
- SLO: p95 < 1.5 s y 99.9 % mensual.
- SLA: el compromiso de 99.9 % con su presupuesto de 43.8 min.

**69. ¿Dónde está el CI/CD y la IaC?**
La IaC es Terraform en `prototype/infrastructure/`. El CI es GitHub Actions (`.github/workflows/prototype-ci.yml`), que corre pytest contra un contenedor PostgreSQL y `terraform validate`. El despliegue se hace con `setup.sh`.

---

## Archivos clave para abrir durante la defensa

| Pregunta sobre… | Abrir |
|---|---|
| Números de carga | `delivery_1/group2_delivery1.pdf` §5 |
| Servicios y ADR | `final_delivery/group2_final_delivery.pdf` §3–4 |
| Tareas, ρ, p95, costos | `delivery_4/cost/*.csv` · `python delivery_4/cost/final_model.py` |
| Código del flujo | `prototype/src/order_service/handlers.py`, `schema.sql`, `prototype/src/merchant_worker/handler.py` |
| Infraestructura | `prototype/infrastructure/*.tf` |
| Drills | `prototype/chaos/scenario_a.sh`, `scenario_b.sh`, `scenario_c.sh` |
| Evidencia | `delivery_4/evidence/floci/` (corrida en Floci) · `delivery_4/evidence/local/` (tests) |
| Emulador | `prototype/floci/README.md`, `docker-compose.yml`, `run_floci.sh` |
