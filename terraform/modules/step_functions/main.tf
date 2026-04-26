resource "aws_iam_role" "this" {
  name = "${var.prefix}-sfn-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "states.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy" "invoke_lambdas" {
  name = "${var.prefix}-sfn-invoke-lambdas"
  role = aws_iam_role.this.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Action = "lambda:InvokeFunction"
      Resource = [
        var.reserve_inventory_arn,
        var.fraud_check_arn,
        var.authorize_payment_arn,
        var.complete_order_arn,
        var.refund_payment_arn,
        var.release_inventory_arn,
        var.fail_order_arn,
      ]
    }]
  })
}

resource "aws_sfn_state_machine" "this" {
  name     = "${var.prefix}-order-workflow"
  role_arn = aws_iam_role.this.arn
  type     = "STANDARD"

  definition = templatefile("${path.module}/asl.tpl.json", {
    reserve_inventory_arn = var.reserve_inventory_arn
    fraud_check_arn       = var.fraud_check_arn
    authorize_payment_arn = var.authorize_payment_arn
    complete_order_arn    = var.complete_order_arn
    refund_payment_arn    = var.refund_payment_arn
    release_inventory_arn = var.release_inventory_arn
    fail_order_arn        = var.fail_order_arn
  })
}
