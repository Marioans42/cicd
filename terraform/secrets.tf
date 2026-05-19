resource "aws_secretsmanager_secret" "db" {
  name                    = "${var.project_name}-db-credentials"
  description             = "Database credentials for RDS instance"
  recovery_window_in_days = 0

  tags = {
    Name = "${var.project_name}-db-credentials"
  }
}

resource "aws_secretsmanager_secret_version" "db" {
  secret_id = aws_secretsmanager_secret.db.id
  secret_string = jsonencode({
    username = var.db_username
    password = random_password.db_password.result
  })
}