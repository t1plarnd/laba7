terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

provider "aws" {
  access_key                  = "test"
  secret_key                  = "test"
  region                      = "us-east-1"
  skip_credentials_validation = true
  skip_metadata_api_check     = true
  skip_requesting_account_id  = true
  s3_use_path_style           = true

  endpoints {
    s3     = "http://127.0.0.1:4566"
    lambda = "http://127.0.0.1:4566"
    iam    = "http://127.0.0.1:4566"
    ssm    = "http://127.0.0.1:4566"
  }
}

resource "aws_s3_bucket" "start" {
  bucket = "s3-start-bucket"
}

resource "aws_s3_bucket" "finish" {
  bucket = "s3-finish-bucket"
}

resource "aws_s3_bucket_lifecycle_configuration" "start_lifecycle" {
  bucket = aws_s3_bucket.start.id

  rule {
    id     = "clean-old-files"
    status = "Enabled"
    filter {}
    expiration { days = 1 }
  }
}

resource "aws_ssm_parameter" "file_prefix" {
  name  = "/lambda/filename_prefix"
  type  = "String"
  value = "copied_via_ssm_"
}

resource "aws_iam_role" "lambda_role" {
  name = "lambda-s3-ssm-role"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action    = "sts:AssumeRole"
      Effect    = "Allow"
      Principal = { Service = "lambda.amazonaws.com" }
    }]
  })
}

data "archive_file" "lambda_zip" {
  type        = "zip"
  source_dir  = "${path.module}/lambda_code"
  output_path = "${path.module}/lambda_function.zip"
}

resource "aws_lambda_function" "s3_copier" {
  filename         = data.archive_file.lambda_zip.output_path
  function_name    = "s3-ssm-file-copier"
  role             = aws_iam_role.lambda_role.arn
  handler          = "index.handler"
  runtime          = "python3.10"
  source_code_hash = data.archive_file.lambda_zip.output_base64sha256

  environment {
    variables = {
      TARGET_BUCKET       = aws_s3_bucket.finish.id
      SSM_PARAMETER_NAME  = aws_ssm_parameter.file_prefix.name
      LOCALSTACK_HOSTNAME = "localhost"
    }
  }
}

resource "aws_lambda_permission" "allow_s3" {
  statement_id  = "AllowExecutionFromS3"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.s3_copier.function_name
  principal     = "s3.amazonaws.com"
  source_arn    = aws_s3_bucket.start.arn
}

resource "aws_s3_bucket_notification" "bucket_notification" {
  bucket = aws_s3_bucket.start.id

  lambda_function {
    lambda_function_arn = aws_lambda_function.s3_copier.arn
    events              = ["s3:ObjectCreated:*"]
  }
  depends_on = [aws_lambda_permission.allow_s3]
}