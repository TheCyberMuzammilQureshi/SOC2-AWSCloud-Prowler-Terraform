terraform {
  required_version = ">= 1.6.0"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
  # Using local state -- move to S3 backend later if needed
}

provider "aws" {
  region  = var.aws_region
  default_tags {
    tags = {
      Project     = var.project_name
      Environment = var.environment
      ManagedBy   = "Terraform"
    }
  }
}

data "aws_caller_identity" "current" {}

module "vpc" {
  source             = "./modules/vpc"
  project_name       = var.project_name
  environment        = var.environment
  vpc_cidr           = var.vpc_cidr
  public_subnets     = var.public_subnets
  private_subnets    = var.private_subnets
  availability_zones = var.availability_zones
  allowed_ssh_cidrs  = var.allowed_ssh_cidrs
  kms_key_arn        = module.s3.kms_key_arn
}

module "iam" {
  source        = "./modules/iam"
  project_name  = var.project_name
  environment   = var.environment
  s3_bucket_arn = module.s3.bucket_arn
}

module "s3" {
  source         = "./modules/s3"
  project_name   = var.project_name
  environment    = var.environment
  aws_account_id = data.aws_caller_identity.current.account_id
  aws_region     = var.aws_region
}

module "ec2" {
  source               = "./modules/ec2"
  project_name         = var.project_name
  environment          = var.environment
  ami_id               = var.ami_id
  instance_type        = var.instance_type
  subnet_id            = module.vpc.private_subnet_ids[0]
  security_group_id    = module.vpc.ec2_security_group_id
  iam_instance_profile = module.iam.instance_profile_name
  key_name             = var.key_name
}

# EBS encryption by default
resource "aws_ebs_encryption_by_default" "this" {
  enabled = true
}

# AWS Config recorder (required for SOC 2)
resource "aws_config_configuration_recorder" "this" {
  name     = "${var.project_name}-${var.environment}-config"
  role_arn = aws_iam_role.config.arn
  recording_group {
    all_supported                 = true
    include_global_resource_types = true
  }
}

resource "aws_config_configuration_recorder_status" "this" {
  name       = aws_config_configuration_recorder.this.name
  is_enabled = true
  depends_on = [aws_config_delivery_channel.this]
}

resource "aws_config_delivery_channel" "this" {
  name           = "${var.project_name}-${var.environment}-config-channel"
  s3_bucket_name = module.s3.bucket_name
  s3_key_prefix  = "aws-config"
  depends_on     = [aws_config_configuration_recorder.this]
}

resource "aws_iam_role" "config" {
  name = "${var.project_name}-${var.environment}-config-role"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "config.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy_attachment" "config" {
  role       = aws_iam_role.config.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWS_ConfigRole"
}

resource "aws_iam_role_policy" "config_s3" {
  role = aws_iam_role.config.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["s3:PutObject"]
      Resource = "${module.s3.bucket_arn}/aws-config/AWSLogs/${data.aws_caller_identity.current.account_id}/*"
      Condition = {
        StringLike = { "s3:x-amz-acl" = "bucket-owner-full-control" }
      }
    }, {
      Effect   = "Allow"
      Action   = ["s3:GetBucketAcl"]
      Resource = module.s3.bucket_arn
    }]
  })
}

# DLM snapshot policy for EBS data volume
resource "aws_iam_role" "dlm" {
  name = "${var.project_name}-${var.environment}-dlm-role"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "dlm.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy" "dlm" {
  role = aws_iam_role.dlm.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Action = [
        "ec2:CreateSnapshot",
        "ec2:CreateSnapshots",
        "ec2:DeleteSnapshot",
        "ec2:DescribeInstances",
        "ec2:DescribeVolumes",
        "ec2:DescribeSnapshots",
        "ec2:EnableFastSnapshotRestores",
        "ec2:DescribeFastSnapshotRestores",
        "ec2:DisableFastSnapshotRestores",
        "ec2:CopySnapshot",
        "ec2:ModifySnapshotAttribute",
        "ec2:DescribeSnapshotAttribute",
        "ec2:CreateTags",
        "ec2:DescribeTags"
      ]
      Resource = "*"
    }]
  })
}

resource "aws_dlm_lifecycle_policy" "ebs_snapshot" {
  description        = "Daily EBS snapshots - 7 day retention"
  execution_role_arn = aws_iam_role.dlm.arn
  state              = "ENABLED"

  policy_details {
    resource_types = ["VOLUME"]
    schedule {
      name = "daily-snapshots"
      create_rule {
        interval      = 24
        interval_unit = "HOURS"
        times         = ["03:00"]
      }
      retain_rule { count = 7 }
      copy_tags = true
    }
    target_tags = {
      Project     = var.project_name
      Environment = var.environment
    }
  }
}

# Restrict default NACL (replace permissive default with deny-all)
resource "aws_default_network_acl" "default" {
  default_network_acl_id = module.vpc.default_nacl_id

  # No ingress or egress rules = deny all
  tags = { Name = "${var.project_name}-${var.environment}-default-nacl" }
}

# CloudTrail audit logging
module "cloudtrail" {
  source         = "./modules/cloudtrail"
  project_name   = var.project_name
  environment    = var.environment
  s3_bucket_name = module.s3.bucket_name
  kms_key_arn    = module.s3.kms_key_arn
  aws_account_id = data.aws_caller_identity.current.account_id
  aws_region     = var.aws_region
}
