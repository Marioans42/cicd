# CloudFront Function : supprime le préfixe /api avant de transmettre à l'ALB.
# Le frontend appelle /api/products → CloudFront reçoit /api/products → ALB reçoit /products.
resource "aws_cloudfront_function" "strip_api_prefix" {
  name    = "${var.project_name}-strip-api"
  runtime = "cloudfront-js-2.0"
  publish = true
  code    = <<-EOF
    async function handler(event) {
      var request = event.request;
      request.uri = request.uri.replace(/^\/api/, '') || '/';
      return request;
    }
  EOF
}

# OAC : authentifie les requêtes CloudFront → S3 via SigV4.
# VIGILANCE : nécessite que la bucket policy autorise cloudfront.amazonaws.com + SourceArn,
# ET que la KMS key policy autorise kms:Decrypt pour cloudfront.amazonaws.com.
resource "aws_cloudfront_origin_access_control" "s3" {
  name                              = "${var.project_name}-oac"
  origin_access_control_origin_type = "s3"
  signing_behavior                  = "always"
  signing_protocol                  = "sigv4"
}

resource "aws_cloudfront_distribution" "main" {
  enabled             = true
  default_root_object = "index.html"
  price_class         = "PriceClass_100"

  # Origin 1 : S3 — sert le frontend Angular (accès privé via OAC)
  origin {
    origin_id                = "s3-origin"
    domain_name              = aws_s3_bucket.main.bucket_regional_domain_name
    origin_access_control_id = aws_cloudfront_origin_access_control.s3.id
  }

  # Origin 2 : ALB — sert l'API backend sur /api/*
  # VIGILANCE : origin_protocol_policy = "http-only" car l'ALB n'a pas de certificat HTTPS.
  # CloudFront termine le TLS côté client ; la connexion CloudFront → ALB reste en HTTP
  # dans le VPC (réseau privé AWS).
  origin {
    origin_id   = "alb-origin"
    domain_name = aws_lb.api.dns_name
    custom_origin_config {
      http_port              = 80
      https_port             = 443
      origin_protocol_policy = "http-only"
      origin_ssl_protocols   = ["TLSv1.2"]
    }
  }

  # Behavior /api/* → ALB
  # VIGILANCE : CachingDisabled obligatoire pour une API (chaque requête doit atteindre l'origine).
  # VIGILANCE : AllViewer forwarde tous les headers du viewer vers l'ALB, y compris Authorization.
  # En production, préférer AllViewerExceptHostHeader pour éviter de transmettre le Host
  # CloudFront à l'ALB (peut provoquer des erreurs de routing si l'ALB a des règles Host-based).
  ordered_cache_behavior {
    path_pattern             = "/api/*"
    target_origin_id         = "alb-origin"
    viewer_protocol_policy   = "redirect-to-https"
    allowed_methods          = ["DELETE", "GET", "HEAD", "OPTIONS", "PATCH", "POST", "PUT"]
    cached_methods           = ["GET", "HEAD"]
    cache_policy_id          = "4135ea2d-6df8-44a3-9df3-4b5a84be39ad" # CachingDisabled
    origin_request_policy_id = "216adef6-5c7f-47e4-b989-5492eafa07d3" # AllViewer

    function_association {
      event_type   = "viewer-request"
      function_arn = aws_cloudfront_function.strip_api_prefix.arn
    }
  }

  # Behavior par défaut → S3 (frontend)
  default_cache_behavior {
    target_origin_id       = "s3-origin"
    viewer_protocol_policy = "redirect-to-https"
    allowed_methods        = ["GET", "HEAD"]
    cached_methods         = ["GET", "HEAD"]
    cache_policy_id        = "658327ea-f89d-4fab-a63d-7e88639e58f6" # CachingOptimized
  }

  # VIGILANCE : avec block_public_access sur S3, les objets absents retournent 403 (pas 404).
  # Les deux codes doivent renvoyer index.html pour que le routing Angular (SPA) fonctionne.
  custom_error_response {
    error_code         = 403
    response_code      = 200
    response_page_path = "/index.html"
  }

  custom_error_response {
    error_code         = 404
    response_code      = 200
    response_page_path = "/index.html"
  }

  restrictions {
    geo_restriction { restriction_type = "none" }
  }

  viewer_certificate {
    cloudfront_default_certificate = true
  }
}

# Invalide le cache CloudFront automatiquement quand les fichiers frontend changent.
# VIGILANCE : utiliser PowerShell comme interpreter sur Windows — cmd.exe ne gère pas
# correctement les guillemets simples ni le caractère /* dans les commandes AWS CLI.
resource "null_resource" "invalidate_cf" {
  triggers = {
    files = sha256(join("", [for f in fileset(local.frontend_dist, "**/*") : filemd5("${local.frontend_dist}/${f}")]))
  }

  provisioner "local-exec" {
    interpreter = ["PowerShell", "-Command"]
    command     = "aws cloudfront create-invalidation --distribution-id ${aws_cloudfront_distribution.main.id} --paths '/*'"
  }
}
