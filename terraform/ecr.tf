# VIGILANCE : force_delete = true supprime le repo même s'il contient des images.
# Pratique pour un lab (terraform destroy sans friction), à retirer en production.
resource "aws_ecr_repository" "api" {
  name                 = "${var.project_name}-repo"
  image_tag_mutability = "MUTABLE"
  image_scanning_configuration {
    scan_on_push = true # détecte les CVE à chaque push
  }

  force_delete = true
  tags         = { Name = "${var.project_name}-repo" }
}

# VIGILANCE : le tag :latest utilisé dans la task definition pointe toujours sur la
# dernière image pushée. En production, préférer un tag immuable (commit SHA, version)
# pour garantir la reproductibilité et éviter les déploiements involontaires.
resource "aws_ecr_lifecycle_policy" "api" {
  repository = aws_ecr_repository.api.name
  policy = jsonencode({
    rules = [{
      rulePriority = 1
      description  = "Keep last 5 images"
      selection = {
        tagStatus   = "any"
        countType   = "imageCountMoreThan"
        countNumber = 5
      }
      action = { type = "expire" }
    }]
  })
}
