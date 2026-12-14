data "aws_availability_zones" "available" {
  state = "available"
}

locals {
  name = "${var.project}-${var.environment}"
  azs  = slice(data.aws_availability_zones.available.names, 0, var.az_count)
}

module "vpc" {
  source = "../../modules/vpc"

  name               = local.name
  vpc_cidr           = var.vpc_cidr
  azs                = local.azs
  single_nat_gateway = var.single_nat_gateway
}

module "database" {
  source = "../../modules/database"

  name                      = local.name
  vpc_id                    = module.vpc.vpc_id
  subnet_ids                = module.vpc.private_db_subnet_ids
  allowed_security_group_id = module.web.app_security_group_id
  instance_class            = var.db_instance_class
  db_name                   = var.db_name
  db_username               = var.db_username
  multi_az                  = var.db_multi_az
}

module "web" {
  source = "../../modules/web"

  name               = local.name
  vpc_id             = module.vpc.vpc_id
  public_subnet_ids  = module.vpc.public_subnet_ids
  private_subnet_ids = module.vpc.private_app_subnet_ids
  instance_type      = var.instance_type
  min_size           = var.asg_min
  desired_size       = var.asg_desired
  max_size           = var.asg_max

  db_host       = module.database.address
  db_name       = var.db_name
  db_username   = var.db_username
  db_secret_arn = module.database.master_secret_arn
}

# CI pipeline verification
