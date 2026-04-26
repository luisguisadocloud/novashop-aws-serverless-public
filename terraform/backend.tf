# Estado remoto en S3 con bloqueo via DynamoDB.

# Antes de habilitar este bloque:
#   1. Crea los recursos de bootstrap:
#        cd bootstrap && terraform init && terraform apply
#   2. Anota el bucket name del output.
#   3. Reemplaza el placeholder y descomenta el bloque.
#   4. Migra el estado local al remoto:
#        terraform init -migrate-state

terraform {
  backend "s3" {
    bucket         = "novashop-terraform-state-744872514898"
    key            = "novashop/terraform.tfstate"
    region         = "us-east-2"
    dynamodb_table = "novashop-terraform-locks"
    encrypt        = true
  }
}
