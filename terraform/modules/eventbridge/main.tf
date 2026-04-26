resource "aws_cloudwatch_event_bus" "this" {
  name = var.bus_name
}

resource "aws_cloudwatch_event_rule" "order_submitted" {
  name           = "${var.prefix}-order-submitted"
  event_bus_name = aws_cloudwatch_event_bus.this.name
  description    = "Enruta OrderSubmitted hacia el workflow de Step Functions."

  event_pattern = jsonencode({
    source      = ["com.novashop.orders"]
    detail-type = ["OrderSubmitted"]
  })
}

# Rol que EventBridge asume para iniciar ejecuciones de Step Functions
resource "aws_iam_role" "invoke_sfn" {
  name = "${var.prefix}-eb-invoke-sfn-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "events.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy" "invoke_sfn" {
  name = "${var.prefix}-eb-invoke-sfn-policy"
  role = aws_iam_role.invoke_sfn.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = "states:StartExecution"
      Resource = var.state_machine_arn
    }]
  })
}

resource "aws_cloudwatch_event_target" "step_functions" {
  rule           = aws_cloudwatch_event_rule.order_submitted.name
  event_bus_name = aws_cloudwatch_event_bus.this.name
  target_id      = "StartOrderWorkflow"
  arn            = var.state_machine_arn
  role_arn       = aws_iam_role.invoke_sfn.arn

  # Pasa solo el campo detail del evento a Step Functions.
  # Así las Lambdas reciben event.orderId directamente (no event.detail.orderId).
  input_path = "$.detail"
}
