variable "aws_region" {
  description = "Regiao da AWS"
  type        = string
  default     = "us-east-1"
}

variable "environment" {
  description = "Ambiente"
  type        = string
  default     = "dev"
}

variable "vpc_name" {
  description = "Nome da VPC"
  type        = string
  default     = "vpc-arandu"
}

variable "vpc_cidr" {
  description = "Bloco CIDR da VPC"
  type        = string
  default     = "10.0.0.0/16"
}

variable "subnets_config" {
  description = "Mapeamento das subnets"
  type = map(object({
    cidr                    = string
    az                      = string
    map_public_ip_on_launch = bool
    name                    = string
  }))
  default = {
    frontend_1 = {
      cidr                    = "10.0.1.0/24"
      az                      = "us-east-1a"
      map_public_ip_on_launch = true
      name                    = "subnet-frontend-publica-arandu"
    }
    frontend_2 = {
      cidr                    = "10.0.4.0/24"
      az                      = "us-east-1b"
      map_public_ip_on_launch = true
      name                    = "subnet-frontend-publica-arandu-2"
    }
    backend = {
      cidr                    = "10.0.2.0/24"
      az                      = "us-east-1a"
      map_public_ip_on_launch = false
      name                    = "subnet-backend-privada-arandu"
    }
    db_1 = {
      cidr                    = "10.0.3.0/24"
      az                      = "us-east-1a"
      map_public_ip_on_launch = false
      name                    = "subnet-privada-db-arandu"
    }
    db_2 = {
      cidr                    = "10.0.5.0/24"
      az                      = "us-east-1b"
      map_public_ip_on_launch = false
      name                    = "subnet-privada-db-arandu-2"
    }
  }
}

variable "key_name" {
  description = "Nome do par de chaves SSH"
  type        = string
  default     = "arandu-key"
}

variable "instance_type" {
  description = "Tipo das instancias EC2 de frontend"
  type        = string
  default     = "t3.micro"
}

variable "backend_instance_type" {
  description = "Tipo da EC2 de backend: Spring Boot, RabbitMQ e Grafana nao cabem em 1 GB"
  type        = string
  default     = "t3.small"
}

variable "ami_owner" {
  description = "Owner ID da AMI Canonical Ubuntu"
  type        = string
  default     = "099720109477"
}

variable "ami_filter" {
  description = "Filtro da AMI Ubuntu"
  type        = string
  default     = "ubuntu/images/hvm-ssd/ubuntu-jammy-22.04-amd64-server-*"
}

variable "frontend_docker_image" {
  description = "Imagem Docker do Frontend no Docker Hub, copiada para o ECR"
  type        = string
  default     = "pedrobarbosa996/arandu_digital:frontend"
}

variable "backend_docker_image" {
  description = "Imagem Docker do Backend no Docker Hub, copiada para o ECR"
  type        = string
  default     = "pedrobarbosa996/arandu_digital:backend"
}

variable "ecr_repository_name" {
  description = "Repositório ECR das imagens do frontend e do backend"
  type        = string
  default     = "arandu_digital"
}

variable "alb_name" {
  description = "Nome do ALB"
  type        = string
  default     = "alb-arandu-frontend"
}

variable "tg_frontend_name" {
  description = "Nome do Target Group do Frontend"
  type        = string
  default     = "tg-arandu-frontend"
}

variable "tg_backend_name" {
  description = "Nome do Target Group do Backend"
  type        = string
  default     = "tg-arandu-backend"
}

variable "efs_name" {
  description = "Nome do EFS"
  type        = string
  default     = "efs-arandu"
}

variable "s3_member_tag" {
  description = "Tag de membro para sufixo do S3"
  type        = string
  default     = "pedro"
}

variable "bucket_bronze_name" {
  description = "Nome do bucket bronze"
  type        = string
  default     = null
}

variable "bucket_silver_name" {
  description = "Nome do bucket silver"
  type        = string
  default     = null
}

variable "bucket_gold_name" {
  description = "Nome do bucket gold"
  type        = string
  default     = null
}

variable "rds_instance_id" {
  description = "Identificador da instancia RDS"
  type        = string
  default     = "rds-arandu-db"
}

variable "rds_db_name" {
  description = "Nome do schema do banco"
  type        = string
  default     = "bdClubeDesbravadores"
}

variable "rds_username" {
  description = "Usuario admin do banco"
  type        = string
  default     = "admin"
}

variable "rds_password" {
  description = "Senha do banco"
  type        = string
  default     = null
  sensitive   = true
}

