# NovaShop — AWS Serverless: Lambda · Step Functions · EventBridge · DynamoDB · Terraform

> **Proyecto de enseñanza** — Este sistema fue diseñado y construido como caso de uso práctico para la ponencia técnica **"Serverless moderno: construye arquitecturas escalables con Lambda, Step Functions, EventBridge, DynamoDB y Terraform"**, presentada en el **Developer Day 2 — DMC Institute** por **Luis Guisado** ([@luisguisado.cloud](https://luisguisado.cloud)).
>
> El código, la infraestructura y el frontend demo son de acceso libre con fines educativos.
>
> **Aviso:** "NovaShop" es un nombre ficticio elegido aleatoriamente para este caso de uso. No representa ni tiene ninguna relación con ninguna empresa, marca o producto real que pueda tener ese nombre.

---

NovaShop es una tienda online ficticia que vende teclados mecánicos, auriculares y accesorios de oficina. Su backend de procesamiento de órdenes está construido completamente sobre servicios administrados de AWS, sin servidores que aprovisionar ni mantener.

El proyecto demuestra, en un caso de uso real y completo, cómo combinar **Event Sourcing**, **CQRS**, **Saga Pattern** y **orquestación asíncrona** sobre infraestructura serverless — y cómo hacerla observable en tiempo real desde el frontend.

---

## Tabla de contenidos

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

## Arquitectura

La arquitectura está dividida en cinco vistas que muestran el flujo completo de una orden, desde la recepción del request hasta la proyección del estado final.

### 1. Write path — `POST /orders`

![Write path](docs/diagram/arquitecture-p1.png)

El cliente envía `POST /orders` al API Gateway (`novashop-api`), que invoca sincrónicamente `novashop-create-order`. La Lambda escribe el evento `ORDER_SUBMITTED` en la tabla de eventos `novashop-orders` con `version: 1` y devuelve el `orderId` al cliente de forma inmediata — sin esperar a que se procese la orden.

### 2. Disparo del workflow asíncrono

![Event-driven dispatch](docs/diagram/arquitecture-p2.png)

La escritura en `novashop-orders` activa **DynamoDB Streams**, que invoca `novashop-project-order-state`. Esta Lambda cumple dos roles: proyecta el estado actual en `novashop-orders-state` (read model) y publica el evento de dominio `OrderSubmitted` en el bus `novashop-bus`. La regla `novashop-rule` escucha ese evento y dispara la ejecución del state machine `novashop-order-workflow` en Step Functions.

### 3. Workflow de orquestación y saga de compensación

![Step Functions workflow](docs/diagram/arquitecture-p3.png)

El workflow orquesta la secuencia de pasos de negocio. Cada Lambda escribe un nuevo evento versionado en `novashop-orders`, lo que a su vez reactiva el proyector vía Streams. Si cualquier paso falla, se ejecuta la cadena de compensación correspondiente.

### 4. Proyección del read model en cada evento

![Read model projection](docs/diagram/arquitecture-p4.png)

Por cada evento escrito en el event store, el proyector `novashop-project-order-state` actualiza el estado en `novashop-orders-state`. El cliente nunca consulta el event store directamente — solo consulta el read model.

### 5. Read path — `GET /orders/{orderId}`

![Read path](docs/diagram/arquitecture-p5.png)

El cliente realiza polling sobre `GET /orders/{orderId}`. El API Gateway invoca `novashop-get-order`, que hace un `GetItem` directo sobre `novashop-orders-state` y retorna el estado actual. La lectura es O(1) independientemente del número de eventos acumulados.

### Servicios AWS utilizados

| Servicio | Rol |
|---|---|
| API Gateway | Expone `POST /orders` y `GET /orders/{orderId}` |
| Lambda | Lógica de negocio de cada paso del workflow |
| DynamoDB | Event store (`novashop-orders`) y read model (`novashop-orders-state`) |
| DynamoDB Streams | Trigger reactivo para el proyector de estado |
| EventBridge | Bus de dominio que desacopla proyector y orquestador |
| Step Functions | Orquestación del workflow con soporte de saga |
| S3 + DynamoDB | Backend remoto de estado de Terraform |

---

## Patrones arquitectónicos aplicados

### Event Sourcing

El estado de cada orden no se almacena como un registro mutable. En cambio, cada transición de estado genera un **evento inmutable** que se escribe como un nuevo ítem en `novashop-orders` con una `version` incremental. El estado actual se deriva leyendo o proyectando esa secuencia de eventos.

```
orderId          | version | eventType           | occurredAt
40f8807d-c775... |    1    | ORDER_SUBMITTED     | 2026-04-18T04:24:09.073Z
40f8807d-c775... |    2    | INVENTORY_RESERVED  | 2026-04-18T04:24:13.273Z
40f8807d-c775... |    3    | FRAUD_CHECK_PASSED  | 2026-04-18T04:24:16.939Z
40f8807d-c775... |    4    | PAYMENT_AUTHORIZED  | 2026-04-18T04:24:20.857Z
40f8807d-c775... |    5    | ORDER_COMPLETED     | 2026-04-18T04:24:23.994Z
```

Las versiones no son secuenciales en el sentido de que cada Lambda las lee — son **slots reservados** fijos por función. Esto elimina la necesidad de consultar el estado actual antes de escribir, ya que Step Functions garantiza el orden de ejecución.

### CQRS (Command Query Responsibility Segregation)

El sistema separa explícitamente las responsabilidades de escritura y lectura:

- **Write side:** `POST /orders` escribe en el event store. Nunca lee `novashop-orders-state`.
- **Read side:** `GET /orders/{orderId}` lee únicamente de `novashop-orders-state`. Nunca accede al event store.
- **Proyector:** `novashop-project-order-state` es el puente — reacciona a los eventos y mantiene actualizado el read model.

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

- **Flujo bloqueante (`POST /orders/blocking`):** La Lambda `novashop-process-order-blocking` procesa la orden completamente dentro de la misma invocación y devuelve la respuesta solo cuando termina. El cliente espera bloqueado hasta 29 segundos (límite de API Gateway). Simple de implementar, pero frágil bajo carga o fallos.

- **Flujo observable (`POST /orders` + polling):** La API devuelve el `orderId` en milisegundos. El cliente hace polling sobre `GET /orders/{orderId}` para observar las transiciones de estado en tiempo real. Tolerante a fallos, escalable horizontalmente y desacoplado.

---

## Event store y read model en DynamoDB

![DynamoDB events view](docs/diagram/events-view-dynamodb.png)

La captura muestra una ejecución real. `novashop-orders` (event store) contiene cinco eventos versionados para el mismo `orderId`. `novashop-orders-state` (read model) tiene un único ítem con el estado final proyectado: `ORDER_COMPLETED`, `totalAmount: 899`.

El event store nunca se modifica — solo crece. El read model siempre refleja el último estado conocido.

---

## Step Functions: workflow y compensación

![Step Functions execution](docs/diagram/step-function-execution.png)

La captura muestra una ejecución real en la consola de AWS con el path feliz completo: `ReserveInventory → CheckOrderAmount → FraudCheck → AuthorizePayment → CompleteOrder`. Los estados de compensación (`RefundPayment`, `ReleaseInventory`, `FailOrder`) aparecen en gris — definidos en el ASL pero no ejecutados en esta ejecución.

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
│   │   ├── step_functions/          # State machine + ASL template + IAM
│   │   ├── api_gateway/             # REST API con rutas y permisos Lambda
│   │   └── eventbridge/             # Bus + regla de routing
│   ├── main.tf                      # Composición de todos los módulos
│   ├── iam.tf                       # Políticas IAM por función
│   └── asl.tpl.json                 # Amazon States Language del workflow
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

### `terraform-plan.yml` — Pull Requests

Se dispara cuando un PR hacia `main` modifica archivos en `src/**` o `terraform/**`.

1. Compila y empaqueta las Lambdas (`npm run build && npm run zip`)
2. Ejecuta `terraform plan`
3. Publica el resultado como **comentario en el PR** con el diff completo de recursos

El PR no puede mergearse si el plan falla.

### `terraform-apply.yml` — Merge a main

Se dispara al mergear un PR a `main`, o manualmente vía `workflow_dispatch`.

1. Compila y empaqueta las Lambdas
2. Ejecuta `terraform apply -auto-approve`
3. Usa el environment `production` de GitHub, que permite configurar aprobación manual obligatoria en Settings → Environments

---

## Despliegue local

Si preferís desplegar sin CI/CD:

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

- **Políticas IAM por recurso:** Las políticas actuales son amplias por simplicidad educativa. En producción, cada Lambda debería tener acceso únicamente a las tablas y acciones que necesita (`dynamodb:PutItem` sobre `arn:aws:dynamodb:...:table/novashop-orders` específicamente).
- **Secrets Manager:** Las variables de entorno con nombres de tabla son seguras, pero credenciales hacia sistemas externos (Stripe, Culqi) deben ir en AWS Secrets Manager, no en variables de entorno.

### Observabilidad

- **Structured logging con PowerTools:** AWS Lambda Powertools for JavaScript provee logging estructurado, tracing con X-Ray y métricas custom con una sola línea de configuración.
- **CloudWatch Alarms:** Alarmas sobre `Errors`, `Throttles` y `Duration` por función, con notificaciones a SNS.
- **Step Functions execution insights:** Habilitar X-Ray tracing en el state machine para ver latencia por estado y tasa de compensaciones activadas.

### Escalabilidad y costo

- **Provisioned Concurrency:** Para las Lambdas en el camino crítico (`create-order`, `get-order`) en horarios de pico, para eliminar cold starts.
- **DynamoDB TTL en el read model:** Agregar un TTL de 30-90 días en `novashop-orders-state` para purgar automáticamente órdenes antiguas sin operaciones batch.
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

Ponente invitado — Developer Day 2, DMC Institute
