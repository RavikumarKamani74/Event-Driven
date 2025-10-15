terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }

  required_version = ">= 1.3.0"
}

provider "aws" {
  region = "us-east-1"
}

# ---------------------------------------------------------
# IAM Role for all Lambda functions
# ---------------------------------------------------------
resource "aws_iam_role" "lambda_role" {
  name = "event-driven-lambda-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17",
    Statement = [{
      Effect = "Allow",
      Action = "sts:AssumeRole",
      Principal = {
        Service = "lambda.amazonaws.com"
      }
    }]
  })
}

# Attach AWS managed Lambda execution policy
resource "aws_iam_role_policy_attachment" "lambda_basic_execution" {
  role       = aws_iam_role.lambda_role.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
}

# Add custom inline policy for S3 and Lambda invoke access
resource "aws_iam_role_policy" "lambda_permissions" {
  name = "lambda-custom-access"
  role = aws_iam_role.lambda_role.id

  policy = jsonencode({
    Version = "2012-10-17",
    Statement = [
      {
        Sid: "S3Access",
        Effect: "Allow",
        Action: [
          "s3:GetObject",
          "s3:PutObject",
          "s3:ListBucket"
        ],
        Resource: [
          "arn:aws:s3:::event-driven-raw-data-bucket",
          "arn:aws:s3:::event-driven-raw-data-bucket/*",
          "arn:aws:s3:::event-driven-processed-data-bucket",
          "arn:aws:s3:::event-driven-processed-data-bucket/*",
          "arn:aws:s3:::event-driven-reports-bucket",
          "arn:aws:s3:::event-driven-reports-bucket/*"
        ]
      },
      {
        Sid: "LambdaInvokeAccess",
        Effect: "Allow",
        Action: [
          "lambda:InvokeFunction"
        ],
        Resource: "arn:aws:lambda:us-east-1:*:function:*"
      }
    ]
  })
}

# ---------------------------------------------------------
# S3 Buckets
# ---------------------------------------------------------
resource "aws_s3_bucket" "raw_data" {
  bucket = "event-driven-raw-data-bucket"
}

resource "aws_s3_bucket" "processed_data" {
  bucket = "event-driven-processed-data-bucket"
}

resource "aws_s3_bucket" "reports" {
  bucket = "event-driven-reports-bucket"
}

# ---------------------------------------------------------
# Lambda Functions
# ---------------------------------------------------------
resource "aws_lambda_function" "ingest" {
  function_name = "lambda_ingest"
  runtime       = "python3.9"
  role          = aws_iam_role.lambda_role.arn
  handler       = "lambda_ingest.lambda_handler"
  filename      = "./../app/lambda_ingest.zip"
  timeout       = 10
  memory_size   = 256
}

resource "aws_lambda_function" "process" {
  function_name = "lambda_process"
  runtime       = "python3.9"
  role          = aws_iam_role.lambda_role.arn
  handler       = "lambda_process.lambda_handler"
  filename      = "./../app/lambda_process.zip"
  timeout       = 15
  memory_size   = 256
}

resource "aws_lambda_function" "report" {
  function_name = "lambda_report"
  runtime       = "python3.9"
  role          = aws_iam_role.lambda_role.arn
  handler       = "lambda_report.lambda_handler"
  filename      = "./../app/lambda_report.zip"
  timeout       = 20
  memory_size   = 256
}

# ---------------------------------------------------------
# S3 → Lambda Trigger (raw_data → lambda_ingest)
# ---------------------------------------------------------
resource "aws_lambda_permission" "allow_s3_trigger" {
  statement_id  = "AllowS3Invoke"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.ingest.function_name
  principal     = "s3.amazonaws.com"
  source_arn    = aws_s3_bucket.raw_data.arn
}

resource "aws_s3_bucket_notification" "s3_trigger" {
  bucket = aws_s3_bucket.raw_data.id

  lambda_function {
    lambda_function_arn = aws_lambda_function.ingest.arn
    events              = ["s3:ObjectCreated:*"]
  }

  depends_on = [aws_lambda_permission.allow_s3_trigger]
}

# ---------------------------------------------------------
# CloudWatch Scheduled Event (daily report)
# ---------------------------------------------------------
resource "aws_cloudwatch_event_rule" "daily_report_rule" {
  name                = "daily-report-rule"
  schedule_expression = "rate(1 day)"
}

resource "aws_cloudwatch_event_target" "daily_report_target" {
  rule      = aws_cloudwatch_event_rule.daily_report_rule.name
  target_id = "lambda-report"
  arn       = aws_lambda_function.report.arn
}

resource "aws_lambda_permission" "allow_cloudwatch" {
  statement_id  = "AllowExecutionFromCloudWatch"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.report.function_name
  principal     = "events.amazonaws.com"
  source_arn    = aws_cloudwatch_event_rule.daily_report_rule.arn
}

# ---------------------------------------------------------
# Outputs
# ---------------------------------------------------------
output "lambda_functions" {
  value = [
    aws_lambda_function.ingest.function_name,
    aws_lambda_function.process.function_name,
    aws_lambda_function.report.function_name
  ]
}

output "s3_buckets" {
  value = [
    aws_s3_bucket.raw_data.bucket,
    aws_s3_bucket.processed_data.bucket,
    aws_s3_bucket.reports.bucket
  ]
}
