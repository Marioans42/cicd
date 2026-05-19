
resource "aws_sqs_queue" "product_events_dlq" {
  name                      = "${var.project_name}-order-queue"
  message_retention_seconds = 1209600
}
resource "aws_sqs_queue" "product_events" {
  name                       = "${var.project_name}-queue"
  visibility_timeout_seconds = 30
  message_retention_seconds  = 86400
  redrive_policy = jsonencode({
    deadLetterTargetArn = aws_sqs_queue.product_events_dlq.arn
    maxReceiveCount     = 3
  })
}

resource "aws_iam_role" "lambda_execution" {
  name = "${var.project_name}-lambda-execution-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "lambda.amazonaws.com"
        }
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "lambda_execution_basic" {
  role       = aws_iam_role.lambda_execution.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
}

resource "aws_iam_role_policy" "lambda_sqs_access" {
  name = "${var.project_name}-lambda-sqs-access"
  role = aws_iam_role.lambda_execution.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "sqs:ReceiveMessage",
          "sqs:DeleteMessage",
          "sqs:GetQueueAttributes"
        ]
        Resource = aws_sqs_queue.product_events.arn
      }
    ]
  })
}

# === Lambda Function ===

# Log group explicite pour contrôler la rétention (sinon Lambda le crée sans expiration)
resource "aws_cloudwatch_log_group" "lambda" {
  name              = "/aws/lambda/${var.project_name}-product-processor"
  retention_in_days = 7
}

# On uploade le fat jar directement — Lambda Java accepte un jar sans wrapper zip
resource "aws_lambda_function" "product_processor" {
  function_name = "${var.project_name}-product-processor"
  role          = aws_iam_role.lambda_execution.arn

  filename         = "${path.module}/../lambda/target/product-processor.jar"
  source_code_hash = filebase64sha256("${path.module}/../lambda/target/product-processor.jar")

  runtime     = "java21"
  handler     = "com.saalab.lambda.ProductProcessor::handleRequest"
  timeout     = 30
  memory_size = 512

  depends_on = [aws_cloudwatch_log_group.lambda]
}

# Branche la queue sur la Lambda : AWS pull les messages et appelle handleRequest
resource "aws_lambda_event_source_mapping" "sqs" {
  event_source_arn = aws_sqs_queue.product_events.arn
  function_name    = aws_lambda_function.product_processor.arn
  batch_size       = 10
}

# === ECS task role : permission d'envoyer dans la queue ===
# Le task role est défini dans ecs.tf — on y ajoute le droit sqs:SendMessage
resource "aws_iam_role_policy" "task_sqs" {
  role = aws_iam_role.task.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["sqs:SendMessage"]
      Resource = aws_sqs_queue.product_events.arn
    }]
  })
}