variable "rds_class" {
  description = "Classe da instancia RDS"
  type        = string
  default     = "db.t3.micro"
}

variable "rds_allocated_storage" {
  description = "Armazenamento em GB do RDS"
  type        = number
  default     = 20
}

variable "sql_url" {
  description = "URL do script SQL inicial"
  type        = string
  default     = "https://raw.githubusercontent.com/CCO-A-2-Grupo-02-Projeto-de-Extensao/projeto-extensao-backend/main/bdClubeDesbravadores.sql"
}

variable "jwt_secret" {
  description = "Chave secreta JWT"
  type        = string
  default     = null
  sensitive   = true
}

variable "grafana_admin_password" {
  description = "Senha do admin do Grafana; vazio gera uma aleatoria"
  type        = string
  default     = null
  sensitive   = true
}

variable "grafana_demo" {
  description = "Grava os dados de demonstracao do Grafana no RDS"
  type        = bool
  default     = true
}

variable "dados_demo" {
  description = "Carrega o demo.sql do backend (pessoas e usuarios ficticios, senha senha123). Ambiente de apresentacao."
  type        = bool
  default     = true
}

variable "admin_nome" {
  description = "Nome do primeiro usuario (Diretor), criado so se o banco nao tiver usuarios"
  type        = string
  default     = "Administrador"
}

variable "admin_email" {
  description = "Login do primeiro usuario. Obrigatorio com dados_demo = false"
  type        = string
  default     = ""
}

variable "admin_senha" {
  description = "Senha do primeiro usuario. Obrigatoria com dados_demo = false"
  type        = string
  default     = ""
  sensitive   = true
}

variable "grafana_git_url" {
  description = "Repo de onde as imagens do Grafana sao buildadas"
  type        = string
  default     = "https://github.com/CCO-A-2-Grupo-02-Projeto-de-Extensao/projeto-extensao-documentacao.git#main"
}

variable "tg_grafana_name" {
  description = "Nome do target group do Grafana"
  type        = string
  default     = "tg-arandu-grafana"
}

variable "use_lab_instance_profile" {
  description = "Usar LabInstanceProfile da AWS Academy"
  type        = bool
  default     = true
}

variable "lambda_execution_role_name" {
  description = "Role existente usada pelas Lambdas (LabRole no AWS Academy)"
  type        = string
  default     = "LabRole"
}

variable "lambda_build_python" {
  description = "Executavel Python usado pelo Terraform para montar a layer"
  type        = string
  default     = "python"
}

variable "inmet_start_year" {
  description = "Primeiro ano de arquivos historicos do INMET a ingerir"
  type        = number
  default     = 2023
}

variable "manage_lambda_role_policy" {
  description = <<-DESC
    Anexar a politica inline de acesso (S3/DynamoDB/Logs) a role das Lambdas.
    No AWS Academy a conta nega iam:PutRolePolicy e a LabRole ja carrega essas
    permissoes pelas VocLabPolicy, entao o padrao e false. Ative numa conta
    propria, onde a role dedicada precisa receber a politica.
  DESC
  type        = bool
  default     = false
}

variable "mail_username" {
  description = "Nome de usuário do email SMTP (Gmail)"
  type        = string
  default     = "usuario@exemplo.com"
  sensitive   = true
}

variable "mail_password" {
  description = "Senha do email SMTP (Gmail)"
  type        = string
  default     = "senha-de-app-do-google"
  sensitive   = true
}

variable "bucket_backups_name" {
  description = "Nome do bucket dos backups do banco"
  type        = string
  default     = null
}

variable "backup_email_to" {
  description = "E-mail do administrador avisado sobre o backup diario"
  type        = string
  default     = "alerta@exemplo.com"
}

variable "backup_cron_schedule" {
  description = "Agenda do Cron Job de backup, em UTC (padrao: 06:00 UTC = 03:00 em Brasilia)"
  type        = string
  default     = "0 6 * * *"
}

variable "backup_s3_prefix" {
  description = "Prefixo dos backups dentro do bucket"
  type        = string
  default     = "backups/banco"
}

variable "backup_local_retention_days" {
  description = "Dias de retencao das copias locais na EC2 (0 desativa a limpeza)"
  type        = number
  default     = 3
}

variable "backup_s3_retention_days" {
  description = "Dias de retencao dos backups no S3 (0 desativa a limpeza)"
  type        = number
  default     = 30
}

variable "backup_mail_smtp" {
  description = "Servidor SMTP usado pelo script de backup para avisar o administrador"
  type        = string
  default     = "smtp://smtp.gmail.com:587"
}
