# Infraestructura — NovaShop (Terraform)

IaC del proyecto NovaShop. Crea todos los recursos AWS necesarios para el procesamiento de órdenes.

---

## Prerrequisitos

- [Terraform](https://developer.hashicorp.com/terraform/install) >= 1.6
- [AWS CLI](https://docs.aws.amazon.com/cli/latest/userguide/install-cliv2.html) configurado
- Node.js + npm (para buildear las Lambdas antes de desplegar)

---

## Estructura de módulos

```
terraform/
├── main.tf              # Punto de entrada — instancia todos los módulos
├── iam.tf               # Políticas IAM por función Lambda
├── variables.tf         # Variables de configuración
├── locals.tf            # Valores derivados (prefix, event bus ARN, tags)
├── data.tf              # Data sources (account ID, región)
├── outputs.tf           # Outputs del módulo raíz
├── backend.tf           # Configuración del estado remoto (comentado por defecto)
├── terraform.tfvars.example
├── bootstrap/           # Crea el bucket S3 + tabla DynamoDB para estado remoto
└── modules/
    ├── dynamodb/        # Tabla DynamoDB genérica (event store y read model)
    ├── lambda/          # Lambda + rol IAM + política inline
    ├── step_functions/  # State Machine + rol IAM para invocar Lambdas
    ├── eventbridge/     # Event bus + regla OrderSubmitted + rol para Step Functions
    └── api_gateway/     # REST API con POST /orders y GET /orders/{orderId}
```

---

## Estado de Terraform: local vs remoto

### Qué es el estado

Cuando Terraform crea recursos en AWS, necesita recordar qué creó, con qué configuración, y cuál es el ID de cada recurso en AWS. Esa memoria es el **estado**, y se guarda en un archivo `terraform.tfstate`.

Sin ese archivo, Terraform no sabe si los recursos ya existen o no. Perderlo significa perder la capacidad de gestionar la infraestructura con Terraform.

### Estado local

Por defecto, `terraform.tfstate` se guarda en el disco local, en la misma carpeta donde se ejecuta `terraform apply`. Es la opción más simple y funciona bien para explorar o aprender.

**El problema**: el archivo vive solo en esa máquina. Al trabajar en equipo, el resto no tiene ese archivo. Si se formatea la máquina o el archivo se corrompe, se pierde el estado. Y si dos personas ejecutan `apply` al mismo tiempo, el estado se corrompe.

### Estado remoto

El estado remoto guarda `terraform.tfstate` en un lugar compartido y duradero — en este caso un **bucket S3**.

**S3** resuelve el problema de durabilidad y acceso: el archivo vive en AWS, con versionado activado (permite recuperar versiones anteriores si algo sale mal) y cifrado en reposo.

Pero S3 no resuelve el problema de concurrencia: si dos personas corren `apply` al mismo tiempo, ambas leen el mismo estado, hacen cambios, y la que termina última sobreescribe el trabajo de la otra.

Para eso existe el **lock**: antes de modificar el estado, Terraform escribe un registro en una tabla **DynamoDB** que dice "estoy trabajando, nadie más puede tocar esto". Al terminar, borra el registro. Si otra persona intenta correr `apply` mientras el lock está activo, Terraform le avisa y espera.

```
terraform apply
    │
    ├─ Escribe lock en DynamoDB ──→ "LockID: novashop/terraform.tfstate"
    ├─ Lee estado desde S3
    ├─ Crea / actualiza recursos en AWS
    ├─ Escribe estado nuevo en S3
    └─ Borra lock de DynamoDB
```

S3 + DynamoDB juntos resuelven los tres problemas: durabilidad, acceso compartido y concurrencia.

### Por qué existe la carpeta bootstrap

Aquí está el problema del huevo y la gallina: para guardar el estado en S3, el bucket S3 tiene que existir primero. Pero si se usa Terraform para crear ese bucket, ¿dónde se guarda el estado de *ese* Terraform?

La solución estándar es separarlo: los recursos de infraestructura del estado (el bucket y la tabla DynamoDB) se crean con su propio Terraform independiente, que tiene su propio estado local. Esos recursos son estables: se crean una vez y casi nunca se tocan. El resto del proyecto (Lambdas, DynamoDB, API Gateway, etc.) usa el estado remoto que esos recursos proveen.

```
bootstrap/          ← estado local, se crea una sola vez
    └── S3 bucket + DynamoDB lock table

terraform/          ← estado remoto en ese bucket S3
    └── toda la infraestructura del proyecto
```

### ¿Siempre es primero local y luego remoto?

No. Hay dos caminos válidos:

**Camino A — empezar directo con estado remoto** (recomendado cuando ya está decidido usar remoto):
1. Crear el bootstrap.
2. Configurar `backend.tf` antes del primer `terraform init`.
3. Ejecutar `terraform init` → Terraform ya empieza con estado remoto desde el inicio.

**Camino B — empezar local y migrar** (útil para explorar primero):
1. Dejar `backend.tf` comentado y trabajar con estado local.
2. Para migrar: crear el bootstrap, configurar `backend.tf`, y ejecutar `terraform init -migrate-state`.
3. Terraform copia el estado local al bucket S3 y desde ese punto usa el remoto.

No hay una regla que diga "siempre local primero". Lo local es solo el default cuando no se configura ningún backend.

---

## Opción A — Despliegue con estado remoto (recomendado)

### 1. Crear los recursos de bootstrap

```bash
export AWS_PROFILE=lguisadom-iamadmin

cd terraform/bootstrap
terraform init
terraform apply
```

Al terminar, el output muestra el nombre del bucket:
```
state_bucket_name = "novashop-terraform-state-123456789012"
lock_table_name   = "novashop-terraform-locks"
```

### 2. Configurar el backend

Edita `terraform/backend.tf`, descomenta el bloque y reemplaza el placeholder:

```hcl
terraform {
  backend "s3" {
    bucket         = "novashop-terraform-state-123456789012"
    key            = "novashop/terraform.tfstate"
    region         = "us-east-2"
    dynamodb_table = "novashop-terraform-locks"
    encrypt        = true
  }
}
```

### 3. Inicializar con estado remoto

```bash
cd terraform
terraform init   # Terraform configura el backend S3 desde el primer momento
```

Continúa con los pasos de build y despliegue de abajo.

---

## Opción B — Despliegue con estado local (para explorar)

Para probar sin configurar el estado remoto primero, dejar `backend.tf` comentado y continuar directamente con los pasos de abajo.

### 1. Buildear las Lambdas

Terraform referencia los zips desde `dist/`. Deben existir antes de correr `apply`.

```bash
# Desde la raíz del proyecto
npm install
npm run build
npm run zip
```

### 2. Configurar variables

```bash
cp terraform/terraform.tfvars.example terraform/terraform.tfvars
# Editar terraform.tfvars si es necesario cambiar región o entorno
```

### 3. Autenticación AWS

```bash
export AWS_PROFILE=lguisadom-iamadmin
```

### 4. Inicializar y desplegar

```bash
cd terraform
terraform init
terraform plan
terraform apply
```

Al terminar, el output muestra la URL del API Gateway:

```
api_base_url = "https://abc123.execute-api.us-east-2.amazonaws.com/dev"
```

---

## Variables

| Variable     | Descripción                              | Default      |
|---|---|---|
| `project`    | Nombre del proyecto (prefijo de recursos) | `novashop`   |
| `env`        | Entorno de despliegue                    | `dev`        |
| `aws_region` | Región AWS                               | `us-east-2`  |

Los recursos siguen el patrón de naming: `${project}-${env}-${name}`

Ejemplo: `novashop-dev-create-order`, `novashop-dev-orders`, `novashop-dev-bus`.

---

## Outputs

| Output               | Descripción                                        |
|---|---|
| `api_base_url`       | URL base del API Gateway                          |
| `event_store_table`  | Nombre de la tabla DynamoDB del event store        |
| `read_model_table`   | Nombre de la tabla DynamoDB del read model         |
| `event_bus_name`     | Nombre del EventBridge event bus                  |
| `state_machine_arn`  | ARN de la State Machine de Step Functions         |

---

## Actualizar el código de una Lambda

Terraform no ejecuta el código JavaScript ni lo "sube mágicamente" desde `src/`. Lo que realmente despliega en Lambda es un **archivo zip** ya construido. La conexión entre el código local y AWS ocurre por estos campos del módulo `lambda`:

```hcl
resource "aws_lambda_function" "this" {
  function_name    = "${var.prefix}-${var.name}"
  handler          = var.handler
  runtime          = var.runtime
  filename         = var.zip_path
  source_code_hash = filebase64sha256(var.zip_path)
}
```

La parte importante es:

- `filename`: ruta local del `.zip` que Terraform va a enviar a AWS Lambda.
- `source_code_hash`: huella del contenido del `.zip`; Terraform la usa para saber si el artefacto cambió.

En el módulo raíz, cada Lambda apunta a su propio zip:

```hcl
module "lambda_create_order" {
  source   = "./modules/lambda"
  name     = "create-order"
  prefix   = local.prefix
  zip_path = "${path.root}/../dist/create-order/app.zip"
}
```

Eso significa que la Lambda real en AWS se llama `${local.prefix}-create-order`, pero su código sale de:

```text
dist/create-order/app.zip
```

### Flujo completo de actualización

Después de modificar una Lambda, por ejemplo `src/functions/create-order/app.js`, el flujo correcto es:

```bash
# Desde la raíz del proyecto
npm run build && npm run zip

cd terraform
terraform apply
```

Lo que ocurre por debajo:

1. `npm run build` ejecuta `esbuild` y genera un bundle por función en `dist/<lambda>/app.js`.
2. `npm run zip` empaqueta cada bundle en `dist/<lambda>/app.zip`.
3. Terraform lee el zip indicado por `filename`.
4. Terraform calcula `filebase64sha256(var.zip_path)`.
5. Terraform compara ese hash contra el hash guardado en el estado (`terraform.tfstate`).
6. Si el hash cambió, Terraform sabe que el código de esa Lambda cambió.
7. En el `apply`, Terraform llama a AWS Lambda para reemplazar el código de la función.

La "magia" está en el hash. Terraform no compara archivo por archivo dentro de `src/`; compara el resultado final empaquetado. Si el zip cambia, el hash cambia. Si el hash cambia, Terraform actualiza la Lambda.

### Por qué hace falta buildear antes

Terraform no sabe que `src/functions/create-order/app.js` existe. Para Terraform, el código de la Lambda es solo este archivo:

```text
dist/create-order/app.zip
```

Si se modifica `src/functions/create-order/app.js` pero se olvida ejecutar:

```bash
npm run build && npm run zip
```

entonces `dist/create-order/app.zip` queda igual que antes. Como el zip no cambió, `source_code_hash` tampoco cambia, y Terraform concluye correctamente: "no hay nada que actualizar".

### Qué contiene el zip

Los scripts de `package.json` compilan cada Lambda a una carpeta separada:

```text
dist/create-order/app.js
dist/get-order/app.js
dist/project-order-state/app.js
```

Luego cada zip se genera con `zip -j`, para que dentro del `.zip` el archivo quede en la raíz:

```text
app.js
```

Eso tiene que coincidir con el handler de Lambda:

```hcl
handler = "app.handler"
```

`app.handler` significa:

- archivo: `app.js`
- export: `handler`

Por eso el zip no debe contener `dist/create-order/app.js` como ruta interna. Debe contener directamente `app.js`.

### Qué actualiza Terraform exactamente

Si solo cambió el zip, Terraform actualiza el **código** de la Lambda. No recrea la función completa ni cambia DynamoDB, API Gateway, EventBridge o Step Functions.

Si además cambias configuración en Terraform, por ejemplo:

- variables de entorno
- memoria
- timeout
- runtime
- permisos IAM

entonces Terraform también actualiza esa configuración.

### Cómo verlo en un plan

Puedes verificarlo antes del `apply`:

```bash
terraform plan
```

Cuando solo cambia el código, deberías ver cambios en el recurso `aws_lambda_function`, normalmente asociados a `source_code_hash`. Esa es la señal de que Terraform detectó un zip distinto y va a subir código nuevo.

### Resumen mental

```
src/functions/create-order/app.js
        ↓ npm run build
dist/create-order/app.js
        ↓ npm run zip
dist/create-order/app.zip
        ↓ filebase64sha256(...)
source_code_hash cambia
        ↓ terraform apply
AWS Lambda recibe código nuevo
```

La regla práctica es: **Terraform despliega zips, no archivos fuente**. El cambio de código solo llega a AWS si el zip final cambia.

---

## GitHub Actions

Hay dos workflows:

| Workflow | Trigger | Qué hace |
|---|---|---|
| `terraform-plan.yml` | PR hacia `main` | Corre `terraform plan` y comenta el resultado en el PR |
| `terraform-apply.yml` | Push a `main` o disparo manual | Corre `terraform apply` |

El disparo manual está disponible en **Actions → Terraform Apply → Run workflow**. Permite seleccionar la rama a desplegar (por defecto `main`).

### Autenticación: OIDC (sin credenciales almacenadas)

GitHub Actions no usa `AWS_ACCESS_KEY_ID` / `AWS_SECRET_ACCESS_KEY`. En cambio, asume un rol IAM mediante OIDC: GitHub presenta un token firmado por cada ejecución, AWS lo verifica, y emite credenciales temporales de corta duración. Nada se almacena.

### Setup (una sola vez)

**1. Crear el rol OIDC en AWS**

El bootstrap ya incluye el proveedor OIDC y el rol. Pasa el repo como variable:

```bash
cd terraform/bootstrap
terraform apply -var="github_repo=<owner>/<repo>"
```

El output muestra el ARN del rol:
```
github_actions_role_arn = "arn:aws:iam::744872514898:role/novashop-github-actions-role"
```

**2. Guardar el ARN como secret en GitHub**

En el repositorio: **Settings → Secrets and variables → Actions → New repository secret**

- Name: `AWS_ROLE_ARN`
- Value: el ARN del output anterior

**3. (Opcional) Configurar el environment `production`**

El workflow de apply usa `environment: production`. Si se crea en **Settings → Environments → New environment**, se puede añadir una regla de aprobación manual antes de cada deploy.

---

## Destruir la infraestructura

```bash
terraform destroy
```

> El bucket S3 del bootstrap tiene `prevent_destroy = true`. Para destruirlo hay que editar ese bloque y aplicar de nuevo antes de hacer destroy.
