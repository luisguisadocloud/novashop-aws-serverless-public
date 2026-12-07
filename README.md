# NovaShop — AWS Serverless: Lambda · Step Functions · EventBridge · DynamoDB · Terraform

> **Proyecto de enseñanza.** Este sistema fue diseñado y construido como caso de uso práctico para la ponencia técnica **"Serverless moderno: construye arquitecturas escalables con Lambda, Step Functions, EventBridge, DynamoDB y Terraform"**, presentada en el **Developer Day 2 — DMC Institute** por **Luis Guisado** ([@luisguisado.cloud](https://luisguisado.cloud)).
>
> El código, la infraestructura y el frontend demo son de acceso libre con fines educativos.

[![Ver presentación](docs/ppt-preview.png)](https://docs.google.com/presentation/d/1RBrJG_mhpBDhKWkmI3dgtO8nfYdv1_3j/edit?usp=drive_link&ouid=113793109019237941661&rtpof=true&sd=true)
>
> **Aviso:** "NovaShop" es un nombre ficticio elegido aleatoriamente para este caso de uso. No representa ni tiene ninguna relación con ninguna empresa, marca o producto real que pueda tener ese nombre.

---

NovaShop es una tienda online ficticia que vende teclados mecánicos, auriculares y accesorios de oficina. Su backend de procesamiento de órdenes está construido completamente sobre servicios administrados de AWS, sin servidores que aprovisionar ni mantener.

El proyecto demuestra, en un caso de uso real y completo, cómo combinar **Event Sourcing**, **CQRS**, **Saga Pattern** y **orquestación asíncrona** sobre infraestructura serverless. También muestra cómo hacerla observable en tiempo real desde el frontend.

### Servicios AWS en uso

| Servicio | Para qué se usa en este proyecto |
|---|---|
| **API Gateway** | Expone los endpoints REST: `POST /orders`, `GET /orders/{orderId}` y `POST /orders/blocking` |
| **Lambda** | Ejecuta la lógica de cada paso del workflow (crear orden, reservar inventario, verificar fraude, autorizar pago, completar, compensar) |
| **DynamoDB** | Almacena el event store (`novashop-dev-orders`) y el read model (`novashop-dev-orders-state`) |
| **DynamoDB Streams** | Dispara el proyector de estado cada vez que se escribe un nuevo evento |
| **EventBridge** | Bus de dominio que desacopla el proyector del orquestador; la regla `novashop-dev-order-submitted` inicia el workflow al recibir `OrderSubmitted` |
| **Step Functions** | Orquesta el flujo de pasos de negocio y gestiona la saga de compensación ante fallos |
| **S3** | Almacena el estado remoto de Terraform |
| **IAM** | Controla los permisos de cada Lambda con roles y políticas específicas por función |

---

## Conceptos base

Antes de entrar a la arquitectura, conviene tener claros los conceptos sobre los que está construido este sistema.

### Serverless

Serverless no significa "sin servidores". Significa que el desarrollador no los gestiona. AWS provisiona, escala y mantiene la infraestructura de cómputo de forma automática. Solo se paga por el tiempo de ejecución real (medido en milisegundos), no por capacidad reservada.

En este proyecto, cada paso del workflow es una **AWS Lambda**: una función que se ejecuta en respuesta a un evento, escala a cero cuando no hay tráfico y puede correr miles de instancias en paralelo sin configuración adicional.

### Arquitectura event-driven

En una arquitectura orientada a eventos, los componentes del sistema no se llaman directamente entre sí. Se comunican mediante **eventos**. Un componente publica que algo ocurrió; otros reaccionan de forma independiente y desacoplada.

```
Componente A          Bus de eventos          Componente B
──────────────        ──────────────          ──────────────
"OrderSubmitted" ──►  novashop-dev-bus ────►  Inicia workflow
```

Esto permite que los componentes evolucionen de forma independiente: agregar un nuevo consumidor (por ejemplo, un servicio de notificaciones) no requiere modificar quien publicó el evento.

### Qué es un evento

Un evento es un hecho que ya ocurrió, expresado en tiempo pasado: `ORDER_SUBMITTED`, `INVENTORY_RESERVED`, `PAYMENT_AUTHORIZED`. No es una instrucción ("reserva el inventario") sino un registro inmutable de algo que sucedió en el sistema, con su timestamp y los datos relevantes del momento.

### Event store

En lugar de guardar solo el estado actual de una orden (`status: "COMPLETED"`), el sistema guarda **cada evento que llevó a ese estado**, en orden cronológico. Esta tabla es el event store: append-only, nunca se modifica un registro existente.

```
orderId  | version | eventType          | occurredAt
abc-123  |    1    | ORDER_SUBMITTED    | 2026-04-18T04:24:09Z
abc-123  |    2    | INVENTORY_RESERVED | 2026-04-18T04:24:13Z
abc-123  |    3    | PAYMENT_AUTHORIZED | 2026-04-18T04:24:20Z
abc-123  |    4    | ORDER_COMPLETED    | 2026-04-18T04:24:23Z
```

### Read model

El read model es una tabla separada que contiene el estado actual de cada orden, derivado de los eventos. Se actualiza con cada nuevo evento y está optimizado para consultas rápidas. El cliente nunca consulta el event store directamente.

```
orderId  | status          | totalAmount | updatedAt
abc-123  | ORDER_COMPLETED | 899         | 2026-04-18T04:24:23Z
```

### Proyector

El proyector es la función responsable de transformar eventos en estado legible. Cada vez que se escribe un nuevo evento en el event store, el proyector lo lee y actualiza el read model con el estado actual de la orden. En este proyecto, esa función es `novashop-dev-project-order-state`: recibe cada evento vía DynamoDB Streams, actualiza `novashop-dev-orders-state` y además publica el evento de dominio en EventBridge para disparar el workflow.

El proyector no toma decisiones de negocio. Solo lee eventos y proyecta su efecto sobre el read model.

### Orquestación vs. coreografía

Dos formas de coordinar pasos en un sistema distribuido:

- **Coreografía:** cada servicio reacciona a eventos y decide qué hacer. No hay un coordinador central. El flujo emerge de las reacciones encadenadas. Flexible, pero difícil de visualizar y depurar.
- **Orquestación:** un componente central (en este caso, AWS Step Functions) define explícitamente el flujo: qué se ejecuta, en qué orden, y qué pasa si algo falla. El workflow es visible, auditable y manejable.

Este proyecto usa **orquestación** para el workflow de la orden y **eventos** para desacoplar el disparo del workflow del resto del sistema.

---

## Tabla de contenidos

- [Estados de una orden](#estados-de-una-orden)
- [Decisiones de diseño](#decisiones-de-diseño)
- [Arquitectura](#arquitectura)
- [Patrones arquitectónicos aplicados](#patrones-arquitectónicos-aplicados)
- [Event store y read model en DynamoDB](#event-store-y-read-model-en-dynamodb)
- [Step Functions: workflow y compensación](#step-functions-workflow-y-compensación)
- [Estructura del repositorio](#estructura-del-repositorio)
- [Infraestructura como código (Terraform)](#infraestructura-como-código-terraform)
- [CI/CD con GitHub Actions](#cicd-con-github-actions)
- [Despliegue local](#despliegue-local)
- [Posibles mejoras](#posibles-mejoras)

---

## Estados de una orden

Una orden atraviesa los siguientes estados desde que se crea hasta que se resuelve. Cada estado corresponde a un evento escrito en el event store y proyectado al read model.

### Path feliz

```
ORDER_SUBMITTED
      │
      ▼
INVENTORY_RESERVED
      │
      ▼ (solo si totalAmount > 500)
FRAUD_CHECK_PASSED
      │
      ▼
PAYMENT_AUTHORIZED
      │
      ▼
ORDER_COMPLETED
```

### Paths de compensación (saga)

Si `ReserveInventory` falla:
```
ORDER_SUBMITTED → ORDER_FAILED
```

Si `FraudCheck` detecta fraude o falla:
```
ORDER_SUBMITTED → INVENTORY_RESERVED → ORDER_FAILED
```

Si `AuthorizePayment` falla:
```
ORDER_SUBMITTED → INVENTORY_RESERVED → [FRAUD_CHECK_PASSED] → INVENTORY_RELEASED → ORDER_FAILED
```

Si `CompleteOrder` falla:
```
ORDER_SUBMITTED → INVENTORY_RESERVED → [FRAUD_CHECK_PASSED] → PAYMENT_AUTHORIZED → PAYMENT_REFUNDED → INVENTORY_RELEASED → ORDER_FAILED
```

| Estado | Evento que lo genera | Lambda responsable |
|---|---|---|
| `ORDER_SUBMITTED` | Creación de la orden | `create-order` |
| `INVENTORY_RESERVED` | Reserva de stock confirmada | `reserve-inventory` |
| `FRAUD_CHECK_PASSED` | Verificación antifraude superada | `fraud-check` |
| `PAYMENT_AUTHORIZED` | Cargo autorizado por el gateway | `authorize-payment` |
| `ORDER_COMPLETED` | Orden procesada exitosamente | `complete-order` |
| `PAYMENT_REFUNDED` | Compensación: cargo revertido | `refund-payment` |
| `INVENTORY_RELEASED` | Compensación: stock liberado | `release-inventory` |
| `ORDER_FAILED` | Orden terminada en fallo | `fail-order` |

---

## Decisiones de diseño

**Guardar eventos en lugar de sobrescribir el estado**

La primera tentación al diseñar esto es simple: una tabla con el estado actual de la orden, y cada paso la actualiza (`status = "COMPLETED"`). Funciona, pero descarta todo el camino que llegó ahí. Si algo falla en producción a las 2am, no se sabe qué pasó antes del fallo. Solo se ve el estado final.

Con Event Sourcing, cada transición es un registro inmutable con su timestamp. El historial completo siempre está disponible, lo que permite auditoría, depuración precisa y la posibilidad de reconstruir el estado en cualquier punto del tiempo. La contrapartida es más complejidad inicial: dos tablas en lugar de una, y un proyector que las mantiene sincronizadas.

---

**DynamoDB Streams como puente entre escritura y proyección**

Una opción era que cada Lambda, después de escribir su evento, llamara directamente al proyector. Funciona, pero crea acoplamiento: ahora cada función del workflow tiene que saber que existe el proyector, su ARN, y llamarlo explícitamente.

DynamoDB Streams invierte esa dependencia. Cuando se escribe un evento, Streams notifica al proyector automáticamente. La Lambda que escribió no sabe nada de lo que viene después. Además, si el proyector falla, Streams reintenta la entrega. El evento no se pierde.

---

**Dos tablas DynamoDB, no una**

Event store y read model tienen modelos de acceso opuestos. El event store es append-only y se accede por `(orderId, version)`. Nunca se modifica un ítem existente. El read model se sobreescribe en cada evento y se accede solo por `orderId` para devolver el estado actual lo más rápido posible.

Mezclarlos en una sola tabla implicaría comprometer el diseño de claves de partición de ambos lados o agregar lógica condicional que no tiene por qué existir. Mantenerlos separados permite que cada tabla evolucione a su propio ritmo.

---

**EventBridge como desacoplador entre el proyector y Step Functions**

El proyector tiene un trabajo claro: reaccionar a eventos del event store y mantener el read model actualizado. No debería saber que existe Step Functions ni ser responsable de disparar el workflow.

Con EventBridge, el proyector simplemente publica `OrderSubmitted` al bus y sigue su camino. Step Functions escucha ese evento mediante una regla. Si mañana se necesita que un servicio de notificaciones también reaccione a `OrderSubmitted`, se agrega una regla nueva al bus. No hay que tocar el proyector ni ninguna otra función.

---

**Step Functions para orquestar, no coreografía pura**

Con coreografía pura, cada Lambda reaccionaría a un evento del bus y publicaría el siguiente. El flujo emergería de las reacciones encadenadas. Nadie tiene el mapa completo. Eso es elegante cuando los pasos son independientes, pero se complica rápido cuando hay condiciones, reintentos y compensaciones.

En este workflow el orden importa, hay una bifurcación condicional (`totalAmount > 500` → FraudCheck), y cada paso tiene su propia cadena de compensación en caso de fallo. Con coreografía, toda esa lógica quedaría dispersa entre funciones. Con Step Functions, está definida en un solo lugar (el ASL) y es visible en la consola de AWS en tiempo real.

---

**Versiones de eventos como slots fijos por función**

La alternativa natural sería que cada Lambda lea el último evento del event store para saber qué versión usar next. Eso implica una lectura a DynamoDB antes de cada escritura. Latencia extra y un punto de fallo adicional por cada paso del workflow.

En cambio, cada función tiene su versión hardcodeada: `reserve-inventory` siempre escribe `version: 2`, `fraud-check` siempre escribe `version: 3`. Esto funciona porque Step Functions garantiza que los pasos se ejecuten en orden y nunca en paralelo sobre la misma orden. Los gaps entre versiones (`v5 → v10`, `v5 → v20`) son intencionales. Dejan espacio para insertar nuevos pasos en el futuro sin renumerar los existentes.

---

**Terraform sobre despliegue manual o CloudFormation**

Hacer clic en la consola de AWS una vez está bien para explorar. Hacerlo para cada entorno, cada vez que se agrega una Lambda, no escala. El primer deploy manual ya es el último que podrás reproducir exactamente.

Terraform describe toda la infraestructura como código versionable en git. El estado remoto en S3 + DynamoDB permite trabajar en equipo sin colisiones. El módulo `lambda` encapsula función, IAM role y política en un solo bloque reutilizable. Agregar una nueva función al workflow es cuestión de copiar ocho líneas en `main.tf`.

---

## Arquitectura

La arquitectura está dividida en cinco vistas que muestran el flujo completo de una orden, desde la recepción del request hasta la proyección del estado final.

> Los nombres de recursos siguen el formato `<project>-<env>-<componente>`. Los que aparecen en este README corresponden a los valores por defecto (`project = "novashop"`, `env = "dev"`).

### 1. Write path — `POST /orders`

![Write path](docs/diagram/arquitecture-p1.png)

El cliente envía `POST /orders` al API Gateway (`novashop-dev-api`), que invoca sincrónicamente `novashop-dev-create-order`. La Lambda escribe el evento `ORDER_SUBMITTED` en la tabla de eventos `novashop-dev-orders` con `version: 1` y devuelve el `orderId` al cliente de forma inmediata, sin esperar a que se procese la orden.

### 2. Disparo del workflow asíncrono

![Event-driven dispatch](docs/diagram/arquitecture-p2.png)

La escritura en `novashop-dev-orders` activa **DynamoDB Streams**, que invoca `novashop-dev-project-order-state`. Esta Lambda cumple dos roles: proyecta el estado actual en `novashop-dev-orders-state` (read model) y publica el evento de dominio `OrderSubmitted` en el bus `novashop-dev-bus`. La regla `novashop-dev-order-submitted` escucha ese evento y dispara la ejecución del state machine `novashop-dev-order-workflow` en Step Functions.

### 3. Workflow de orquestación y saga de compensación

![Step Functions workflow](docs/diagram/arquitecture-p3.png)

El workflow orquesta la secuencia de pasos de negocio. Cada Lambda escribe un nuevo evento versionado en `novashop-dev-orders`, lo que a su vez reactiva el proyector vía Streams. Si cualquier paso falla, se ejecuta la cadena de compensación correspondiente.

### 4. Proyección del read model en cada evento

![Read model projection](docs/diagram/arquitecture-p4.png)

Por cada evento escrito en el event store, el proyector `novashop-dev-project-order-state` actualiza el estado en `novashop-dev-orders-state`. El cliente nunca consulta el event store directamente. Solo consulta el read model.

### 5. Read path — `GET /orders/{orderId}`

![Read path](docs/diagram/arquitecture-p5.png)

El cliente realiza polling sobre `GET /orders/{orderId}`. El API Gateway invoca `novashop-dev-get-order`, que hace un `GetItem` directo sobre `novashop-dev-orders-state` y retorna el estado actual. La lectura es O(1) independientemente del número de eventos acumulados.

### Servicios AWS utilizados

| Servicio | Rol |
|---|---|
| API Gateway | Expone `POST /orders` y `GET /orders/{orderId}` |
| Lambda | Lógica de negocio de cada paso del workflow |
| DynamoDB | Event store (`novashop-dev-orders`) y read model (`novashop-dev-orders-state`) |
| DynamoDB Streams | Trigger reactivo para el proyector de estado |
| EventBridge | Bus de dominio que desacopla proyector y orquestador |
| Step Functions | Orquestación del workflow con soporte de saga |
| S3 + DynamoDB | Backend remoto de estado de Terraform |

---

## Patrones arquitectónicos aplicados

### Event Sourcing

El estado de cada orden no se almacena como un registro mutable. En cambio, cada transición de estado genera un **evento inmutable** que se escribe como un nuevo ítem en `novashop-dev-orders` con una `version` incremental. El estado actual se deriva leyendo o proyectando esa secuencia de eventos.

```
orderId          | version | eventType           | occurredAt
40f8807d-c775... |    1    | ORDER_SUBMITTED     | 2026-04-18T04:24:09.073Z
40f8807d-c775... |    2    | INVENTORY_RESERVED  | 2026-04-18T04:24:13.273Z
40f8807d-c775... |    3    | FRAUD_CHECK_PASSED  | 2026-04-18T04:24:16.939Z
40f8807d-c775... |    4    | PAYMENT_AUTHORIZED  | 2026-04-18T04:24:20.857Z
40f8807d-c775... |    5    | ORDER_COMPLETED     | 2026-04-18T04:24:23.994Z
```

Las versiones no son secuenciales en el sentido de que cada Lambda las lee. Son **slots reservados** fijos por función. Esto elimina la necesidad de consultar el estado actual antes de escribir, ya que Step Functions garantiza el orden de ejecución.

### CQRS (Command Query Responsibility Segregation)

El sistema separa explícitamente las responsabilidades de escritura y lectura:

- **Write side:** `POST /orders` escribe en el event store. Nunca lee `novashop-dev-orders-state`.
- **Read side:** `GET /orders/{orderId}` lee únicamente de `novashop-dev-orders-state`. Nunca accede al event store.
- **Proyector:** `novashop-dev-project-order-state` es el puente. Reacciona a los eventos y mantiene actualizado el read model.

### Saga Pattern (compensating transactions)

El workflow en Step Functions implementa una saga orquestada. Si un paso falla, se ejecutan las **transacciones de compensación** en orden inverso para deshacer el trabajo parcial ya realizado:

```
ReserveInventory → CheckOrderAmount → [FraudCheck] → AuthorizePayment → CompleteOrder
        │                │                  │                │                │
      catch            (choice)           catch            catch            catch
        │                                   │                │                │
        └──────────────────────────────► FailOrder ◄─────────┘                │
                                                                               │
                                    RefundPayment ◄────────────────────────────┘
                                         │
                                   ReleaseInventory
                                         │
                                      FailOrder
```

Cada Lambda de compensación escribe su propio evento en el event store (`PAYMENT_REFUNDED`, `INVENTORY_RELEASED`, `ORDER_FAILED`), manteniendo la trazabilidad completa del fallo.

### Flujo bloqueante vs. flujo observable

El sistema expone dos modos de integración como contraste didáctico:

- **Flujo bloqueante (`POST /orders/blocking`):** La Lambda `novashop-dev-process-order-blocking` procesa la orden completamente dentro de la misma invocación y devuelve la respuesta solo cuando termina. El cliente espera bloqueado hasta 29 segundos (límite de API Gateway). Simple de implementar, pero frágil bajo carga o fallos.

- **Flujo observable (`POST /orders` + polling):** La API devuelve el `orderId` en milisegundos. El cliente hace polling sobre `GET /orders/{orderId}` para observar las transiciones de estado en tiempo real. Tolerante a fallos, escalable horizontalmente y desacoplado.

---

## Event store y read model en DynamoDB

![DynamoDB events view](docs/diagram/events-view-dynamodb.png)

La captura muestra una ejecución real. `novashop-dev-orders` (event store) contiene cinco eventos versionados para el mismo `orderId`. `novashop-dev-orders-state` (read model) tiene un único ítem con el estado final proyectado: `ORDER_COMPLETED`, `totalAmount: 899`.

El event store nunca se modifica. Solo crece. El read model siempre refleja el último estado conocido.

---

## Step Functions: workflow y compensación

![Step Functions execution](docs/diagram/step-function-execution.png)

La captura muestra una ejecución real en la consola de AWS con el path feliz completo: `ReserveInventory → CheckOrderAmount → FraudCheck → AuthorizePayment → CompleteOrder`. Los estados de compensación (`RefundPayment`, `ReleaseInventory`, `FailOrder`) aparecen en gris. Están definidos en el ASL pero no fueron ejecutados en esta ejecución.

El Choice state `CheckOrderAmount` evalúa `$.totalAmount > 500`: si se cumple, enruta hacia `FraudCheck` antes del pago; si no, salta directamente a `AuthorizePayment`.

---

## Estructura del repositorio

```
novashop-aws-serverless/
├── src/
│   ├── shared/
│   │   ├── aws-clients.js           # Clientes DynamoDB y EventBridge (singleton)
│   │   ├── event-store.js           # Escritura condicional al event store
│   │   ├── http.js                  # Helpers de respuesta HTTP
│   │   ├── orders-repository.js     # Operaciones de lectura/escritura en DynamoDB
│   │   ├── publish-domain-event.js  # Wrapper de EventBridge PutEvents
│   │   └── delay.js                 # Delay configurable para simulación
│   └── functions/
│       ├── create-order/            # Escribe ORDER_SUBMITTED, retorna orderId
│       ├── get-order/               # Lee del read model
│       ├── project-order-state/     # Proyector: Streams → read model + EventBridge
│       ├── reserve-inventory/       # Escribe INVENTORY_RESERVED (v2)
│       ├── fraud-check/             # Escribe FRAUD_CHECK_PASSED (v3)
│       ├── authorize-payment/       # Escribe PAYMENT_AUTHORIZED (v4)
│       ├── complete-order/          # Escribe ORDER_COMPLETED (v5)
│       ├── fail-order/              # Escribe ORDER_FAILED (v20)
│       ├── refund-payment/          # Compensación: escribe PAYMENT_REFUNDED (v10)
│       ├── release-inventory/       # Compensación: escribe INVENTORY_RELEASED (v11)
│       └── process-order-blocking/  # Flujo bloqueante completo en una sola Lambda
├── terraform/
│   ├── bootstrap/                   # S3 + DynamoDB para estado remoto de Terraform
│   ├── modules/
│   │   ├── lambda/                  # Módulo reutilizable: función + IAM role + policy
│   │   ├── dynamodb/                # Módulo de tabla con Streams opcional
│   │   ├── step_functions/          # State machine + IAM
│   │   │   └── asl.tpl.json         # Amazon States Language del workflow
│   │   ├── api_gateway/             # REST API con rutas y permisos Lambda
│   │   └── eventbridge/             # Bus + regla de routing
│   ├── main.tf                      # Composición de todos los módulos
│   └── iam.tf                       # Políticas IAM por función
├── .github/
│   └── workflows/
│       ├── terraform-plan.yml       # Se ejecuta en Pull Requests
│       └── terraform-apply.yml      # Se ejecuta al mergear a main
└── package.json                     # Scripts de build y zip por función
```

---

## Infraestructura como código (Terraform)

Toda la infraestructura está definida en Terraform. No se creó ningún recurso manualmente en la consola de AWS.

### Bootstrap (estado remoto)

Antes del primer deploy, hay que inicializar el backend:

```bash
cd terraform/bootstrap
terraform init
terraform apply
```

Esto crea el bucket S3 y la tabla DynamoDB que almacenan el estado remoto de Terraform. El estado remoto permite trabajar en equipo sin colisiones y es la fuente de verdad del estado real de la infraestructura en AWS.

### Despliegue de la infraestructura

```bash
# 1. Compilar y empaquetar las Lambdas (prerequisito obligatorio)
npm ci
npm run build
npm run zip

# 2. Inicializar Terraform (primera vez o al clonar el repo)
cd terraform
terraform init

# 3. Revisar qué se va a crear/modificar
terraform plan

# 4. Aplicar
terraform apply
```

### Destruir los recursos

```bash
# Destruir la infraestructura
cd terraform
terraform destroy

# Destruir el backend de estado (opcional, hacerlo después)
cd terraform/bootstrap
terraform destroy
```

> El módulo `lambda` usa `try(filebase64sha256(var.zip_path), null)` para que `terraform destroy` funcione sin necesitar los zips compilados localmente.

### Autenticación con AWS: OIDC

La autenticación no usa claves de acceso de larga duración. Tanto en CI/CD como en local se asume un IAM Role vía OIDC o el perfil configurado en `~/.aws/credentials`. El ARN del rol se configura como secret `AWS_ROLE_ARN` en GitHub.

---

## CI/CD con GitHub Actions

El repositorio tiene dos workflows que implementan el flujo estándar de GitOps para infraestructura:

### `terraform-plan.yml`: Pull Requests

Se dispara cuando un PR hacia `main` modifica archivos en `src/**` o `terraform/**`.

1. Compila y empaqueta las Lambdas (`npm run build && npm run zip`)
2. Ejecuta `terraform plan`
3. Publica el resultado como **comentario en el PR** con el diff completo de recursos

El PR no puede mergearse si el plan falla.

### `terraform-apply.yml`: Merge a main

Se dispara al mergear un PR a `main`, o manualmente vía `workflow_dispatch`.

1. Compila y empaqueta las Lambdas
2. Ejecuta `terraform apply -auto-approve`
3. Usa el environment `production` de GitHub, que permite configurar aprobación manual obligatoria en Settings → Environments

---

## Despliegue local

Si prefieres desplegar sin CI/CD:

```bash
# Instalar dependencias
npm ci

# Compilar cada Lambda con esbuild
npm run build

# Empaquetar en .zip
npm run zip

# Inicializar y aplicar Terraform
cd terraform
terraform init
terraform apply
```

Los zips se generan en `dist/<nombre-funcion>/app.zip`. Terraform los referencia por esa ruta en cada módulo Lambda.

---

## Posibles mejoras

Estas mejoras están intencionalmente fuera del alcance del proyecto educativo actual, pero representan el siguiente paso natural en una arquitectura de producción:

### Resiliencia y consistencia

- **Idempotencia en `create-order`:** El cliente debería generar un `idempotencyKey` (UUID) antes del POST. El backend lo almacenaría con `attribute_not_exists(idempotencyKey)` para garantizar que reintentos de red no creen órdenes duplicadas.
- **Outbox Pattern:** Reemplazar el doble-write (DynamoDB + EventBridge dentro del proyector) por una tabla outbox + relay, eliminando la inconsistencia posible si EventBridge falla después de escribir al read model.
- **Dead Letter Queue (DLQ):** Agregar DLQ en el trigger de DynamoDB Streams hacia `project-order-state` para capturar eventos que fallen la proyección sin perderlos.

### Seguridad y least privilege

- **Políticas IAM por recurso:** Las políticas actuales son amplias por simplicidad educativa. En producción, cada Lambda debería tener acceso únicamente a las tablas y acciones que necesita (`dynamodb:PutItem` sobre `arn:aws:dynamodb:...:table/novashop-dev-orders` específicamente).
- **Secrets Manager:** Las variables de entorno con nombres de tabla son seguras, pero credenciales hacia sistemas externos (Stripe, Culqi) deben ir en AWS Secrets Manager, no en variables de entorno.

### Observabilidad

- **Structured logging con PowerTools:** AWS Lambda Powertools for JavaScript provee logging estructurado, tracing con X-Ray y métricas custom con una sola línea de configuración.
- **CloudWatch Alarms:** Alarmas sobre `Errors`, `Throttles` y `Duration` por función, con notificaciones a SNS.
- **Step Functions execution insights:** Habilitar X-Ray tracing en el state machine para ver latencia por estado y tasa de compensaciones activadas.

### Escalabilidad y costo

- **Provisioned Concurrency:** Para las Lambdas en el camino crítico (`create-order`, `get-order`) en horarios de pico, para eliminar cold starts.
- **DynamoDB TTL en el read model:** Agregar un TTL de 30-90 días en `novashop-dev-orders-state` para purgar automáticamente órdenes antiguas sin operaciones batch.
- **Batching en Streams:** Ajustar `batch_size` y `maximum_batching_window_in_seconds` en el event source mapping de DynamoDB Streams para reducir invocaciones del proyector bajo alta carga.

### Integración real

- **Catálogo de productos:** Tabla DynamoDB con SKUs, precios y stock. `create-order` validaría SKU y precio server-side en lugar de aceptarlos del cliente.
- **Reserva real de inventario:** `reserve-inventory` haría un `UpdateItem` condicional sobre el stock disponible, fallando si no hay unidades suficientes.
- **Gateway de pago:** `authorize-payment` integraría con Culqi o Stripe. La respuesta exitosa del gateway sería la condición para escribir `PAYMENT_AUTHORIZED`.

### Frontend

- **WebSockets sobre API Gateway:** Reemplazar el polling por una conexión WebSocket. El proyector notificaría al cliente vía `@connections/{connectionId}` en cada transición de estado, eliminando el delay y el overhead de red del polling.

---

## Autor

**Luis Guisado**
Cloud & Backend Engineer · [luisguisado.cloud](https://luisguisado.cloud)

Ponente invitado, Developer Day 2, DMC Institute
