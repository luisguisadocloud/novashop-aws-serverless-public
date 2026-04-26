# Políticas IAM inline para cada Lambda.
# Principio de least privilege: cada función recibe solo los permisos que necesita.

data "aws_iam_policy_document" "lambda_create_order" {
  statement {
    sid       = "WriteEventStore"
    actions   = ["dynamodb:PutItem"]
    resources = [module.event_store.arn]
  }
}

data "aws_iam_policy_document" "lambda_get_order" {
  statement {
    sid       = "ReadModel"
    actions   = ["dynamodb:GetItem"]
    resources = [module.read_model.arn]
  }
}

# project-order-state necesita tres grupos de permisos:
#   1. Actualizar el read model
#   2. Publicar eventos en EventBridge
#   3. Leer el DynamoDB Stream del event store
data "aws_iam_policy_document" "lambda_project_order_state" {
  statement {
    sid       = "WriteReadModel"
    actions   = ["dynamodb:PutItem", "dynamodb:UpdateItem"]
    resources = [module.read_model.arn]
  }

  statement {
    sid       = "PublishEvents"
    actions   = ["events:PutEvents"]
    resources = [local.event_bus_arn]
  }

  statement {
    sid = "ReadDynamoDBStream"
    actions = [
      "dynamodb:GetRecords",
      "dynamodb:GetShardIterator",
      "dynamodb:DescribeStream",
      "dynamodb:ListStreams",
    ]
    resources = [module.event_store.stream_arn]
  }
}

# Las cuatro Lambdas del workflow solo necesitan escribir en el event store.
data "aws_iam_policy_document" "lambda_workflow" {
  statement {
    sid       = "WriteEventStore"
    actions   = ["dynamodb:PutItem"]
    resources = [module.event_store.arn]
  }
}

data "aws_iam_policy_document" "lambda_process_order_blocking" {
  statement {
    sid       = "WriteBlockingOrders"
    actions   = ["dynamodb:PutItem"]
    resources = [module.blocking_orders_table.arn]
  }
}
