# ─────────────────────────────────────────────
# DynamoDB
# ─────────────────────────────────────────────

module "event_store" {
  source           = "./modules/dynamodb"
  table_name       = "${local.prefix}-orders"
  hash_key         = "orderId"
  range_key        = "version"
  range_key_type   = "N"
  enable_streams   = true
  stream_view_type = "NEW_IMAGE"
}

module "read_model" {
  source     = "./modules/dynamodb"
  table_name = "${local.prefix}-orders-state"
  hash_key   = "orderId"
}

module "blocking_orders_table" {
  source     = "./modules/dynamodb"
  table_name = "${local.prefix}-orders-blocking"
  hash_key   = "orderId"
}

# ─────────────────────────────────────────────
# Lambda functions
# ─────────────────────────────────────────────

module "lambda_create_order" {
  source   = "./modules/lambda"
  name     = "create-order"
  prefix   = local.prefix
  zip_path = "${path.root}/../dist/create-order/app.zip"

  environment_variables = {
    EVENT_STORE_TABLE = module.event_store.name
  }

  extra_policy_json = data.aws_iam_policy_document.lambda_create_order.json
}

module "lambda_get_order" {
  source   = "./modules/lambda"
  name     = "get-order"
  prefix   = local.prefix
  zip_path = "${path.root}/../dist/get-order/app.zip"

  environment_variables = {
    READ_MODEL_TABLE = module.read_model.name
  }

  extra_policy_json = data.aws_iam_policy_document.lambda_get_order.json
}

module "lambda_project_order_state" {
  source   = "./modules/lambda"
  name     = "project-order-state"
  prefix   = local.prefix
  zip_path = "${path.root}/../dist/project-order-state/app.zip"

  environment_variables = {
    READ_MODEL_TABLE = module.read_model.name
    EVENT_BUS_NAME   = local.event_bus_name
  }

  extra_policy_json = data.aws_iam_policy_document.lambda_project_order_state.json
}

module "lambda_reserve_inventory" {
  source   = "./modules/lambda"
  name     = "reserve-inventory"
  prefix   = local.prefix
  zip_path = "${path.root}/../dist/reserve-inventory/app.zip"

  environment_variables = {
    EVENT_STORE_TABLE  = module.event_store.name
    SIMULATED_DELAY_MS = tostring(var.simulated_delay_ms)
  }

  extra_policy_json = data.aws_iam_policy_document.lambda_workflow.json
}

module "lambda_authorize_payment" {
  source   = "./modules/lambda"
  name     = "authorize-payment"
  prefix   = local.prefix
  zip_path = "${path.root}/../dist/authorize-payment/app.zip"

  environment_variables = {
    EVENT_STORE_TABLE  = module.event_store.name
    SIMULATED_DELAY_MS = tostring(var.simulated_delay_ms)
  }

  extra_policy_json = data.aws_iam_policy_document.lambda_workflow.json
}

module "lambda_complete_order" {
  source   = "./modules/lambda"
  name     = "complete-order"
  prefix   = local.prefix
  zip_path = "${path.root}/../dist/complete-order/app.zip"

  environment_variables = {
    EVENT_STORE_TABLE  = module.event_store.name
    SIMULATED_DELAY_MS = tostring(var.simulated_delay_ms)
  }

  extra_policy_json = data.aws_iam_policy_document.lambda_workflow.json
}

module "lambda_process_order_blocking" {
  source   = "./modules/lambda"
  name     = "process-order-blocking"
  prefix   = local.prefix
  zip_path = "${path.root}/../dist/process-order-blocking/app.zip"

  environment_variables = {
    BLOCKING_ORDERS_TABLE = module.blocking_orders_table.name
    SIMULATED_DELAY_MS    = tostring(var.simulated_delay_ms)
  }

  extra_policy_json = data.aws_iam_policy_document.lambda_process_order_blocking.json
}

module "lambda_fail_order" {
  source   = "./modules/lambda"
  name     = "fail-order"
  prefix   = local.prefix
  zip_path = "${path.root}/../dist/fail-order/app.zip"

  environment_variables = {
    EVENT_STORE_TABLE  = module.event_store.name
    SIMULATED_DELAY_MS = tostring(var.simulated_delay_ms)
  }

  extra_policy_json = data.aws_iam_policy_document.lambda_workflow.json
}

module "lambda_fraud_check" {
  source   = "./modules/lambda"
  name     = "fraud-check"
  prefix   = local.prefix
  zip_path = "${path.root}/../dist/fraud-check/app.zip"

  environment_variables = {
    EVENT_STORE_TABLE  = module.event_store.name
    SIMULATED_DELAY_MS = tostring(var.simulated_delay_ms)
  }

  extra_policy_json = data.aws_iam_policy_document.lambda_workflow.json
}

module "lambda_refund_payment" {
  source   = "./modules/lambda"
  name     = "refund-payment"
  prefix   = local.prefix
  zip_path = "${path.root}/../dist/refund-payment/app.zip"

  environment_variables = {
    EVENT_STORE_TABLE  = module.event_store.name
    SIMULATED_DELAY_MS = tostring(var.simulated_delay_ms)
  }

  extra_policy_json = data.aws_iam_policy_document.lambda_workflow.json
}

module "lambda_release_inventory" {
  source   = "./modules/lambda"
  name     = "release-inventory"
  prefix   = local.prefix
  zip_path = "${path.root}/../dist/release-inventory/app.zip"

  environment_variables = {
    EVENT_STORE_TABLE  = module.event_store.name
    SIMULATED_DELAY_MS = tostring(var.simulated_delay_ms)
  }

  extra_policy_json = data.aws_iam_policy_document.lambda_workflow.json
}

# Trigger: DynamoDB Streams → project-order-state
resource "aws_lambda_event_source_mapping" "streams" {
  event_source_arn  = module.event_store.stream_arn
  function_name     = module.lambda_project_order_state.arn
  starting_position = "LATEST"
  batch_size        = 10
}

# ─────────────────────────────────────────────
# Step Functions
# ─────────────────────────────────────────────

module "step_functions" {
  source = "./modules/step_functions"
  prefix = local.prefix

  reserve_inventory_arn = module.lambda_reserve_inventory.arn
  fraud_check_arn       = module.lambda_fraud_check.arn
  authorize_payment_arn = module.lambda_authorize_payment.arn
  complete_order_arn    = module.lambda_complete_order.arn
  refund_payment_arn    = module.lambda_refund_payment.arn
  release_inventory_arn = module.lambda_release_inventory.arn
  fail_order_arn        = module.lambda_fail_order.arn
}

# ─────────────────────────────────────────────
# EventBridge
# ─────────────────────────────────────────────

module "eventbridge" {
  source = "./modules/eventbridge"
  prefix = local.prefix

  bus_name          = local.event_bus_name
  state_machine_arn = module.step_functions.arn
}

# ─────────────────────────────────────────────
# API Gateway (REST)
# ─────────────────────────────────────────────

module "api_gateway" {
  source = "./modules/api_gateway"
  prefix = local.prefix
  env    = var.env

  create_order_invoke_arn    = module.lambda_create_order.invoke_arn
  create_order_function_name = module.lambda_create_order.name
  get_order_invoke_arn       = module.lambda_get_order.invoke_arn
  get_order_function_name    = module.lambda_get_order.name

  process_order_blocking_invoke_arn    = module.lambda_process_order_blocking.invoke_arn
  process_order_blocking_function_name = module.lambda_process_order_blocking.name
}
