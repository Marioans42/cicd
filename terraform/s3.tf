
locals {
  account_id  = data.aws_caller_identity.current.account_id
  bucket_main = "${var.project_name}-main-${local.account_id}"
}

# ============================================
# KMS — clé pour chiffrer le bucket
# ============================================
resource "aws_kms_key" "s3" {
  description             = "KMS key for S3 lab"
  deletion_window_in_days = 7
}

resource "aws_kms_alias" "s3" {
  name          = "alias/${var.project_name}-s3"
  target_key_id = aws_kms_key.s3.key_id
}

# VIGILANCE : toute key policy custom doit inclure EnableIAMPermissions (root account).
# Sans ce statement, le compte perd définitivement l'accès à la clé même en tant qu'admin.
# VIGILANCE : CloudFront avec OAC ne peut pas lire les objets SSE-KMS sans kms:Decrypt explicite.
resource "aws_kms_key_policy" "s3" {
  key_id = aws_kms_key.s3.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "EnableIAMPermissions"
        Effect = "Allow"
        Principal = {
          AWS = "arn:aws:iam::${local.account_id}:root"
        }
        Action   = "kms:*"
        Resource = "*"
      },
      {
        Sid    = "AllowCloudFrontDecrypt"
        Effect = "Allow"
        Principal = {
          Service = "cloudfront.amazonaws.com"
        }
        Action   = ["kms:Decrypt", "kms:GenerateDataKey*"]
        Resource = "*"
        Condition = {
          StringEquals = {
            "AWS:SourceArn" = aws_cloudfront_distribution.main.arn
          }
        }
      }
    ]
  })
}

# ============================================
# BUCKET PRINCIPAL (eu-west-3)
# ============================================
resource "aws_s3_bucket" "main" {
  bucket        = local.bucket_main
  force_destroy = true # autorise terraform destroy même si non vide
}

resource "aws_s3_bucket_versioning" "main" {
  bucket = aws_s3_bucket.main.id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "main" {
  bucket = aws_s3_bucket.main.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm     = "aws:kms"
      kms_master_key_id = aws_kms_key.s3.arn
    }
    bucket_key_enabled = true # réduit les coûts d'appels KMS
  }
}

# VIGILANCE : avec block_public_access activé, S3 retourne 403 (pas 404) pour les objets
# absents. CloudFront doit avoir un custom_error_response pour 403 → index.html (SPA).
resource "aws_s3_bucket_public_access_block" "main" {
  bucket                  = aws_s3_bucket.main.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# VIGILANCE : les transitions vers GLACIER s'appliquent à tous les objets incluant les
# assets frontend. Glacier rend les objets illisibles par CloudFront. Adapter les durées
# si les fichiers sont remplacés fréquemment (chaque déploiement crée de nouvelles versions).
resource "aws_s3_bucket_lifecycle_configuration" "main" {
  bucket = aws_s3_bucket.main.id

  rule {
    id     = "archive-and-expire"
    status = "Enabled"

    filter {}

    transition {
      days          = 30
      storage_class = "STANDARD_IA"
    }
    transition {
      days          = 90
      storage_class = "GLACIER"
    }
    expiration {
      days = 365
    }

    noncurrent_version_transition {
      noncurrent_days = 30
      storage_class   = "GLACIER"
    }
    noncurrent_version_expiration {
      noncurrent_days = 90
    }
  }
}

# ============================================
# BUCKET POLICY
# ============================================
resource "aws_s3_bucket_policy" "main" {
  bucket = aws_s3_bucket.main.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid       = "DenyInsecureTransport"
        Effect    = "Deny"
        Principal = "*"
        Action    = "s3:*"
        Resource = [
          aws_s3_bucket.main.arn,
          "${aws_s3_bucket.main.arn}/*"
        ]
        Condition = {
          Bool = { "aws:SecureTransport" = "false" }
        }
      },
      {
        Sid       = "AllowCloudFrontReadViaOAC"
        Effect    = "Allow"
        Principal = { Service = "cloudfront.amazonaws.com" }
        Action    = "s3:GetObject"
        Resource  = "${aws_s3_bucket.main.arn}/*"
        Condition = {
          StringEquals = {
            "AWS:SourceArn" = aws_cloudfront_distribution.main.arn
          }
        }
      }
    ]
  })
}

locals {
  frontend_dist = "${path.module}/../frontend/dist/frontend/browser"

  mime_types = {
    "html"  = "text/html"
    "css"   = "text/css"
    "js"    = "application/javascript"
    "json"  = "application/json"
    "png"   = "image/png"
    "jpg"   = "image/jpeg"
    "svg"   = "image/svg+xml"
    "ico"   = "image/x-icon"
    "txt"   = "text/plain"
    "woff"  = "font/woff"
    "woff2" = "font/woff2"
  }
}

# Généré par Terraform à partir des outputs Cognito — plus besoin de hardcoder dans le frontend
resource "aws_s3_object" "app_config" {
  bucket       = aws_s3_bucket.main.id
  key          = "assets/config.json"
  content_type = "application/json"
  content = templatefile("${path.module}/../frontend/config.json.tpl", {
    issuer_uri = "https://cognito-idp.${var.aws_region}.amazonaws.com/${aws_cognito_user_pool.main.id}"
    client_id  = aws_cognito_user_pool_client.app.id
  })
}

resource "aws_s3_object" "frontend" {
  for_each = fileset(local.frontend_dist, "**/*")

  bucket       = aws_s3_bucket.main.id
  key          = each.value
  source       = "${local.frontend_dist}/${each.value}"
  etag         = filemd5("${local.frontend_dist}/${each.value}")
  content_type = lookup(local.mime_types, regex("[^.]+$", each.value), "application/octet-stream")
}
