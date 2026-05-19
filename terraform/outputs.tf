output "frontend_url" {
  value = "https://${aws_cloudfront_distribution.main.domain_name}"
}

output "alb_url" {
  value = "http://${aws_lb.api.dns_name}"
}

output "ecr_url" {
  value = aws_ecr_repository.api.repository_url
}

output "cognito_domain" {
  value = aws_cognito_user_pool_domain.main.domain
}

output "cognito_user_pool_id" {
  value = aws_cognito_user_pool.main.id
}

output "app_client_id" {
  value = aws_cognito_user_pool_client.app.id
}

output "sqs_queue_url" {
  value = aws_sqs_queue.product_events.url
}

output "sqs_dlq_url" {
  value = aws_sqs_queue.product_events_dlq.url
}