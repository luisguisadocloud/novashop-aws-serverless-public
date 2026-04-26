resource "aws_iam_role" "this" {
  name = "${var.prefix}-${var.name}-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "lambda.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

# Permisos básicos: escribir logs en CloudWatch
resource "aws_iam_role_policy_attachment" "basic_execution" {
  role       = aws_iam_role.this.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
}

# Permisos adicionales específicos de cada función (DynamoDB, EventBridge, etc.)
resource "aws_iam_role_policy" "extra" {
  count  = var.has_extra_policy ? 1 : 0
  name   = "${var.prefix}-${var.name}-policy"
  role   = aws_iam_role.this.id
  policy = var.extra_policy_json
}

resource "aws_lambda_function" "this" {
  function_name    = "${var.prefix}-${var.name}"
  role             = aws_iam_role.this.arn
  handler          = var.handler
  runtime          = var.runtime
  filename         = var.zip_path
  source_code_hash = try(filebase64sha256(var.zip_path), null)
  timeout          = var.timeout
  memory_size      = var.memory_size
  architectures    = ["x86_64"]

  environment {
    variables = var.environment_variables
  }
}
